# Verdict clients

Send text, JSON or images to a running Verdict model. Each client uses only the standard library.

## Try a decision

Start a model in Verdict. Run either example from the repository root with Python 3.10+ or Node.js `^22.18.0 || >=24` (24 recommended).

```sh
python3 -B SDKs/python/example.py
node SDKs/typescript/example.mjs
```

Both examples ask about a green apple. They print the probability that the text mentions fruit and the selected color.

The examples use `http://127.0.0.1:8012/v1/decisions`. Set `VERDICT_ENDPOINT` to change the full URL. Set `VERDICT_TOKEN` if your server requires a bearer token. Use HTTPS outside localhost.

## Use the client in your project

Copy [verdict.py](python/verdict.py) or [verdict.ts](typescript/verdict.ts) beside your code. Adapt the [Python](python/example.py) or [Node.js](typescript/example.mjs) example. Pass options directly to the client.

| Client | Call | Default timeout |
| --- | --- | --- |
| Python | `decide(request, endpoint=url, token=token, timeout=600)` | 600 seconds per socket operation |
| TypeScript | `await decide(request, { endpoint, token, timeoutMs: 600000 })` | 600 seconds for the request |

Set `state` to text, an object or an array. Give each entry in `questions` a name, a `type` and `instructions`. Read the answer under the same name in `answers`.

| Type | Criteria | Answer |
| --- | --- | --- |
| `noul` | Optional descriptions for `true` and `false` | `noul` is the probability of true |
| `choice` | Map at least two names to descriptions | `choice` names the selected option |
| `score` | List 2–10 descriptions in order | `score` uses a scale starting at 0 |

Both `choice` and `score` include `probabilities`. For images, add up to 32 base64 image data URLs in `images`. Model limits may be lower.

Omit `mode` for Clef 2. Its replies also omit this field.

Decider accepts `separate` or `isolated`. Check `mode` in Decider replies because image requests can fall back to `separate`.

Catch `VerdictError` for transport failures, HTTP errors and invalid replies. Check `status` for the HTTP code when available. Both clients reject replies over 1 MB and never follow redirects or retry.

## Test without a model

```sh
python3 -I -B -m unittest discover -s SDKs/python
node --test SDKs/typescript/test.mjs
```
