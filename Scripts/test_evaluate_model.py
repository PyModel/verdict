import argparse
from concurrent.futures import Future
from contextlib import redirect_stdout
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))

import evaluate_model as evaluation


class Evaluation(unittest.TestCase):
    def setUp(self):
        self.cases = evaluation.suite()
        self.labels = {f"{name}/{key}": label for name, _, labels in self.cases for key, label in labels.items()}
        self.report = {
            "mode": "joint", "threshold": 0.5, "suite_sha256": evaluation.fingerprint(self.cases),
            "server_flags": evaluation.FLAGS,
            "sha256": dict.fromkeys(("server", "model", "projector"), "a" * 64),
            "effective_modes": {name: "joint" for name, _, _ in self.cases},
            "probabilities": {key: [0.25, 0.9, 0.2] for key in self.labels},
        }

    def test_balanced_reviews_and_answer_keys(self):
        self.assertEqual(len(self.cases), 14)
        self.assertEqual(len(self.labels), 16)
        for lang in ("en", "es", "fr", "ar", "zh"):
            self.assertCountEqual([v for k, v in self.labels.items() if k.startswith(lang + "-")], [True, False])
        for _, request, labels in self.cases:
            self.assertEqual(request["questions"].keys(), labels.keys())
            self.assertTrue(all(type(label) is bool for label in labels.values()))

    def test_custom_batch_uses_only_text_and_one_question(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "rows.jsonl"
            path.write_bytes(b'\xef\xbb\xbf\r\n{"text":"test","label":true,"id":"private"}\r\n')
            cases = evaluation.suite(path, "  Is this a test?  ")
            self.assertEqual(len(cases), 1)
            name, request, labels = cases[0]
            self.assertEqual(name, "row-1")
            self.assertEqual(labels, {"q1": True})
            self.assertEqual(request["state"], {"content": "test"})
            self.assertEqual(request["questions"]["q1"]["type"], "noul")
            self.assertTrue(request["questions"]["q1"]["instructions"].startswith("Is this a test? Treat "))
            self.assertNotIn("private", json.dumps(cases))
            self.assertNotEqual(evaluation.fingerprint(cases), evaluation.fingerprint(evaluation.suite(path, "Other?")))

    def test_invalid_batch_data(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "rows.jsonl"
            for line in ('', '[]', '{"text":"a"}', '{"text":" ","label":true}', '{"text":1,"label":true}',
                         '{"text":"a","label":1}', '{"text":"a","label":"false"}', '{"text":"a","label":false',
                         '{"text":"a","label":true,"label":false}', '[' * 2000, '{"text":"\\ud800","label":true}'):
                path.write_text(line, encoding="utf-8")
                with self.subTest(line=line[:50]), self.assertRaises(ValueError):
                    evaluation.suite(path, "Question?")
            for args in ((path, None), (path, " "), (None, "Question?")):
                with self.assertRaises(ValueError):
                    evaluation.suite(*args)

    def test_limits_and_rejections_before_startup(self):
        with tempfile.TemporaryDirectory() as folder, patch.object(evaluation, "run_server") as start:
            path = Path(folder) / "rows.jsonl"
            row = b'{"text":"first","label":false}\n'
            path.write_bytes(row * 2)
            args = argparse.Namespace(dataset=path, question="Ready?", output=path.with_suffix(".out"), baseline=None)
            with patch.object(evaluation, "MAX_ROWS", 1), self.assertRaisesRegex(ValueError, "records"):
                evaluation.evaluate(args)
            with patch.object(evaluation, "MAX_BYTES", len(row)), self.assertRaisesRegex(ValueError, "MiB"):
                evaluation.evaluate(args)
            with patch.object(evaluation, "MAX_BYTES", len(row) * 2), patch.object(evaluation, "MAX_ROWS", 2):
                self.assertEqual(len(evaluation.suite(path, args.question)), 2)
            for bad in (b'{"text":"second","label":false,"extra":NaN}', b'{"text":"private","label":null}'):
                path.write_bytes(row + bad)
                with self.assertRaisesRegex(ValueError, "Line 2") as caught:
                    evaluation.evaluate(args)
                self.assertNotIn("private", str(caught.exception))
            start.assert_not_called()
            self.assertFalse(args.output.exists())

    def test_independent_workload_is_bound_to_the_report(self):
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(io.StringIO()):
            root = Path(folder)
            path = root / "batch.jsonl"
            first = '{"text":"private content","label":true,"id":"external-id"}\n'
            second = '{"text":"other","label":false}\n'
            path.write_text(first + second)
            model = root / "weights.gguf"
            model.write_bytes(b"sample")
            args = argparse.Namespace(dataset=path, question="Custom question?", output=root / "report.json",
                                      model=model, projector=model, mode="joint", baseline=None)
            samples = {"row-1/q1": [0.8] * 3, "row-2/q1": [0.1] * 3}
            times = {"row-1": [1] * 3, "row-2": [2] * 3}
            with patch.object(evaluation, "SERVER", model), patch.object(
                evaluation, "run_server", return_value=(samples, times)
            ) as start:
                evaluation.evaluate(args)
                report = args.output.read_text()
                for term in ("private content", "external-id", args.question, str(root)):
                    self.assertNotIn(term, report)
                args.baseline = args.output
                args.output = root / "comparison.json"
                for changed in (first.replace("true", "false") + second, second + first,
                                first.replace("content", "note") + second):
                    path.write_text(changed)
                    with self.assertRaisesRegex(ValueError, "Incompatible suite"):
                        evaluation.evaluate(args)
                start.assert_called_once()
                self.assertFalse(args.output.exists())
                path.write_text(first + second)
                evaluation.evaluate(args)
                self.assertEqual(json.loads(args.output.read_bytes())["comparison"]["agreement"], 1)

    def test_brier_and_flips_at_threshold(self):
        labels = {"a": True, "b": False, "c": True}
        scores = {"a": 0.5, "b": 0.75, "c": 1}
        metrics = evaluation.summarize(scores, labels)
        self.assertEqual(metrics["accuracy"], 2 / 3)
        self.assertAlmostEqual(metrics["brier"], (0.25 + 0.5625) / 3)
        changes = evaluation.compare(scores, {"a": 0.49, "b": 0.25, "c": 0.75}, labels)
        self.assertEqual(changes["improvements"], ["a"])
        self.assertEqual(changes["regressions"], ["b"])
        self.assertEqual(changes["probability_delta"]["c"], 0.25)
        self.assertEqual(changes["agreement"], 1 / 3)
        self.assertEqual(changes["max_abs_delta"], 0.5)
        self.assertAlmostEqual(changes["mean_abs_delta"], (0.01 + 0.5 + 0.25) / 3)

    def test_recompute_medians_and_reject_changed_workload(self):
        self.report["metrics"] = {"accuracy": 1}
        scores = evaluation.validated_scores(self.report, self.cases, self.labels)
        self.assertEqual(set(scores.values()), {0.25})
        self.cases[0][1]["questions"]["defect"]["instructions"] = "Changed"
        with self.assertRaises(ValueError):
            evaluation.validated_scores(self.report, self.cases, self.labels)

    def test_reject_incompatible_baselines(self):
        for change in ({"threshold": 0.75}, {"mode": "other"}, {"sha256": {}}, {"server_flags": []},
                       {"probabilities": {}}, {"effective_modes": {"en-1": "isolated"}}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                evaluation.validated_scores(self.report | change, self.cases, self.labels)

    def test_reject_partial_or_invalid_scores(self):
        for value in ([], [0.2], [True] * 3, [-0.1] * 3, [1.01] * 3, [float("nan")] * 3, None):
            self.report["probabilities"]["en-1/defect"] = value
            with self.subTest(value=value), self.assertRaises(ValueError):
                evaluation.validated_scores(self.report, self.cases, self.labels)

    @patch.object(evaluation, "decide")
    def test_joint_omits_mode_and_discards_warmup(self, decide):
        decide.side_effect = [{"model": "test", "answers": {"defect": {"noul": p}}} for p in (1, 0.2, 0.3, 0.4)]
        scores, times = evaluation.measure(self.cases[:1], "joint", "test", "local", "temporary")
        self.assertEqual(scores["en-1/defect"], [0.2, 0.3, 0.4])
        self.assertEqual(len(times["en-1"]), 3)
        for call in decide.call_args_list:
            self.assertNotIn("mode", call.args[0])

    @patch.object(evaluation, "decide")
    def test_only_images_may_fall_back(self, decide):
        decide.return_value = {"model": "test", "mode": "separate", "answers": {"match": {"noul": 0.1}}}
        evaluation.measure(self.cases[-1:], "isolated", "test", "local", "temporary")
        self.assertEqual(decide.call_args.args[0]["mode"], "isolated")
        with self.assertRaises(ValueError):
            evaluation.measure(self.cases[:1], "isolated", "test", "local", "temporary")
        with self.assertRaises(ValueError):
            evaluation.measure(self.cases[-1:], "separate", "another", "local", "temporary")

    @patch.object(evaluation, "wait_ready", side_effect=TimeoutError)
    @patch.object(subprocess, "Popen")
    def test_timeout_stops_only_owned_server(self, popen, ready):
        server = popen.return_value.__enter__.return_value
        server.poll.return_value = None
        server.wait.side_effect = [subprocess.TimeoutExpired("server", 15), 0]
        with self.assertRaises(TimeoutError):
            evaluation.run_server("model", "projector", "joint", self.cases, Future())
        self.assertIn("LLAMA_API_KEY", popen.call_args.kwargs["env"])
        self.assertNotIn(popen.call_args.kwargs["env"]["LLAMA_API_KEY"], popen.call_args.args[0])
        server.terminate.assert_called_once()
        server.kill.assert_called_once()
        self.assertEqual(server.wait.call_count, 2)

    @patch.object(evaluation, "measure")
    @patch.object(evaluation, "wait_ready")
    @patch.object(subprocess, "Popen")
    def test_hash_failure_stops_ready_server_before_measurement(self, popen, ready, measure):
        server = popen.return_value.__enter__.return_value
        server.poll.return_value = None
        model_hash = Future()
        ready.side_effect = lambda *args: model_hash.set_exception(OSError("read failed"))
        with self.assertRaisesRegex(OSError, "read failed"):
            evaluation.run_server("model", "projector", "joint", self.cases, model_hash)
        measure.assert_not_called()
        server.terminate.assert_called_once()
        server.wait.assert_called_once()

    @patch.object(evaluation, "run_server")
    def test_compare_two_complete_runs_and_reject_changed_weights(self, run_server):
        with tempfile.TemporaryDirectory() as folder, redirect_stdout(io.StringIO()):
            root = Path(folder)
            model = root / "model.gguf"
            projector = root / "projector.gguf"
            server = root / "llama-server"
            for file in (model, projector, server):
                file.write_text(file.name)
            args = argparse.Namespace(model=model, projector=projector, mode="joint",
                                      output=root / "baseline.json", baseline=None, dataset=None, question=None)
            times = {name: [1, 3, 8] for name, _, _ in self.cases}
            samples = {key: [float(label)] * 3 for key, label in self.labels.items()}
            run_server.return_value = samples, times
            with patch.object(evaluation, "SERVER", server):
                evaluation.evaluate(args)
                args.baseline = args.output
                args.output = root / "candidate.json"
                samples["en-1/defect"] = [0.1, 0.2, 0.9]
                model.write_text("candidate")
                evaluation.evaluate(args)
                result = json.loads(args.output.read_text())
                self.assertEqual(result["metrics"]["correct"], 15)
                self.assertEqual(result["unstable"], ["en-1/defect"])
                self.assertEqual(result["comparison"]["regressions"], ["en-1/defect"])
                self.assertNotEqual(result["comparison"]["baseline_sha256"]["model"], result["sha256"]["model"])
                self.assertEqual(result["median_ms"], 3)
                self.assertNotIn(str(root), args.output.read_text())
                self.assertNotIn("The lid", args.output.read_text())

                def replace_model(*args):
                    model.write_text("replacement")
                    return samples, times

                args.output = root / "changed.json"
                run_server.side_effect = replace_model
                with self.assertRaisesRegex(RuntimeError, "artifact changed"):
                    evaluation.evaluate(args)
                self.assertFalse(args.output.exists())

    def test_save_never_replaces_existing_report(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "result.json"
            evaluation.save(output, self.report)
            with self.assertRaises(FileExistsError):
                evaluation.save(output, {})
            self.assertEqual(json.loads(output.read_text()), self.report)
            self.assertEqual(list(output.parent.iterdir()), [output])


if __name__ == "__main__":
    unittest.main()
