// 探针：检查插件登录相关接口的「调用形态」
//   node tools/probe-mf-login.mjs <插件.js>
// 会依次试 getLoginSession / pollLoginStatus / getUserPlaylists 的几种入参，
// 打印各自是否可用 —— 用来确认 App 里的调用方式和插件一致。

import fs from 'node:fs';
import vm from 'node:vm';

const src = process.argv[2];
if (!src) {
  console.log('用法: node tools/probe-mf-login.mjs <插件.js>');
  process.exit(1);
}
const code = src.startsWith('http') ? await (await fetch(src)).text() : fs.readFileSync(src, 'utf8');

const log = [];
function makeAxios() {
  const request = async (config) => {
    const { url, method = 'GET', headers = {}, data, params, timeout = 15000 } = config || {};
    let full = url;
    if (params && typeof params === 'object') {
      const qs = new URLSearchParams(params).toString();
      full += (full.includes('?') ? '&' : '?') + qs;
    }
    const res = await fetch(full, {
      method: method.toUpperCase(),
      headers,
      body: typeof data === 'string' ? data : data ? JSON.stringify(data) : undefined,
      signal: AbortSignal.timeout(timeout),
    });
    const text = await res.text();
    let parsed = text;
    try { parsed = JSON.parse(text); } catch {}
    return { data: parsed, status: res.status, statusText: res.statusText, headers: {}, config };
  };
  const axios = (cfg) => request(cfg);
  axios.request = request;
  axios.get = (u, cfg = {}) => request({ ...cfg, url: u, method: 'GET' });
  axios.post = (u, d, cfg = {}) => request({ ...cfg, url: u, method: 'POST', data: d });
  axios.create = () => makeAxios();
  axios.default = axios;
  return axios;
}

const moduleObj = { exports: {} };
const sandbox = {
  console: { log: (...a) => log.push(a.join(' ')), info: () => {}, warn: () => {}, error: (...a) => log.push('[err]' + a.join(' ')) },
  module: moduleObj,
  exports: moduleObj.exports,
  require: (n) => { if (n === 'axios') return makeAxios(); throw new Error('MODULE_NOT_FOUND: ' + n); },
  setTimeout, clearTimeout, setInterval, clearInterval,
  Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set,
  Uint8Array, ArrayBuffer, TextDecoder, TextEncoder, Buffer, URL, URLSearchParams,
  encodeURIComponent, decodeURIComponent, globalThis: null,
};
sandbox.globalThis = sandbox;
const ctx = vm.createContext(sandbox);
try {
  vm.runInContext(code, ctx, { timeout: 30000 });
} catch (e) {
  console.log('LOAD ERROR:', e.message);
  process.exit(1);
}

const api = moduleObj.exports;
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const show = (label, value) => {
  const text = JSON.stringify(value);
  console.log(`  ${label}: ${String(text).slice(0, 220)}`);
};

console.log('导出的方法:', Object.keys(api).join(', '));
console.log('平台:', api.platform, '| 版本:', api.version);
console.log('loginMethods:', JSON.stringify(api.loginMethods));

// ---- getLoginSession ----
console.log('\n== getLoginSession ==');
let session = null;
for (const args of [[], [{ method: api.loginMethods?.[0]?.key }]]) {
  try {
    const r = await api.getLoginSession(...args);
    show(`args=${JSON.stringify(args)}`, r);
    if (r?.session) { session = r.session; break; }
  } catch (e) {
    console.log(`  args=${JSON.stringify(args)} ERROR: ${e.message}`);
  }
}
if (!session) { console.log('拿不到 session，后面的轮询跳过'); process.exit(0); }

// ---- pollLoginStatus 形态 ----
console.log('\n== pollLoginStatus ==');
for (const args of [[session], [{ session }], [session, api.loginMethods?.[0]?.key]]) {
  try {
    const r = await api.pollLoginStatus(...args);
    show(`args=${JSON.stringify(args).slice(0, 60)}`, r);
  } catch (e) {
    console.log(`  args=${JSON.stringify(args).slice(0, 60)} ERROR: ${e.message}`);
  }
  await wait(300);
}

// ---- getUserPlaylists 形态 ----
console.log('\n== getUserPlaylists ==');
for (const args of [[1], [session, 1], [{ session, page: 1 }]]) {
  try {
    const r = await api.getUserPlaylists(...args);
    const list = r?.data ?? r;
    console.log(`  args=${JSON.stringify(args).slice(0, 60)} → ${Array.isArray(list) ? list.length + ' 个歌单' : typeof list}`);
    if (Array.isArray(list) && list.length) show('  第一个', { id: list[0]?.id, title: list[0]?.title });
  } catch (e) {
    console.log(`  args=${JSON.stringify(args).slice(0, 60)} ERROR: ${e.message}`);
  }
  await wait(300);
}

// ---- getAccountInfo ----
console.log('\n== getAccountInfo ==');
try {
  const r = await api.getAccountInfo();
  show('结果', r);
} catch (e) {
  console.log('  ERROR:', e.message);
}

process.exit(0);
