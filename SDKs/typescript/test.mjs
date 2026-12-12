import { strict as assert } from "node:assert"
import { readFileSync } from "node:fs"
import { createServer } from "node:http"
import { test } from "node:test"
import { decide, VerdictError } from "./verdict.ts"

const { request, response } = JSON.parse(readFileSync(new URL("../fixture.json", import.meta.url), "utf8"))

async function fixture(t) {
  const state = { status: 200, body: JSON.stringify(response), received: [] }
  const server = createServer(async (req, res) => {
    let data = ""
    for await (const chunk of req) data += chunk
    state.received.push([req.method, req.url, req.headers.authorization, JSON.parse(data)])
    res.writeHead(state.status, state.status === 307 ? { Location: "/elsewhere" } : {})
    res.flushHeaders()
    if (state.body !== null) res.end(state.body)
  })
  await new Promise((resolve, reject) => server.once("error", reject).listen(0, "127.0.0.1", resolve))
  t.after(() => {
    server.close()
    server.closeAllConnections()
  })
  state.endpoint = `http://127.0.0.1:${server.address().port}/v1/decisions`
  return state
}

test("joint and isolated requests", async t => {
  const state = await fixture(t)
  const { endpoint } = state
  assert.deepEqual(await decide(request, { endpoint }), response)
  const payload = { ...request, mode: "isolated", images: Array(32).fill("data:image/png;base64,AA==") }
  const reply = { ...response, mode: "separate" }
  state.body = JSON.stringify(reply)
  assert.deepEqual(await decide(payload, { endpoint, token: "test" }), reply)
  assert.deepEqual(state.received, [
    ["POST", "/v1/decisions", undefined, request],
    ["POST", "/v1/decisions", "Bearer test", payload],
  ])
})

test("invalid inputs stay local", async t => {
  const state = await fixture(t)
  for (const override of [
    { questions: {} }, { images: ["file:///sample"] }, { images: Array(33).fill("data:image/png;base64,AA==") },
    { mode: "joint" }, { state: { value: Infinity } },
  ]) {
    await assert.rejects(decide({ ...request, ...override }, { endpoint: state.endpoint }), TypeError)
  }
  await assert.rejects(decide(request, { endpoint: state.endpoint, timeoutMs: 0 }), TypeError)
  assert.deepEqual(state.received, [])
})

test("malformed replies", async t => {
  const state = await fixture(t)
  for (const [key, fields] of [
    ["fruit", { noul: true }], ["fruit", { noul: -0.1 }], ["color", { choice: "blue" }],
    ["color", { probabilities: { green: 0.8, red: 0.1 } }], ["quality", { score: 2 }],
  ]) {
    const reply = structuredClone(response)
    Object.assign(reply.answers[key], fields)
    state.body = JSON.stringify(reply)
    await assert.rejects(decide(request, { endpoint: state.endpoint }), new RegExp(key))
  }
  for (const body of ["not JSON", "{}", "x".repeat(1_000_001)]) {
    state.body = body
    await assert.rejects(decide(request, { endpoint: state.endpoint }), VerdictError)
  }
})

test("invalid metadata", async t => {
  const state = await fixture(t)
  for (const fields of [{ model: 12 }, { mode: "joint" }, { usage: { input_tokens: -1, output_tokens: 0 } }]) {
    state.body = JSON.stringify({ ...response, ...fields })
    await assert.rejects(decide(request, { endpoint: state.endpoint }), /Invalid Decisions API response/)
  }
})

test("no redirects or retries", async t => {
  const state = await fixture(t)
  for (const status of [307, 401, 503]) {
    state.status = status
    state.body = JSON.stringify({ error: { message: "Test error" } })
    await assert.rejects(decide(request, { endpoint: state.endpoint }), { name: "VerdictError", status, message: /Test error/ })
  }
  assert.equal(state.received.length, 3)
})

test("timeout while reading the response", async t => {
  const state = await fixture(t)
  state.body = null
  await assert.rejects(decide(request, { endpoint: state.endpoint, timeoutMs: 150 }), /timed out/)
})
