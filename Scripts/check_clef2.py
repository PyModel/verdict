import base64
import json
import struct
import sys
import urllib.error
import urllib.request
import zlib


def green_image():
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", 64, 48, 8, 2, 0, 0, 0)
    scanline = b"\x00" + bytes((30, 190, 40)) * 64
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(scanline * 48)) + chunk(b"IEND", b"")
    return "data:image/png;base64," + base64.b64encode(png).decode()


def decide(base, state, questions, images=None, expected_error=None):
    body = {"model": "clef-2", "state": state, "questions": questions}
    if images:
        body["images"] = images
    request = urllib.request.Request(base + "/v1/decisions", json.dumps(body).encode(), {"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(request, timeout=300) as response:
            result = json.load(response)
    except urllib.error.HTTPError as error:
        if error.code != 400 or not expected_error or expected_error not in json.load(error)["error"]["message"]:
            raise
        print(f"PASS  HTTP 400 for {expected_error}")
        return
    if expected_error or "mode" in result or set(result["answers"]) != set(questions):
        raise RuntimeError(f"Unexpected joint response: {result}")
    return result


def check(base):
    with urllib.request.urlopen(base + "/props", timeout=30) as response:
        limit = json.load(response)["default_generation_settings"]["n_ctx"]
    markers = "<|fim_prefix|><|fim_middle|><|fim_suffix|><|fim_pad|><|repo_name|><|file_sep|>"
    payload = json.dumps({"content": markers, "parse_special": False}).encode()
    request = urllib.request.Request(base + "/tokenize", payload, {"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=30) as response:
        tokens = json.load(response)["tokens"]
    if tokens != list(range(248060, 248066)):
        raise RuntimeError(f"Unexpected Clef 2 marker IDs: {tokens}")
    print("PASS  six user-defined markers with special parsing disabled")
    questions = {
        "green": {"type": "noul", "instructions": "Is green mentioned?"},
        "color": {"type": "choice", "instructions": "Which color is repeated?", "criteria": {"green": "Green", "red": "Red"}},
    }
    long_result = decide(base, " green" * (limit - 512), questions)
    tokens = long_result["usage"]["input_tokens"]
    if not 2048 < tokens <= limit or long_result["answers"]["color"]["choice"] != "green":
        raise RuntimeError(f"Unexpected long-context answer at {tokens} tokens")
    print(f"PASS  joint long-context request at {tokens} tokens")
    decide(base, " green" * limit, questions, expected_error="physical batch size")
    images = [green_image()] * 32
    vision = {"green": {"type": "noul", "instructions": "Are the images green?"}}
    decide(base, "Color samples", vision, images + images[:1], expected_error="too many images")
    audio = {"type": "input_audio", "input_audio": {"data": "UklGRg=="}}
    decide(base, [{"role": "user", "content": [audio] * 9}], vision, expected_error="too many media files, the maximum is 8")
    decide(base, [{"role": "user", "content": [audio]}], vision, expected_error="Failed to load image or audio file")
    result = decide(base, "Color samples", vision, images)
    if not 0.5 < result["answers"]["green"]["noul"] <= 1:
        raise RuntimeError("Expected green images")
    print("PASS  32 images after rejected requests")


if __name__ == "__main__":
    check((sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8012").rstrip("/"))
