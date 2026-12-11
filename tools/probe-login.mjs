// 探针：看插件有没有登录能力，长什么样
import vm from 'node:vm';
import fs from 'node:fs';

const urls = process.argv.slice(2);

function makeAxios() {
  const request = async (config) => {
    const { url, method = 'GET', headers = {}, data, params, timeout = 15000 } = config || {};
    let full = url;
    if (params && typeof params === 'object') {
      const qs = new URLSearchParams(params).toString();
      full += (full.includes('?') ? '&' : '?') + qs;
    }
    const res = await fetch(full, {
      method: method.toUpperCase(), headers,
      body: data ? (typeof data === 'string' ? data : JSON.stringify(data)) : undefined,
      signal: AbortSignal.timeout(timeout),
    });
    const text = await res.text();
    let parsed = text; try { parsed = JSON.parse(text); } catch {}
    const h = {}; res.headers.forEach((v, k) => (h[k] = v));
    return { data: parsed, status: res.status, headers: h, config };
  };
  const axios = (c) => request(c);
  axios.request = request;
  axios.get = (u, c = {}) => request({ ...c, url: u, method: 'GET' });
  axios.post = (u, d, c = {}) => request({ ...c, url: u, method: 'POST', data: d });
  axios.create = () => makeAxios();
  axios.default = axios;
  return axios;
}

function run(code) {
  const moduleObj = { exports: {} };
  const sandbox = {
    console: { log: () => {}, info: () => {}, warn: () => {}, error: () => {} },
    module: moduleObj, exports: moduleObj.exports,
    require: (n) => {
      if (n === 'axios') return makeAxios();
      if (n === 'qs') return { stringify: (o) => new URLSearchParams(o).toString(), parse: () => ({}) };
      throw new Error('MODULE_NOT_FOUND: ' + n);
    },
    env: { userVariables: {} },
    utils: { randomString: (n = 8) => Math.random().toString(36).slice(2, 2 + n) },
    setTimeout, clearTimeout, setInterval, clearInterval,
    Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set,
    Uint8Array, ArrayBuffer, TextDecoder, TextEncoder, Buffer,
    URLSearchParams, URL, encodeURIComponent, decodeURIComponent,
    btoa: (s) => Buffer.from(s, 'binary').toString('base64'),
    atob: (s) => Buffer.from(s, 'base64').toString('binary'),
    fetch, AbortController, crypto: globalThis.crypto,
  };
  sandbox.globalThis = sandbox; sandbox.self = sandbox; sandbox.window = sandbox;
  const ctx = vm.createContext(sandbox);
  try { vm.runInContext(code, ctx, { timeout: 20000 }); }
  catch (e) { console.log('  LOAD ERROR:', e.message); }
  return moduleObj.exports;
}

for (const url of urls) {
  const name = url.split('/').pop();
  console.log('\n=== ' + name + ' ===');
  const code = fs.existsSync(url) ? fs.readFileSync(url, 'utf8') : await (await fetch(url, { signal: AbortSignal.timeout(25000) })).text();
  const exp = run(code);
  console.log('  platform:', exp.platform, '| version:', exp.version);
  const keys = Object.keys(exp).filter(k => /login|user|account|session|cookie/i.test(k));
  console.log('  相关导出:', keys.join(', ') || '(无)');
  for (const k of keys) console.log('   ', k, '=', typeof exp[k]);

  for (const k of ['userVariables', 'loginMethods']) {
    if (exp[k] !== undefined) {
      try { console.log('  ' + k + ' 内容:', JSON.stringify(exp[k]).slice(0, 700)); }
      catch (e) { console.log('  ' + k + ' 不可序列化'); }
    }
  }
  for (const fn of ['getLoginSession', 'pollLoginStatus', 'getAccountInfo', 'getUserPlaylists', 'getMediaSource', 'search']) {
    if (typeof exp[fn] === 'function') console.log('  参数个数', fn, '=', exp[fn].length);
  }

  for (const fn of ['getLoginSession']) {
    if (typeof exp[fn] === 'function') {
      try {
        const out = await exp[fn]();
        console.log('  ->', fn, '():', JSON.stringify(out)?.slice(0, 500));
      } catch (e) { console.log('  ->', fn, 'ERROR:', e.message); }
    }
  }
}
process.exit(0);
