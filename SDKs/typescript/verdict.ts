type Payload = string | Record<string, unknown> | readonly unknown[]
type Mode = "separate" | "isolated"

export type Question = { instructions: Payload } & (
  | { type: "noul"; criteria?: Partial<Record<"true" | "false", Payload>> }
  | { type: "choice"; criteria: Record<string, Payload | null> }
  | { type: "score"; criteria: readonly Payload[] }
)

export type DecisionRequest = {
  state: Payload
  questions: Record<string, Question>
  images?: readonly string[]
  mode?: Mode
  model?: string
}

export type Answer =
  | { type: "noul"; noul: number }
  | { type: "choice"; choice: string; probabilities: Record<string, number> }
  | { type: "score"; score: number; probabilities: Record<string, number> }

export type DecisionResponse<Q extends DecisionRequest["questions"]> = {
  answers: { [K in keyof Q]: Extract<Answer, { type: Q[K]["type"] }> }
  model?: string
  mode?: Mode
  usage?: { input_tokens: number; output_tokens: number }
}

export type Options = { endpoint?: string; token?: string; timeoutMs?: number }

export class VerdictError extends Error {
  readonly status?: number

  constructor(message: string, status?: number, cause?: unknown) {
    super(message, { cause })
    this.name = "VerdictError"
    this.status = status
  }
}

function record(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value)
}

function validateRequest(request: DecisionRequest) {
  if (typeof request.state !== "string" && !record(request.state) && !Array.isArray(request.state))
    throw new TypeError("Provide text, an object or an array as state")
  if (request.mode !== undefined && request.mode !== "separate" && request.mode !== "isolated")
    throw new TypeError("Omit mode or choose separate or isolated")
  const { images = [], questions } = request
  if (!Array.isArray(images) || images.length > 32 || !images.every(image =>
    typeof image === "string" && image.startsWith("data:image/") && image.includes(";base64,")
  )) throw new TypeError("Provide up to 32 base64 image data URLs")
  if (!record(questions) || !Object.keys(questions).length) throw new TypeError("Provide at least one question")
  for (const [key, question] of Object.entries(questions)) {
    if (!key || !record(question)) throw new TypeError("Provide a name and an object for each question")
    const { type, criteria } = question
    const valid = (type === "noul" && (criteria == null || record(criteria)))
      || (type === "choice" && record(criteria) && Object.keys(criteria).length >= 2 && !Object.hasOwn(criteria, ""))
      || (type === "score" && Array.isArray(criteria) && criteria.length >= 2 && criteria.length <= 10)
    if (!valid) throw new TypeError(`Invalid type or criteria for question ${key}`)
  }
}

function inRange(value: unknown, limit = 1): value is number {
  return typeof value === "number" && value >= 0 && value <= limit
}

function validTokenCount(value: unknown) {
  return typeof value === "number" && Number.isSafeInteger(value) && value >= 0
}

function validAnswer(answer: unknown, question: Question) {
  if (!record(answer) || answer.type !== question.type) return false
  if (question.type === "noul") return inRange(answer.noul)
  const keys = Object.keys(question.criteria)
  const { probabilities } = answer
  if (!record(probabilities) || Object.keys(probabilities).length !== keys.length) return false
  let total = 0
  for (const key of keys) {
    const probability = probabilities[key]
    if (!Object.hasOwn(probabilities, key) || !inRange(probability)) return false
    total += probability
  }
  if (Math.abs(total - 1) > 0.01) return false
  return question.type === "choice"
    ? typeof answer.choice === "string" && keys.includes(answer.choice)
    : inRange(answer.score, keys.length - 1)
}

async function readJSON(response: Response): Promise<unknown> {
  if (!response.body) return null
  const reader = response.body.getReader()
  const decoder = new TextDecoder("utf-8", { fatal: true })
  let size = 0
  let text = ""
  try {
    while (true) {
      const { value, done } = await reader.read()
      if (done) break
      size += value.byteLength
      if (size > 1_000_000) throw new VerdictError("Verdict response exceeded 1 MB", response.status)
      text += decoder.decode(value, { stream: true })
    }
    return JSON.parse(text + decoder.decode())
  } catch (error) {
    if (error instanceof SyntaxError || error instanceof TypeError) return null
    throw error
  } finally {
    reader.releaseLock()
  }
}

export async function decide<const R extends DecisionRequest>(
  request: R,
  { endpoint = "http://127.0.0.1:8012/v1/decisions", token, timeoutMs = 600_000 }: Options = {},
): Promise<DecisionResponse<R["questions"]>> {
  const url = new URL(endpoint)
  if (!["http:", "https:"].includes(url.protocol) || url.username || url.password || url.search || url.hash)
    throw new TypeError("Provide an HTTP or HTTPS endpoint without credentials, query or fragment")
  if (!Number.isInteger(timeoutMs) || timeoutMs < 1 || timeoutMs > 2_147_483_647)
    throw new TypeError("Provide a positive timeout in milliseconds up to 2147483647")
  const body = JSON.stringify(request, (_, value: unknown) => {
    if (typeof value === "number" && !Number.isFinite(value)) throw new TypeError("Use finite numbers in requests")
    return value
  })
  const sent: DecisionRequest = JSON.parse(body)
  validateRequest(sent)
  const signal = AbortSignal.timeout(timeoutMs)
  const headers = new Headers({ "Content-Type": "application/json" })
  if (token) headers.set("Authorization", `Bearer ${token}`)
  let response: Response
  let result: unknown
  try {
    response = await fetch(url, { method: "POST", headers, body, signal, redirect: "manual" })
    try {
      result = await readJSON(response)
    } finally {
      if (!signal.aborted) await response.body?.cancel()
    }
  } catch (error) {
    if (error instanceof VerdictError) throw error
    throw new VerdictError(signal.aborted ? "Verdict request timed out" : "Could not reach Verdict or read its reply", undefined, error)
  }
  const { status } = response
  if (!response.ok) {
    const reason = record(result) && record(result.error) ? result.error.message : null
    const detail = typeof reason === "string" ? `: ${reason.slice(0, 300)}` : ""
    throw new VerdictError(`Verdict returned HTTP ${status}${detail}`, status)
  }
  if (!record(result) || !record(result.answers)
      || (result.model !== undefined && typeof result.model !== "string")
      || (result.mode !== undefined && result.mode !== "separate" && result.mode !== "isolated")
      || (result.usage !== undefined && (!record(result.usage)
        || !validTokenCount(result.usage.input_tokens) || !validTokenCount(result.usage.output_tokens))))
    throw new VerdictError("Invalid Decisions API response", status)
  for (const [key, question] of Object.entries(sent.questions)) {
    if (!Object.hasOwn(result.answers, key) || !validAnswer(result.answers[key], question))
      throw new VerdictError(`Invalid answer for question ${key}`, status)
  }
  return result as DecisionResponse<R["questions"]>
}
