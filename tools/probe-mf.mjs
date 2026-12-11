// 探针：在 Node 里模拟 MusicFree 插件宿主，看看插件到底要什么
import vm from 'node:vm';

const src = process.argv[2];
const code = src.startsWith('http')
  ? await (await fetch(src)).text()
  : (await import('node:fs')).readFileSync(src, 'utf8');

const log = [];
const need = new Map();
const note = (k) => need.set(k, (need.get(k) || 0) + 1);

// 极简 axios（fetch 版）
function makeAxios() {
  const request = async (config) => {
    const { url, method = 'GET', headers = {}, data, params, timeout = 15000 } = config || {};
    let full = url;
    if (params && typeof params === 'object') {
      const qs = new URLSearchParams(params).toString();
      full += (full.includes('?') ? '&' : '?') + qs;
    }
    note('axios.request');
    log.push(`REQ ${method.toUpperCase()} ${String(full).slice(0, 140)}`);
    const res = await fetch(full, {
      method: method.toUpperCase(),
      headers,
      body: data && typeof data === 'string' ? data : data ? JSON.stringify(data) : undefined,
      signal: AbortSignal.timeout(timeout),
    });
    const text = await res.text();
    let parsed = text;
    try { parsed = JSON.parse(text); } catch {}
    log.push(`RES ${res.status} ${String(text).slice(0, 80).replace(/\s+/g, ' ')}`);
    const h = {}; res.headers.forEach((v, k) => (h[k] = v));
    return { data: parsed, status: res.status, statusText: res.statusText, headers: h, config };
  };
  const axios = (cfg) => request(cfg);
  axios.request = request;
  axios.get = (u, cfg = {}) => request({ ...cfg, url: u, method: 'GET' });
  axios.post = (u, d, cfg = {}) => request({ ...cfg, url: u, method: 'POST', data: d });
  axios.create = () => makeAxios();
  axios.default = axios;
  return axios;
}

const stubs = {
  axios: makeAxios(),
};

const require = (name) => {
  note('require:' + name);
  if (stubs[name]) return stubs[name];
  throw new Error('MODULE_NOT_FOUND: ' + name);
};

const moduleObj = { exports: {} };
const sandbox = {
  console: { log: (...a) => log.push(a.join(' ')), info: () => {}, warn: () => {}, error: (...a) => log.push('[err]' + a.join(' ')) },
  module: moduleObj,
  exports: moduleObj.exports,
  require,
  env: { userVariables: {} },
  utils: { randomString: (n = 8) => Math.random().toString(36).slice(2, 2 + n) },
  setTimeout, clearTimeout, setInterval, clearInterval,
  Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set,
  Uint8Array, ArrayBuffer, TextDecoder, TextEncoder, Buffer, URLSearchParams, URL,
  encodeURIComponent, decodeURIComponent, btoa: (s) => Buffer.from(s, 'binary').toString('base64'),
  atob: (s) => Buffer.from(s, 'base64').toString('binary'),
  fetch, AbortController,
  crypto: globalThis.crypto,
};
sandbox.globalThis = sandbox;
sandbox.self = sandbox;
sandbox.window = sandbox;

const ctx = vm.createContext(sandbox);
try {
  vm.runInContext(code, ctx, { timeout: 20000, filename: 'plugin.js' });
} catch (e) {
  console.log('LOAD ERROR:', e.message);
}

const exp = moduleObj.exports;
console.log('exports keys:', exp && typeof exp === 'object' ? Object.keys(exp) : typeof exp);
console.log('platform:', exp?.platform, 'version:', exp?.version, 'srcUrl:', exp?.srcUrl);
console.log('methods:', exp?.methods ? Object.keys(exp.methods) : 'none');
console.log('supportedSearchType:', exp?.supportedSearchType);
console.log('需要的能力:', [...need.entries()]);

const M = exp?.methods ?? exp;
if (M?.search) {
  try {
    const r = await M.search('周杰伦', 1, 'music');
    console.log('search ok, isEnd=', r?.isEnd, 'count=', r?.data?.length);
    const first = r?.data?.[0];
    console.log('第一条:', JSON.stringify(first)?.slice(0, 400));
    if (first && M?.getMediaSource) {
      const src = await M.getMediaSource(first, 'standard');
      console.log('getMediaSource:', JSON.stringify(src)?.slice(0, 300));
    }
  } catch (e) {
    console.log('SEARCH ERROR:', e.message);
    console.log('--- 请求日志 ---');
    for (const l of log.slice(-20)) console.log(' ', l);
    console.log('--- 请求日志 ---');
    for (const l of log.slice(-20)) console.log(' ', l);
  }
}
process.exit(0);
