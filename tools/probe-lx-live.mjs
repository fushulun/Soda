// 联网探针：用真实 fetch 跑洛雪音源，验证它能不能给出搜索结果 / 播放直链
// 用法: node tools/probe-lx-live.mjs "<path-to-source.js>"
import fs from "node:fs";
import vm from "node:vm";

const file = process.argv[2];
const code = fs.readFileSync(file, "utf8");

const log = [];
const push = (s) => {
  const line = String(s).slice(0, 400);
  log.push(line);
  console.log(line);
};

const handlers = {};

const lxTarget = {
  EVENT_NAMES: {
    request: "request",
    inited: "inited",
    updateAlert: "updateAlert",
    downloadInfo: "downloadInfo",
  },
  version: "2.0.0",
  env: "mobile",
  platform: "ios",
  on(name, fn) {
    if (name === "request") handlers.request = fn;
  },
  send(name, data) {
    push(`[send] ${name} ${JSON.stringify(data).slice(0, 200)}`);
  },
  request(url, opts = {}, cb) {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 12000);
    const method = (opts.method || "GET").toUpperCase();
    const headers = opts.headers || {};
    const body = opts.body;

    fetch(url, { method, headers, body: method === "GET" ? undefined : body, signal: controller.signal })
      .then(async (res) => {
        clearTimeout(timer);
        const text = await res.text();
        const hdrs = {};
        res.headers.forEach((v, k) => (hdrs[k] = v));
        push(`[http ${res.status}] ${String(url).slice(0, 120)}`);
        cb && cb(null, { statusCode: res.status, body: text, headers: hdrs });
      })
      .catch((e) => {
        clearTimeout(timer);
        push(`[http FAIL] ${String(url).slice(0, 100)} :: ${e.message}`);
        cb && cb(e.message);
      });

    return { abort() { controller.abort(); } };
  },
  registerMusicSource(obj) {
    push("[registerMusicSource] " + JSON.stringify(obj).slice(0, 200));
  },
};

const lx = new Proxy(lxTarget, {
  get: (t, p) => t[p],
  set: (t, p, v) => ((t[p] = v), true),
});

const sandbox = {
  console: {
    log: (...a) => push("[log] " + a.map(String).join(" ")),
    info: () => {},
    warn: (...a) => push("[warn] " + a.map(String).join(" ")),
    error: (...a) => push("[error] " + a.map(String).join(" ")),
  },
  setTimeout, clearTimeout, setInterval, clearInterval,
  Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set, Uint8Array,
  encodeURIComponent, decodeURIComponent,
  btoa: (s) => Buffer.from(s, "binary").toString("base64"),
  atob: (s) => Buffer.from(s, "base64").toString("binary"),
  TextDecoder, TextEncoder, Buffer, fetch, AbortController,
  lx,
};
sandbox.globalThis = sandbox;
sandbox.self = sandbox;
sandbox.window = sandbox;

const ctx = vm.createContext(sandbox);

try {
  vm.runInContext(code, ctx, { timeout: 20000, filename: "source.js" });
  push("[probe] source loaded, handler=" + typeof handlers.request);
} catch (e) {
  push("[probe] LOAD ERROR " + e.message);
  process.exit(1);
}

const call = (payload, label) =>
  new Promise((resolve) => {
    push(`\n===== ${label} =====`);
    push("payload: " + JSON.stringify(payload).slice(0, 300));
    let done = false;
    const finish = (v, tag) => {
      if (done) return;
      done = true;
      push(`${tag}: ` + JSON.stringify(v).slice(0, 800));
      resolve(v);
    };
    try {
      const ret = handlers.request(payload);
      Promise.resolve(ret).then((v) => finish(v, "OK"), (e) => finish({ error: String(e && e.message || e) }, "ERR"));
    } catch (e) {
      finish({ error: String(e && e.message || e) }, "THROW");
    }
    setTimeout(() => finish({ error: "timeout" }, "TIMEOUT"), 18000);
  });

const run = async () => {
  const keyword = "周杰伦";

  // LX 核心两种常见 search payload 结构，都试一下
  const searchA = await call(
    { source: "kw", action: "search", info: { keyword, page: 1, type: "song" } },
    "search A"
  );
  const searchB = await call(
    { source: "kw", action: "search", info: { keyword, page: 1, limit: 10 } },
    "search B"
  );

  const data = (searchA && (searchA.data || searchA.list)) || (searchB && (searchB.data || searchB.list)) || [];
  const first = Array.isArray(data) && data.length ? data[0] : null;
  if (first) {
    push("\n第一条结果: " + JSON.stringify(first).slice(0, 500));
    await call(
      { source: "kw", action: "musicUrl", info: { musicInfo: first, type: "320k" } },
      "musicUrl"
    );
    await call(
      { source: "kw", action: "lyric", info: { musicInfo: first } },
      "lyric"
    );
  } else {
    push("\n没有拿到搜索结果，无法继续测 musicUrl");
  }

  setTimeout(() => process.exit(0), 500);
};

run();
