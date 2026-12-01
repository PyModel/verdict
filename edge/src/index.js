const REPOSITORY = "PyModel/verdict";
const FEED = `https://github.com/${REPOSITORY}/releases/latest/download/appcast.xml`;
const RELEASE_DOWNLOADS = `https://github.com/${REPOSITORY}/releases/download/`;
const FEED_CACHE = { cacheEverything: true, cacheTtlByStatus: { "200-299": 300, "404": 0, "500-599": 0 } };
const PROCESSES = new Set(["Verdict", "llama-server"]);
const MAX_BODY = 16_000;
const MAX_FIELD = 200;
const MAX_FRAME = 300;
const MAX_FRAMES = 12;
const FENCE = "`".repeat(3);
const DAILY_LIMIT = 100;
const LABELS = ["crash", "needs-triage"];
const COMPACT = new Intl.NumberFormat("en", { notation: "compact", maximumFractionDigits: 1 });

export class DownloadCounter {
  constructor(state) {
    this.storage = state.storage;
  }

  async fetch(request) {
    let downloads = (await this.storage.get("downloads")) ?? 0;
    if (request.method === "POST") {
      downloads += 1;
      await this.storage.put("downloads", downloads);
    }
    return Response.json({ downloads });
  }
}

export default {
  async fetch(request, env, ctx) {
    const { pathname } = new URL(request.url);
    if (pathname === "/appcast.xml") {
      if (request.method !== "GET" && request.method !== "HEAD") return text("Method not allowed", 405);
      return appcast(request.method);
    }
    if (pathname === "/v1/crashes") {
      if (request.method !== "POST") return text("Method not allowed", 405);
      return crashes(request, env);
    }
    if (pathname === "/download") {
      if (isPersonClickingDownload(request) && env.COUNTER) ctx.waitUntil(countDownload(env));
      return download();
    }
    if (pathname === "/v1/stats" || pathname === "/v1/badges/downloads.json") {
      if (request.method !== "GET" && request.method !== "HEAD") return text("Method not allowed", 405);
      return stats(request, env, ctx, pathname);
    }
    if (pathname === "/") return Response.redirect(`https://github.com/${REPOSITORY}`, 302);
    return text("Not found", 404);
  },
};

async function appcast(method) {
  const upstream = await fetchFeed();
  if (!upstream.ok) return text("No release feed yet", upstream.status === 404 ? 404 : 502);
  const headers = { "content-type": "application/xml; charset=utf-8", "cache-control": "public, max-age=300" };
  return new Response(method === "HEAD" ? null : await upstream.text(), { status: 200, headers });
}

function fetchFeed() {
  return fetch(FEED, { redirect: "follow", cf: FEED_CACHE });
}

async function download() {
  const upstream = await fetchFeed();
  const enclosure = upstream.ok ? (await upstream.text()).match(/<enclosure\b[^>]*\burl="([^"]+)"/)?.[1] : undefined;
  const target = enclosure?.startsWith(RELEASE_DOWNLOADS) ? enclosure : `https://github.com/${REPOSITORY}/releases/latest`;
  return new Response(null, { status: 302, headers: { location: target, "cache-control": "public, max-age=300" } });
}

function isPersonClickingDownload(request) {
  return request.method === "GET" && request.headers.get("sec-fetch-mode") === "navigate";
}

function counter(env) {
  return env.COUNTER.get(env.COUNTER.idFromName("downloads"));
}

async function countDownload(env) {
  const response = await counter(env).fetch("https://counter/downloads", { method: "POST" });
  if (!response.ok) console.error(`download counter answered ${response.status}`);
}

function countOffset(env) {
  const offset = Number(env.DOWNLOAD_COUNT_OFFSET ?? 0);
  return Number.isSafeInteger(offset) && offset >= 0 ? offset : 0;
}

async function stats(request, env, ctx, pathname) {
  if (!env.COUNTER) return json({ error: "Download counting is not configured" }, 503);
  const cache = globalThis.caches?.default;
  const key = new Request(new URL(pathname, request.url));
  const cached = await cache?.match(key);
  if (cached) return cached;
  const response = await counter(env).fetch("https://counter/downloads");
  if (!response.ok) return json({ error: "Download count unavailable" }, 503);
  const downloads = countOffset(env) + (await response.json()).downloads;
  const body = pathname === "/v1/stats"
    ? { downloads }
    : { schemaVersion: 1, label: "downloads", message: COMPACT.format(downloads), color: "1f6feb", cacheSeconds: 300 };
  const fresh = new Response(JSON.stringify(body), {
    status: 200,
    headers: { "content-type": "application/json", "cache-control": "public, max-age=60" },
  });
  if (cache) ctx.waitUntil(cache.put(key, fresh.clone()));
  return fresh;
}

async function crashes(request, env) {
  const key = request.headers.get("cf-connecting-ip") ?? "unknown";
  for (const [limiter, limiterKey] of [[env.CRASH_LIMITER, key], [env.CRASH_GLOBAL_LIMITER, "all"]]) {
    if (limiter && !(await limiter.limit({ key: limiterKey })).success) return json({ error: "Too many reports" }, 429);
  }
  const raw = await request.text();
  if (raw.length > MAX_BODY) return json({ error: "Report too large" }, 413);
  let report;
  try {
    report = validate(JSON.parse(raw));
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Invalid report" }, 400);
  }
  if (!env.GITHUB_TOKEN) return json({ error: "Crash reporting is not configured" }, 503);

  const signature = await signatureOf(report);
  if (!(await withinDailyCap(env.CRASHES))) return json({ error: "Daily report limit reached" }, 429);
  const github = gitHub(env.GITHUB_TOKEN);
  const existing = (await knownIssue(env.CRASHES, signature)) ?? (await searchIssue(github, signature));
  if (existing === undefined) return json({ error: "GitHub search failed" }, 502);
  if (existing) {
    const comment = await github(`/repos/${REPOSITORY}/issues/${existing.number}/comments`, {
      method: "POST",
      body: JSON.stringify({ body: `Seen again in ${report.process} ${report.version} on ${report.osVersion}.` }),
    });
    if (!comment.ok) return json({ error: "GitHub comment failed" }, 502);
    await remember(env.CRASHES, signature, existing);
    return json({ issue: existing.html_url, duplicate: true }, 200);
  }
  const created = await github(`/repos/${REPOSITORY}/issues`, {
    method: "POST",
    body: JSON.stringify({ title: titleOf(report), body: bodyOf(report, signature), labels: LABELS }),
  });
  if (!created.ok) return json({ error: "GitHub issue failed" }, 502);
  const issue = await created.json();
  await remember(env.CRASHES, signature, issue);
  return json({ issue: issue.html_url }, 201);
}

async function knownIssue(store, signature) {
  if (!store) return null;
  return (await store.get(`signature:${signature}`, "json")) ?? null;
}

async function searchIssue(github, signature) {
  const query = encodeURIComponent(`repo:${REPOSITORY} is:issue "crash-signature ${signature}" in:body`);
  const search = await github(`/search/issues?q=${query}&per_page=1`);
  if (!search.ok) return undefined;
  return (await search.json()).items?.[0] ?? null;
}

async function remember(store, signature, issue) {
  if (!store) return;
  await store.put(`signature:${signature}`, JSON.stringify({ number: issue.number, html_url: issue.html_url }));
}

async function withinDailyCap(store) {
  if (!store) return true;
  const key = `day:${new Date().toISOString().slice(0, 10)}`;
  const count = Number((await store.get(key)) ?? 0);
  if (count >= DAILY_LIMIT) return false;
  await store.put(key, String(count + 1), { expirationTtl: 172_800 });
  return true;
}

export function validate(input) {
  if (typeof input !== "object" || input === null || Array.isArray(input)) throw new Error("Report must be an object");
  const field = (name, optional = false) => {
    const value = input[name];
    if (value === undefined || value === null) {
      if (optional) return null;
      throw new Error(`${name} is required`);
    }
    if (typeof value !== "string" || value.length > MAX_FIELD) throw new Error(`${name} must be a short string`);
    return clean(value);
  };
  const process = field("process");
  if (!PROCESSES.has(process)) throw new Error("process is not a Verdict process");
  if (!Array.isArray(input.frames) || input.frames.length > MAX_FRAMES) throw new Error("frames must be a short list");
  const frames = input.frames.map((frame) => {
    if (typeof frame !== "string" || frame.length > MAX_FRAME) throw new Error("frames must be short strings");
    return clean(frame);
  });
  return {
    process,
    version: field("version"),
    osVersion: field("osVersion"),
    exception: field("exception"),
    termination: field("termination", true),
    frames,
  };
}

function clean(value) {
  return value.replace(/[\u0000-\u001f\u007f]/g, " ").replaceAll("`", "'").replaceAll("@", "@​");
}

export async function signatureOf(report) {
  const kind = report.exception.split(" · ").slice(0, 2).join(" · ");
  const text = [report.process, kind, ...report.frames.slice(0, 4)].join("\n");
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return [...new Uint8Array(digest)].slice(0, 8).map((byte) => byte.toString(16).padStart(2, "0")).join("");
}

function titleOf(report) {
  const kind = report.exception.split(" · ")[0];
  const top = report.frames[0]?.split("  ").pop() ?? "unknown frame";
  return `Crash: ${report.process} ${kind} in ${top}`.slice(0, 120);
}

function bodyOf(report, signature) {
  const lines = [
    `Process: ${report.process} ${report.version}`,
    `OS: ${report.osVersion}`,
    `Exception: ${report.exception}`,
    ...(report.termination ? [`Termination: ${report.termination}`] : []),
    "Crashed thread:",
    ...report.frames.map((frame, index) => `${index}  ${frame}`),
  ];
  return [
    "Sent automatically by Verdict after a crash. It holds the crash summary only: no file paths, prompts or settings.",
    `${FENCE}\n${lines.join("\n")}\n${FENCE}`,
    `crash-signature ${signature}`,
  ].join("\n\n");
}

function gitHub(token) {
  return (path, init = {}) =>
    fetch(`https://api.github.com${path}`, {
      ...init,
      headers: {
        accept: "application/vnd.github+json",
        authorization: `Bearer ${token}`,
        "content-type": "application/json",
        "user-agent": "verdict-crash-reports",
        "x-github-api-version": "2022-11-28",
      },
    });
}

function json(body, status) {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

function text(body, status) {
  return new Response(body, { status, headers: { "content-type": "text/plain; charset=utf-8" } });
}
