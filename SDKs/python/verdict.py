import http.client
import json
import math
from typing import Any
from urllib.parse import urlsplit


class VerdictError(Exception):
    def __init__(self, message: str, status: int | None = None):
        super().__init__(message)
        self.status = status


def _validate_request(request):
    if not isinstance(request, dict) or not isinstance(request.get("state"), (str, dict, list)):
        raise ValueError("Provide text, an object or an array as state")
    if "mode" in request and request["mode"] not in ("separate", "isolated"):
        raise ValueError("Omit mode or choose separate or isolated")
    images = request.get("images", [])
    if not isinstance(images, list) or len(images) > 32 or not all(
        isinstance(image, str) and image.startswith("data:image/") and ";base64," in image
        for image in images
    ):
        raise ValueError("Provide up to 32 base64 image data URLs")
    questions = request.get("questions")
    if not isinstance(questions, dict) or not questions:
        raise ValueError("Provide at least one question")
    for key, question in questions.items():
        if not isinstance(key, str) or not key or not isinstance(question, dict):
            raise ValueError("Provide a name and an object for each question")
        kind = question.get("type")
        criteria = question.get("criteria")
        valid = (
            (kind == "noul" and (criteria is None or isinstance(criteria, dict)))
            or (kind == "choice" and isinstance(criteria, dict) and len(criteria) >= 2
                and all(isinstance(name, str) and name for name in criteria))
            or (kind == "score" and isinstance(criteria, list) and 2 <= len(criteria) <= 10)
        )
        if not valid:
            raise ValueError(f"Invalid type or criteria for question {key}")


def _in_range(value, limit=1):
    return type(value) in (int, float) and 0 <= value <= limit


def _valid_answer(answer, question):
    kind = question["type"]
    if not isinstance(answer, dict) or answer.get("type") != kind:
        return False
    if kind == "noul":
        return _in_range(answer.get("noul"))
    criteria = question["criteria"]
    keys = set(criteria) if kind == "choice" else {str(i) for i in range(len(criteria))}
    probabilities = answer.get("probabilities")
    if (not isinstance(probabilities, dict) or probabilities.keys() != keys
            or not all(map(_in_range, probabilities.values()))
            or abs(sum(probabilities.values()) - 1) > 0.01):
        return False
    if kind == "choice":
        return isinstance(answer.get("choice"), str) and answer["choice"] in keys
    return _in_range(answer.get("score"), len(keys) - 1)


def _valid_metadata(result):
    if "model" in result and not isinstance(result["model"], str):
        return False
    if "mode" in result and result["mode"] not in ("separate", "isolated"):
        return False
    if "usage" not in result:
        return True
    usage = result["usage"]
    return isinstance(usage, dict) and all(
        type(usage.get(key)) is int and usage[key] >= 0
        for key in ("input_tokens", "output_tokens")
    )


def _decode(data, status, questions):
    try:
        result = json.loads(data.decode("utf-8"))
    except (ValueError, RecursionError):
        result = None
    if not 200 <= status < 300:
        error = result.get("error") if isinstance(result, dict) else None
        reason = error.get("message") if isinstance(error, dict) else None
        detail = f": {reason[:300]}" if isinstance(reason, str) else ""
        raise VerdictError(f"Verdict returned HTTP {status}{detail}", status)
    if (not isinstance(result, dict) or not isinstance(result.get("answers"), dict)
            or not _valid_metadata(result)):
        raise VerdictError("Invalid Decisions API response", status)
    for key, question in questions.items():
        if not _valid_answer(result["answers"].get(key), question):
            raise VerdictError(f"Invalid answer for question {key}", status)
    return result


def decide(
    request: dict[str, Any],
    *,
    endpoint: str = "http://127.0.0.1:8012/v1/decisions",
    token: str | None = None,
    timeout: float = 600,
) -> dict[str, Any]:
    _validate_request(request)
    url = urlsplit(endpoint)
    if (url.scheme not in ("http", "https") or not url.hostname or url.username is not None
            or url.query or url.fragment):
        raise ValueError("Provide an HTTP or HTTPS endpoint without credentials, query or fragment")
    if type(timeout) not in (float, int) or not math.isfinite(timeout) or timeout <= 0:
        raise ValueError("Provide a positive timeout in seconds")
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    body = json.dumps(request, allow_nan=False).encode("utf-8")
    questions = json.loads(body)["questions"]
    transport = http.client.HTTPSConnection if url.scheme == "https" else http.client.HTTPConnection
    connection = transport(url.hostname, url.port, timeout=timeout)
    try:
        connection.request("POST", url.path or "/", body, headers)
        with connection.getresponse() as reply:
            data = reply.read(1_000_001)
            if len(data) > 1_000_000:
                raise VerdictError("Verdict response exceeded 1 MB", reply.status)
            if reply.length:
                raise VerdictError("Incomplete Verdict response", reply.status)
            return _decode(data, reply.status, questions)
    except TimeoutError as error:
        raise VerdictError("Verdict request timed out") from error
    except (OSError, http.client.HTTPException) as error:
        raise VerdictError("Could not reach Verdict or read its reply") from error
    finally:
        connection.close()
