import argparse
import http.client
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import time
import urllib.error
import urllib.request


def request(base, body=None):
    path = "/health" if body is None else "/v1/decisions"
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(base + path, data, {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=10) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def check(server, model, directory, phase, fault, expected):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    base = f"http://127.0.0.1:{port}"
    trigger = directory / f"{phase}-{fault}"
    startup = phase in {"load", "warmup"}
    if startup:
        trigger.write_text(fault)
    command = [server, "-m", model, "--host", "127.0.0.1", "--port", str(port),
               "-ngl", "99", "-np", "2", "-c", "32768", "-b", "16384", "-ub", "16384",
               "-fa", "on", "-ctk", "q8_0", "-ctv", "q8_0"]
    if phase != "warmup":
        command.append("--no-warmup")
    if phase == "wake":
        command.extend(["--sleep-idle-seconds", "1"])
    with tempfile.TemporaryFile() as log:
        process = subprocess.Popen(command, env=dict(os.environ, VERDICT_METAL_FAULT=str(trigger)),
                                   stdout=log, stderr=log)
        try:
            if not startup:
                until = time.monotonic() + 60
                while process.poll() is None and time.monotonic() < until:
                    try:
                        if request(base)[0] == 200:
                            break
                    except urllib.error.URLError:
                        pass
                    time.sleep(0.05)
                else:
                    raise RuntimeError("server did not become ready")
                body = {"model": "x", "state": "The screen cracked.", "questions": {
                    "defect": {"type": "noul", "instructions": "Is there a defect?",
                               "criteria": {"true": "Yes", "false": "No"}}}}
                status, data = request(base, body)
                if status != 200 or "defect" not in data["answers"]:
                    raise RuntimeError(f"control request failed: {status} {data}")
                if phase == "wake":
                    until = time.monotonic() + 30
                    while time.monotonic() < until:
                        if request(base)[1].get("sleeping"):
                            break
                        time.sleep(0.05)
                    else:
                        raise RuntimeError("server did not unload the model")
                trigger.write_text(fault)
                try:
                    status, data = request(base, body | {"state": "The screen works."})
                except (http.client.RemoteDisconnected, ConnectionResetError):
                    if phase != "wake":
                        raise
                else:
                    if status != 500 or "Compute error." not in str(data) or "answers" in data:
                        raise RuntimeError(f"failed command buffer returned {status} {data}")
            code = process.wait(timeout=60 if startup else 10)
            if code != expected:
                raise RuntimeError(f"expected exit {expected}, got {code}")
            print(f"PASS {phase} {fault} exit {code}")
        except Exception:
            log.seek(0)
            print(log.read().decode(errors="replace")[-1200:])
            raise
        finally:
            if process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("fault_server")
    parser.add_argument("flash_model")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as temp:
        for scenario in [("serve", "8", 76), ("serve", "timeout", 76),
                         ("load", "timeout", 76), ("load", "8", 75),
                         ("warmup", "8", 75), ("wake", "8", 76)]:
            check(args.fault_server, args.flash_model, Path(temp), *scenario)
