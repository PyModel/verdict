import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import worker, { DownloadCounter, signatureOf, validate } from "../src/index.js";

const report = {
  process: "Verdict",
  version: "0.1.0 (19)",
  osVersion: "macOS 27.2.1 (26B131)",
  exception: "EXC_BAD_ACCESS · SIGSEGV · KERN_PROTECTION_FAILURE at 0x16afdbea0",
  termination: "Segmentation fault: 11",
  frames: ["libswiftCore.dylib  swift_conformsToProtocol2", "SwiftUI  NSViewResponder.focusItem.getter"],
};

const realFetch = globalThis.fetch;
afterEach(() => {
  globalThis.fetch = realFetch;
});

function post(body, headers = {}) {
  return new Request("https://verdict.pymodel.com/v1/crashes", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

function stubGitHub(searchItems) {
  const calls = [];
  globalThis.fetch = async (url, init = {}) => {
    calls.push({ url: String(url), init });
    if (String(url).includes("/search/issues")) return Response.json({ items: searchItems });
    if (String(url).endsWith("/comments")) return Response.json({}, { status: 201 });
    if (String(url).endsWith("/issues")) return Response.json({ html_url: "https://github.com/PyModel/verdict/issues/12" }, { status: 201 });
    return new Response("unexpected", { status: 500 });
  };
  return calls;
}

test("a new crash becomes one labelled issue with a signature", async () => {
  const calls = stubGitHub([]);
  const response = await worker.fetch(post(report), { GITHUB_TOKEN: "t" });
  assert.equal(response.status, 201);
  assert.deepEqual(await response.json(), { issue: "https://github.com/PyModel/verdict/issues/12" });
  const create = JSON.parse(calls.at(-1).init.body);
  assert.equal(create.title, "Crash: Verdict EXC_BAD_ACCESS in swift_conformsToProtocol2");
  assert.deepEqual(create.labels, ["crash", "needs-triage"]);
  assert.match(create.body, new RegExp(`crash-signature ${await signatureOf(report)}`));
  assert.equal(calls.at(-1).init.headers.authorization, "Bearer t");
});

test("the same crash again adds a comment instead of a new issue", async () => {
  const calls = stubGitHub([{ number: 7, html_url: "https://github.com/PyModel/verdict/issues/7" }]);
  const response = await worker.fetch(post(report), { GITHUB_TOKEN: "t" });
  assert.equal(response.status, 200);
  assert.equal((await response.json()).duplicate, true);
  assert.ok(calls.at(-1).url.endsWith("/issues/7/comments"));
  assert.equal(calls.some((call) => call.url.endsWith("/repos/PyModel/verdict/issues")), false);
});

test("the signature ignores the faulting address", async () => {
  const moved = { ...report, exception: "EXC_BAD_ACCESS · SIGSEGV · KERN_PROTECTION_FAILURE at 0x1" };
  assert.equal(await signatureOf(moved), await signatureOf(report));
});

test("bad reports are refused before GitHub is called", async () => {
  const calls = stubGitHub([]);
  for (const body of ["not json", { ...report, process: "Safari" }, { ...report, frames: Array(13).fill("x") }, { ...report, version: "x".repeat(201) }]) {
    const response = await worker.fetch(post(body), { GITHUB_TOKEN: "t" });
    assert.equal(response.status, 400, JSON.stringify(body).slice(0, 40));
  }
  assert.equal((await worker.fetch(post("x".repeat(16_001)), { GITHUB_TOKEN: "t" })).status, 413);
  assert.equal(calls.length, 0);
});

test("mentions and code fences in a report cannot escape the summary", () => {
  const cleaned = validate({ ...report, frames: ["@octocat ```\nhi"] });
  assert.equal(cleaned.frames[0], "@​octocat ''' hi");
});

test("without a token the service says it is not configured", async () => {
  stubGitHub([]);
  assert.equal((await worker.fetch(post(report), {})).status, 503);
});

test("the shared limit turns away a flood from many addresses", async () => {
  const calls = stubGitHub([]);
  const env = { GITHUB_TOKEN: "t", CRASH_LIMITER: { limit: async () => ({ success: true }) }, CRASH_GLOBAL_LIMITER: { limit: async ({ key }) => ({ success: key !== "all" }) } };
  assert.equal((await worker.fetch(post(report), env)).status, 429);
  assert.equal(calls.length, 0);
});

test("the rate limiter turns away a flood", async () => {
  const calls = stubGitHub([]);
  const env = { GITHUB_TOKEN: "t", CRASH_LIMITER: { limit: async () => ({ success: false }) } };
  assert.equal((await worker.fetch(post(report), env)).status, 429);
  assert.equal(calls.length, 0);
});

test("the update feed is served from the latest GitHub release", async () => {
  const calls = [];
  globalThis.fetch = async (url) => {
    calls.push(String(url));
    return new Response("<rss/>", { status: 200 });
  };
  const response = await worker.fetch(new Request("https://verdict.pymodel.com/appcast.xml"), {});
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-type"), "application/xml; charset=utf-8");
  assert.equal(await response.text(), "<rss/>");
  assert.deepEqual(calls, ["https://github.com/PyModel/verdict/releases/latest/download/appcast.xml"]);
});

test("a missing feed is not cached, so a new release shows up at once", async () => {
  const options = [];
  globalThis.fetch = async (url, init) => {
    options.push(init.cf);
    return new Response("", { status: 404 });
  };
  await worker.fetch(new Request("https://verdict.pymodel.com/appcast.xml"), {});
  await worker.fetch(new Request("https://verdict.pymodel.com/download"), {});
  for (const cf of options) {
    assert.equal(cf.cacheTtlByStatus["404"], 0);
    assert.equal(cf.cacheTtl, undefined);
  }
  assert.equal(options.length, 2);
});

test("download sends people to the disk image named in the latest feed", async () => {
  const dmg = "https://github.com/PyModel/verdict/releases/download/v0.1.0/Verdict-0.1.0.dmg";
  globalThis.fetch = async () => new Response(`<rss><item><enclosure url="${dmg}" length="1"/></item></rss>`);
  const response = await worker.fetch(new Request("https://verdict.pymodel.com/download"), {});
  assert.equal(response.status, 302);
  assert.equal(response.headers.get("location"), dmg);
});

test("download falls back to the releases page when the feed is missing or points elsewhere", async () => {
  const releases = "https://github.com/PyModel/verdict/releases/latest";
  globalThis.fetch = async () => new Response("", { status: 404 });
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/download"), {})).headers.get("location"), releases);
  globalThis.fetch = async () => new Response('<enclosure url="https://evil.example/Verdict.dmg"/>');
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/download"), {})).headers.get("location"), releases);
});

test("a missing release feed is a 404, other paths too", async () => {
  globalThis.fetch = async () => new Response("", { status: 404 });
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/appcast.xml"), {})).status, 404);
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/admin"), {})).status, 404);
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/v1/crashes"), {})).status, 405);
});

function memoryStore(entries = {}) {
  const data = new Map(Object.entries(entries));
  return {
    data,
    async get(key, type) {
      const value = data.get(key);
      if (value === undefined) return null;
      return type === "json" ? JSON.parse(value) : value;
    },
    async put(key, value) {
      data.set(key, value);
    },
  };
}

test("a crash filed moments ago is found without waiting for GitHub search", async () => {
  const store = memoryStore();
  const calls = stubGitHub([]);
  assert.equal((await worker.fetch(post(report), { GITHUB_TOKEN: "t", CRASHES: store })).status, 201);
  const again = await worker.fetch(post(report), { GITHUB_TOKEN: "t", CRASHES: store });
  assert.equal(again.status, 200);
  assert.equal((await again.json()).issue, "https://github.com/PyModel/verdict/issues/12");
  assert.equal(calls.filter((call) => call.url.endsWith("/repos/PyModel/verdict/issues")).length, 1);
  assert.equal(calls.filter((call) => call.url.includes("/search/issues")).length, 1);
});

test("the daily cap stops GitHub writes once reached", async () => {
  const day = `day:${new Date().toISOString().slice(0, 10)}`;
  const calls = stubGitHub([]);
  const response = await worker.fetch(post(report), { GITHUB_TOKEN: "t", CRASHES: memoryStore({ [day]: "100" }) });
  assert.equal(response.status, 429);
  assert.equal(calls.length, 0);
});

function counterEnv() {
  const values = new Map();
  const object = new DownloadCounter({ storage: { get: async (key) => values.get(key), put: async (key, value) => values.set(key, value) } });
  const env = { COUNTER: { idFromName: (name) => name, get: () => ({ fetch: (url, init) => object.fetch(new Request(url, init)) }) } };
  const pending = [];
  return { env, ctx: { waitUntil: (promise) => pending.push(promise) }, settle: () => Promise.all(pending) };
}

function stubFeed() {
  globalThis.fetch = async () => new Response('<enclosure url="https://github.com/PyModel/verdict/releases/download/v0.1.0/Verdict-0.1.0.dmg"/>');
}

test("only a person clicking Download is counted", async () => {
  stubFeed();
  const { env, ctx, settle } = counterEnv();
  const click = new Request("https://verdict.pymodel.com/download", { headers: { "sec-fetch-mode": "navigate" } });
  assert.equal((await worker.fetch(click, env, ctx)).status, 302);
  await worker.fetch(new Request("https://verdict.pymodel.com/download"), env, ctx);
  await worker.fetch(new Request("https://verdict.pymodel.com/download", { method: "HEAD", headers: { "sec-fetch-mode": "navigate" } }), env, ctx);
  await settle();
  const stats = await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats"), env, ctx);
  assert.deepEqual(await stats.json(), { downloads: 1 });
  assert.equal(stats.headers.get("cache-control"), "public, max-age=60");
});

test("the README badge reads the same count in the shields format", async () => {
  stubFeed();
  const { env, ctx, settle } = counterEnv();
  for (let i = 0; i < 1234; i++) {
    await worker.fetch(new Request("https://verdict.pymodel.com/download", { headers: { "sec-fetch-mode": "navigate" } }), env, ctx);
  }
  await settle();
  const badge = await (await worker.fetch(new Request("https://verdict.pymodel.com/v1/badges/downloads.json"), env, ctx)).json();
  assert.deepEqual(badge, { schemaVersion: 1, label: "downloads", message: "1.2K", color: "1f6feb", cacheSeconds: 300 });
});

test("stats add the configured offset and ignore a malformed one", async () => {
  stubFeed();
  const { env, ctx, settle } = counterEnv();
  await worker.fetch(new Request("https://verdict.pymodel.com/download", { headers: { "sec-fetch-mode": "navigate" } }), env, ctx);
  await settle();
  const read = async (offset) => {
    const stats = await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats"), { ...env, DOWNLOAD_COUNT_OFFSET: offset }, ctx);
    return (await stats.json()).downloads;
  };
  assert.equal(await read("7"), 8);
  assert.equal(await read("-3"), 1);
  assert.equal(await read("seven"), 1);
});

test("stats come from the edge cache for a minute, whatever the query", async () => {
  const stored = new Map();
  globalThis.caches = {
    default: {
      match: async (key) => stored.get(key.url)?.clone(),
      put: async (key, response) => void stored.set(key.url, response),
    },
  };
  try {
    stubFeed();
    const { env, ctx, settle } = counterEnv();
    let reads = 0;
    const counted = { ...env, COUNTER: { idFromName: env.COUNTER.idFromName, get: (id) => ({ fetch: (url, init) => { reads += 1; return env.COUNTER.get(id).fetch(url, init); } }) } };
    const first = await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats"), counted, ctx);
    await settle();
    const second = await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats?nocache=1"), counted, ctx);
    assert.deepEqual(await first.json(), { downloads: 0 });
    assert.deepEqual(await second.json(), { downloads: 0 });
    assert.equal(reads, 1);
    await worker.fetch(new Request("https://verdict.pymodel.com/v1/badges/downloads.json"), counted, ctx);
    assert.equal(reads, 2);
    assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats"), {}, ctx)).status, 503);
  } finally {
    delete globalThis.caches;
  }
});

test("stats refuse writes and report a missing counter", async () => {
  const post = await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats", { method: "POST" }), {}, {});
  assert.equal(post.status, 405);
  assert.equal((await worker.fetch(new Request("https://verdict.pymodel.com/v1/stats"), {}, {})).status, 503);
});
