// 探针：在一个假的 lx 运行时里跑洛雪音源，看看它到底用了哪些 API
// 用法: node tools/probe-lx.mjs "<path-to-source.js>"
import fs from "node:fs";
import vm from "node:vm";

const file = process.argv[2];
const code = fs.readFileSync(file, "utf8");

const log = [];
const seen = new Map();
const note = (p) => seen.set(p, (seen.get(p) || 0) + 1);

const handlers = {};
let reqCount = 0;

const cryptoStub = new Proxy(
  {},
  {
    get(_t, k) {
      note("utils.crypto." + String(k));
      return (...args) => {
        log.push(`crypto.${String(k)}(${args.map((a) => String(a).slice(0, 40)).join(", ")})`);
        return "0123456789abcdef";
      };
    },
  }
);

const bufferStub = {
  from: (v) => v,
  bufToString: (v) => v,
};

const utils = new Proxy(
  { buffer: bufferStub, crypto: cryptoStub },
  {
    get(t, k) {
      note("utils." + String(k));
      return t[k] ?? ((...a) => { log.push(`utils.${String(k)}()`); return "stub"; });
    },
  }
);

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
    note("on(" + name + ")");
    if (name === "request") handlers.request = fn;
  },
  send(name, data) {
    note("send(" + name + ")");
    log.push("send " + name + " " + String(data).slice(0, 120));
  },
  request(url, opts, cb) {
    note("request");
    reqCount++;
    log.push(`REQ#${reqCount} ${String(url).slice(0, 160)}`);
    // 假装网络很快返回一个空 JSON
    setTimeout(() => {
      if (typeof cb === "function") {
        cb(null, { statusCode: 200, body: JSON.stringify({ code: 200, data: [] }), headers: {} });
      }
    }, 0);
    return { abort() {} };
  },
  registerMusicSource(obj) {
    note("registerMusicSource");
    log.push("registerMusicSource " + JSON.stringify(obj).slice(0, 200));
  },
};

const lx = new Proxy(lxTarget, {
  get(t, p) {
    note("lx." + String(p));
    return t[p];
  },
  set(t, p, v) {
    t[p] = v;
    return true;
  },
});

const sandbox = {
  console: {
    log: (...a) => log.push("[log] " + a.map(String).join(" ").slice(0, 200)),
    info: () => {},
    warn: (...a) => log.push("[warn] " + a.map(String).join(" ").slice(0, 200)),
    error: (...a) => log.push("[error] " + a.map(String).join(" ").slice(0, 200)),
  },
  setTimeout,
  clearTimeout,
  setInterval,
  clearInterval,
  Promise,
  JSON,
  Math,
  Date,
  Array,
  Object,
  String,
  Number,
  Boolean,
  RegExp,
  Error,
  Map,
  Set,
  Uint8Array,
  encodeURIComponent,
  decodeURIComponent,
  btoa: (s) => Buffer.from(s, "binary").toString("base64"),
  atob: (s) => Buffer.from(s, "base64").toString("binary"),
  TextDecoder,
  TextEncoder,
  Buffer,
  lx,
};
sandbox.globalThis = sandbox;
sandbox.self = sandbox;
sandbox.window = sandbox;
sandbox.top = sandbox;

const ctx = vm.createContext(sandbox);

let loadError = null;
try {
  vm.runInContext(code, ctx, { timeout: 20000, filename: "source.js" });
} catch (e) {
  loadError = e;
}

const report = () => {
  console.log("===== 加载结果 =====");
  console.log(loadError ? "LOAD ERROR: " + loadError.message : "loaded ok");
  console.log("注册到 request 处理器:", typeof handlers.request);

  console.log("\n===== lx.* 访问统计 =====");
  const rows = [...seen.entries()].sort((a, b) => b[1] - a[1]);
  for (const [k, v] of rows.slice(0, 40)) console.log(String(v).padStart(4), k);

  console.log("\n===== 日志（最多 40 条）=====");
  for (const line of log.slice(0, 40)) console.log("  " + line);

  if (typeof handlers.request === "function") {
    const payload = {
      source: "kw",
      action: "musicUrl",
      info: { musicInfo: { songmid: "228908", name: "测试", singer: "测试" }, type: "320k" },
    };
    console.log("\n===== 调用 musicUrl =====");
    try {
      const ret = handlers.request(payload);
      Promise.resolve(ret)
        .then((v) => console.log("RESOLVED:", JSON.stringify(v).slice(0, 300)))
        .catch((e) => console.log("REJECTED:", e && e.message));
    } catch (e) {
      console.log("THROW:", e && e.message);
    }
    setTimeout(() => {
      console.log("\n===== 调用后新增日志 =====");
      for (const line of log.slice(40, 90)) console.log("  " + line);
      console.log("\n===== 调用后 lx.* 访问 =====");
      const rows2 = [...seen.entries()].sort((a, b) => b[1] - a[1]);
      for (const [k, v] of rows2.slice(0, 40)) console.log(String(v).padStart(4), k);
      process.exit(0);
    }, 1500);
  } else {
    process.exit(0);
  }
};

setTimeout(report, 800);
