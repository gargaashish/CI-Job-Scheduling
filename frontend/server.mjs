// CI Dispatch Console — local dev server + SAP OData proxy.
//
// Serves the static console and exposes a small JSON API backed by the live
// OData V4 service ZCI_JOB_SCHED_UI on the S/4HANA sandbox appliance.
// SAP authentication + CSRF handling happen server-side so the browser never
// holds SAP credentials and never fights CORS.
//
//   GET  /api/variants   -> active governed variants (Variants entity)
//   POST /api/recommend  -> static action recommend on Requests
//   POST /api/confirm    -> action confirmSchedule on Requests(<token>)
//   GET  /api/requests   -> request ledger (Status/SapJobname/SapJobcount)
//
// SAP connection: SAP_URL / SAP_USER / SAP_PASSWORD / SAP_CLIENT environment
// variables, or an env file whose path is given in SAP_ENV_FILE.
// The sandbox appliance presents a self-signed TLS certificate, so requests
// to it use an HTTPS agent with relaxed verification (dev sandbox only).
//
// Run: SAP_ENV_FILE=/path/to/.env node server.mjs   (port 8791)

import { createServer } from "node:http";
import { request as httpsRequest, Agent } from "node:https";
import { readFileSync, existsSync } from "node:fs";
import { join, dirname, extname } from "node:path";
import { fileURLToPath } from "node:url";

const HERE = dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 8791);

function loadEnvFile(path) {
  const out = {};
  if (!path || !existsSync(path)) return out;
  for (const line of readFileSync(path, "utf8").split("\n")) {
    const m = line.match(/^([A-Z0-9_]+)=(.*)$/);
    if (m) out[m[1]] = m[2].trim();
  }
  return out;
}

const fileEnv = loadEnvFile(process.env.SAP_ENV_FILE);
const SAP_URL = process.env.SAP_URL || fileEnv.SAP_URL;
const SAP_USER = process.env.SAP_USER || fileEnv.SAP_USER;
const SAP_PASSWORD = process.env.SAP_PASSWORD || fileEnv.SAP_PASSWORD;
const SAP_CLIENT = process.env.SAP_CLIENT || fileEnv.SAP_CLIENT || "100";

if (!SAP_URL || !SAP_USER || !SAP_PASSWORD) {
  console.error("Missing SAP_URL / SAP_USER / SAP_PASSWORD (set env vars or SAP_ENV_FILE)");
  process.exit(1);
}

const SAP = new URL(SAP_URL);
const SERVICE_BASE = "/sap/opu/odata4/sap/zci_job_sched_ui/srvd/sap/zci_job_sched_srvd/0001";
const NS = "com.sap.gateway.srvd.zci_job_sched_srvd.v0001";
const AUTH = "Basic " + Buffer.from(SAP_USER + ":" + SAP_PASSWORD).toString("base64");
const sapAgent = new Agent({ rejectUnauthorized: false, keepAlive: true });

function sapRaw(rawPath, { method = "GET", headers = {}, body } = {}) {
  const path = encodeURI(rawPath); // OData query options contain spaces/quotes
  const sep = path.includes("?") ? "&" : "?";
  return new Promise((resolve, reject) => {
    const req = httpsRequest(
      {
        host: SAP.hostname,
        port: SAP.port || 443,
        path: SERVICE_BASE + path + sep + "sap-client=" + SAP_CLIENT,
        method,
        agent: sapAgent,
        headers: { Authorization: AUTH, Accept: "application/json", ...headers },
      },
      (res) => {
        let data = "";
        res.on("data", (c) => (data += c));
        res.on("end", () => resolve({ status: res.statusCode, headers: res.headers, body: data }));
      }
    );
    req.on("error", reject);
    if (body) req.write(body);
    req.end();
  });
}

let session = null;

async function fetchCsrf() {
  const res = await sapRaw("/", { headers: { "x-csrf-token": "fetch" } });
  const token = res.headers["x-csrf-token"];
  const setCookie = res.headers["set-cookie"] || [];
  if (!token) throw new Error("CSRF token fetch failed: HTTP " + res.status);
  session = { token, cookies: setCookie.map((c) => c.split(";")[0]).join("; ") };
}

async function sapJson(path, { method = "GET", body } = {}, retry = true) {
  const headers = {};
  if (method !== "GET") {
    if (!session) await fetchCsrf();
    headers["Content-Type"] = "application/json";
    headers["x-csrf-token"] = session.token;
    headers["Cookie"] = session.cookies;
  }
  const res = await sapRaw(path, { method, headers, body: body ? JSON.stringify(body) : undefined });
  if (res.status === 403 && retry && String(res.headers["x-csrf-token"] || "").toLowerCase() === "required") {
    await fetchCsrf();
    return sapJson(path, { method, body }, false);
  }
  let json = null;
  try { json = res.body ? JSON.parse(res.body) : null; } catch { /* non-JSON error body */ }
  if (res.status < 200 || res.status >= 300) {
    const msg = json?.error?.message || res.body.slice(0, 500) || "HTTP " + res.status;
    throw Object.assign(new Error(msg), { status: res.status });
  }
  return json;
}

async function apiVariants() {
  const data = await sapJson("/Variants?$filter=ActiveFlag eq 'X'&$orderby=CountryCode,RankWeight desc");
  return (data.value || []).map((v) => ({
    variant: v.VariantKk,
    vtext: v.DisplayName,
    country: v.CountryCode,
    purpose: v.Purpose,
    rank: v.RankWeight,
    risk: v.RiskLevel,
    aktyp: v.Aktyp,
  }));
}

function apiRecommend(p) {
  return sapJson("/Requests/" + NS + ".recommend", {
    method: "POST",
    body: {
      country_code: p.country || "",
      aktyp: p.aktyp || "COPR",
      purpose: p.purpose || "",
      exec_mode: p.exec_mode || "IMMEDIATE",
      schedule_date: p.schedule_date || null,
      schedule_time: p.schedule_time || "00:00:00",
      dry_run: !!p.dry_run,
      request_text: (p.request_text || "").slice(0, 132),
    },
  });
}

function apiConfirm(p) {
  if (!p.token) throw Object.assign(new Error("token required"), { status: 400 });
  return sapJson("/Requests(" + p.token + ")/" + NS + ".confirmSchedule", {
    method: "POST",
    body: { confirmed: true },
  });
}

async function apiRequests() {
  const data = await sapJson("/Requests?$orderby=IssuedAt desc&$top=25");
  return data.value || [];
}

const MIME = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".png": "image/png", ".svg": "image/svg+xml" };

function send(res, status, payload, type = "application/json") {
  const body = type === "application/json" ? JSON.stringify(payload) : payload;
  res.writeHead(status, { "Content-Type": type, "Cache-Control": "no-store" });
  res.end(body);
}

async function readBody(req) {
  let data = "";
  for await (const chunk of req) data += chunk;
  return data ? JSON.parse(data) : {};
}

createServer(async (req, res) => {
  const url = new URL(req.url, "http://localhost");
  try {
    if (url.pathname === "/api/variants") return send(res, 200, await apiVariants());
    if (url.pathname === "/api/requests") return send(res, 200, await apiRequests());
    if (url.pathname === "/api/recommend" && req.method === "POST")
      return send(res, 200, await apiRecommend(await readBody(req)));
    if (url.pathname === "/api/confirm" && req.method === "POST")
      return send(res, 200, await apiConfirm(await readBody(req)));

    const file = url.pathname === "/" ? "/ci_dispatch_console.html" : url.pathname;
    const full = join(HERE, file);
    if (full.startsWith(HERE) && existsSync(full)) {
      return send(res, 200, readFileSync(full), MIME[extname(full)] || "application/octet-stream");
    }
    return send(res, 404, { error: "not found" });
  } catch (e) {
    console.error(req.method, url.pathname, "->", e.message);
    return send(res, e.status || 502, { error: e.message });
  }
}).listen(PORT, () =>
  console.log("CI Dispatch Console + SAP proxy on http://localhost:" + PORT + " -> " + SAP.host + SERVICE_BASE)
);
