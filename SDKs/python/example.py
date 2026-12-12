import os
import sys

from verdict import VerdictError, decide


request = {
    "state": "A green apple",
    "questions": {
        "fruit": {"type": "noul", "instructions": "Is there fruit?"},
        "color": {
            "type": "choice",
            "instructions": "Which color?",
            "criteria": {"green": "Green", "red": "Red"},
        },
    },
}

try:
    result = decide(
        request,
        endpoint=os.getenv("VERDICT_ENDPOINT", "http://127.0.0.1:8012/v1/decisions"),
        token=os.getenv("VERDICT_TOKEN"),
    )
except (VerdictError, ValueError) as error:
    sys.exit(str(error))

print("Fruit probability", result["answers"]["fruit"]["noul"])
print("Color", result["answers"]["color"]["choice"])
