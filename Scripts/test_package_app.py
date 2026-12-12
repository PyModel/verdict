import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


class PackageAppTests(unittest.TestCase):
    def check_build(self, config, minimum, sdk, fail_at):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "Scripts").mkdir()
            previous_app = root / "build" / "Verdict.app" / "marker"
            previous_app.parent.mkdir(parents=True)
            previous_app.touch()
            (root / "version.txt").write_text("1.0.0")
            script = shutil.copy(Path(__file__).with_name("package_app.sh"), root / "Scripts")
            for name, body in {
                "build/llama-server": "exit 1",
                "Scripts/package_intents.sh": "exit 25",
                "Verdict": "exit 1",
                "otool": "exit 0",
                "xcrun": 'echo "$SDK"',
                "swift": """
printf '%s\\0' "$@" '' >> calls
if [ "$FAIL_AT" = build ]; then exit 23; fi
case "$*" in
  *--show-bin-path*)
    if [ "$FAIL_AT" = lookup ]; then exit 24; fi
    echo "$PWD"
    ;;
esac
""",
            }.items():
                tool = root / name
                tool.write_text("#!/bin/sh\n" + body)
                tool.chmod(0o755)
            env = {
                "PATH": f"{root}:{os.environ['PATH']}",
                "BUILD_NUMBER": "1",
                "SDK": sdk,
                "MACOS_MIN_VERSION": minimum,
                "FAIL_AT": fail_at,
            }
            args = [config] if config else []
            result = subprocess.run(["bash", script, *args], env=env, cwd=root, capture_output=True)
            expected_status = {"build": 23, "lookup": 24, "metadata": 25}
            self.assertEqual(result.returncode, expected_status[fail_at], result.stderr)
            self.assertEqual(list((root / "build").glob("package.*")), [])
            self.assertTrue(previous_app.exists())

            flags = ["build", "-c", config or "release"]
            for value in ("-platform_version", "macos", minimum or "14.0", sdk):
                flags.extend(["-Xlinker", value])
            if config == "debug":
                flags.extend(["-Xswiftc", "-warnings-as-errors"])
            expected = [flags]
            if fail_at != "build":
                expected.append([*flags, "--show-bin-path"])
            calls = (root / "calls").read_text().split("\0\0")
            self.assertEqual([call.split("\0") for call in calls if call], expected)

    def test_swift_invocations(self):
        for config in (None, "release", "debug"):
            for minimum, sdk in (("", "15.2"), ("15.0", "26.1")):
                for fail_at in ("build", "lookup", "metadata"):
                    with self.subTest(config=config, minimum=minimum, sdk=sdk, fail_at=fail_at):
                        self.check_build(config, minimum, sdk, fail_at)


if __name__ == "__main__":
    unittest.main()
