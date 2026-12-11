import vm from 'node:vm';
import fs from 'node:fs';

const src = process.argv[2];
const code = fs.existsSync(src) ? fs.readFileSync(src, 'utf8') : await (await fetch(src, { signal: AbortSignal.timeout(25000) })).text();

function makeAxios() {
  const request = async (c) => {
    const { url, method = 'GET', headers = {}, data, params, timeout = 15000 } = c || {};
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
    return { data: await res.text(), status: res.status, headers: {} };
  };
  const a = (c) => request(c);
  a.request = request;
  a.get = (u, c = {}) => request({ ...c, url: u, method: 'GET' });
  a.post = (u, d, c = {}) => request({ ...c, url: u, method: 'POST', data: d });
  a.create = () => makeAxios(); a.default = a;
  return a;
}

const moduleObj = { exports: {} };
const sandbox = {
  console: { log: () => {}, error: () => {}, info: () => {}, warn: () => {} },
  module: moduleObj, exports: moduleObj.exports,
  require: (n) => { if (n === 'axios') return makeAxios(); throw new Error('NO ' + n); },
  env: { userVariables: {} },
  utils: { randomString: (n = 8) => Math.random().toString(36).slice(2, 2 + n) },
  setTimeout, clearTimeout, setInterval, clearInterval,
  Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set,
  Uint8Array, ArrayBuffer, TextDecoder, TextEncoder, Buffer, URLSearchParams, URL,
  encodeURIComponent, decodeURIComponent,
  btoa: (s) => Buffer.from(s, 'binary').toString('base64'),
  atob: (s) => Buffer.from(s, 'base64').toString('binary'),
  fetch, AbortController, crypto: globalThis.crypto,
};
sandbox.globalThis = sandbox; sandbox.self = sandbox; sandbox.window = sandbox;
const ctx = vm.createContext(sandbox);
vm.runInContext(code, ctx, { timeout: 20000 });

const exp = moduleObj.exports;
const login = await exp.getLoginSession();
console.log('getLoginSession:', JSON.stringify(login));
console.log('session 长度:', login.session?.length, '| qrText:', login.qrText?.slice(0, 80));

for (const args of [[login.session], [], [login]]) {
  try {
    const out = await exp.pollLoginStatus(...args);
    console.log('pollLoginStatus(参数个数=' + args.length + '):', JSON.stringify(out)?.slice(0, 300));
    break;
  } catch (e) {
    console.log('pollLoginStatus(参数个数=' + args.length + ') ERROR:', e.message);
  }
}

try {
  const acc = await exp.getAccountInfo();
  console.log('getAccountInfo():', JSON.stringify(acc)?.slice(0, 200));
} catch (e) { console.log('getAccountInfo() ERROR:', e.message); }
process.exit(0);
