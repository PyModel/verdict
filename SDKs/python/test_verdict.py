import copy
import json
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from verdict import VerdictError, decide


fixture = json.loads((Path(__file__).parents[1] / "fixture.json").read_bytes())
request = fixture["request"]
response = fixture["response"]


class ClientTests(unittest.TestCase):
    def setUp(self):
        self.received = []
        self.code = 200
        self.body = json.dumps(response).encode()
        self.wait = threading.Event()
        self.on_receive = None

        class Handler(BaseHTTPRequestHandler):
            def do_POST(handler):
                payload = json.loads(handler.rfile.read(int(handler.headers["Content-Length"])))
                self.received.append((handler.path, handler.headers.get("Authorization"), payload))
                if self.on_receive:
                    self.on_receive()
                handler.send_response(self.code)
                if self.code == 307:
                    handler.send_header("Location", "/elsewhere")
                handler.end_headers()
                if self.body is None:
                    self.wait.wait(2)
                else:
                    handler.wfile.write(self.body)

            def log_message(handler, *args):
                pass

        server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.endpoint = f"http://127.0.0.1:{server.server_port}/v1/decisions"
        thread = threading.Thread(target=server.serve_forever, args=(0.01,))
        thread.start()
        self.addCleanup(server.server_close)
        self.addCleanup(thread.join)
        self.addCleanup(server.shutdown)
        self.addCleanup(self.wait.set)

    def test_joint_and_isolated(self):
        self.assertEqual(decide(request, endpoint=self.endpoint), response)
        payload = dict(request, mode="isolated", images=["data:image/png;base64,AA=="] * 32)
        reply = dict(response, mode="separate")
        self.body = json.dumps(reply).encode()
        self.assertEqual(decide(payload, endpoint=self.endpoint, token="test"), reply)
        self.assertEqual(self.received, [
            ("/v1/decisions", None, request),
            ("/v1/decisions", "Bearer test", payload),
        ])

    def test_validates_against_sent_choices(self):
        payload = copy.deepcopy(request)
        criteria = payload["questions"]["color"]["criteria"]
        self.on_receive = lambda: criteria.clear()
        self.assertEqual(decide(payload, endpoint=self.endpoint), response)
        self.assertEqual(self.received[0][2], request)
        self.assertEqual(criteria, {})

    def test_invalid_inputs_stay_local(self):
        for override in ({"questions": {}}, {"images": ["file:///sample"]},
                         {"images": ["data:image/png;base64,AA=="] * 33}, {"mode": "joint"}):
            with self.assertRaises(ValueError):
                decide({**request, **override}, endpoint=self.endpoint)
        with self.assertRaises(ValueError):
            decide(request, endpoint=self.endpoint, timeout=0)
        self.assertEqual(self.received, [])

    def test_malformed_answers(self):
        for key, fields in (
            ("fruit", {"noul": True}),
            ("fruit", {"noul": -0.1}),
            ("color", {"choice": "blue"}),
            ("color", {"probabilities": {"green": 0.8, "red": 0.1}}),
            ("quality", {"score": 2}),
        ):
            item = copy.deepcopy(response)
            item["answers"][key].update(fields)
            self.body = json.dumps(item).encode()
            with self.assertRaisesRegex(VerdictError, key):
                decide(request, endpoint=self.endpoint)
        for self.body in (b"not JSON", b"{}", b"x" * 1_000_001):
            with self.assertRaises(VerdictError):
                decide(request, endpoint=self.endpoint)

    def test_invalid_metadata(self):
        for fields in ({"model": 12}, {"mode": "joint"},
                       {"usage": {"input_tokens": -1, "output_tokens": 0}}):
            self.body = json.dumps({**response, **fields}).encode()
            with self.assertRaisesRegex(VerdictError, "Invalid Decisions API response"):
                decide(request, endpoint=self.endpoint)

    def test_no_redirects_or_retries(self):
        for self.code in (307, 401, 503):
            self.body = b'{"error":{"message":"Test error"}}'
            with self.assertRaisesRegex(VerdictError, "Test error") as caught:
                decide(request, endpoint=self.endpoint)
            self.assertEqual(caught.exception.status, self.code)
        self.assertEqual(len(self.received), 3)

    def test_timeout(self):
        self.body = None
        with self.assertRaisesRegex(VerdictError, "timed out"):
            decide(request, endpoint=self.endpoint, timeout=0.15)


if __name__ == "__main__":
    unittest.main()
