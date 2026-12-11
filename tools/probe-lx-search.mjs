// 探针：跑一个洛雪音源，打印能力表，然后真的发一次 search
import fs from 'node:fs';
import vm from 'node:vm';
import crypto from 'node:crypto';

const file = process.argv[2];
const keyword = process.argv[3] || '周杰伦';
const code = fs.readFileSync(file, 'utf8');

let handler = null;
let caps = {};
const requests = [];

function toBuffer(v) {
  if (v instanceof ArrayBuffer) return Buffer.from(new Uint8Array(v));
  if (v && v.buffer instanceof ArrayBuffer) return Buffer.from(new Uint8Array(v.buffer));
  if (typeof v === 'string') return Buffer.from(v, 'binary');
  return Buffer.alloc(0);
}

const cryptoStub = {
  md5: (s) => crypto.createHash('md5').update(String(s)).digest('hex'),
  sha1: (s) => crypto.createHash('sha1').update(String(s)).digest('hex'),
  randomBytes: (n) => {
    const b = crypto.randomBytes(n);
    return b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength);
  },
  aesEncrypt: (buf, mode, key, iv) => {
    const m = String(mode).includes('ecb') ? null : toBuffer(iv);
    try {
      const c = crypto.createCipheriv(String(mode).replace('aes-', 'aes-'), toBuffer(key), m);
      return Buffer.concat([c.update(toBuffer(buf)), c.final()]).buffer;
    } catch (e) { return new ArrayBuffer(0); }
  },
  aesDecrypt: (buf, mode, key, iv) => {
    const m = String(mode).includes('ecb') ? null : toBuffer(iv);
    try {
      const d = crypto.createDecipheriv(String(mode).replace('aes-', 'aes-'), toBuffer(key), m);
      return Buffer.concat([d.update(toBuffer(buf)), d.final()]).buffer;
    } catch (e) { return new ArrayBuffer(0); }
  },
};

const accesses = [];
function traced(target, name) {
  return new Proxy(target, {
    get(t, k) { accesses.push(name + '.' + String(k)); return t[k]; },
  });
}

const lxRaw = {
  EVENT_NAMES: { request: 'request', inited: 'inited', updateAlert: 'updateAlert' },
  env: 'desktop',
  version: '2.0.0',
  currentScriptInfo: { name: 'probe', version: '1.0.0', author: 'probe', description: 'probe' },
  on(name, fn) { console.log('  [on]', name, typeof fn); if (name === 'request') handler = fn; },
  send(name, data) {
    console.log('  [send]', name, JSON.stringify(data)?.slice(0, 300));
    if (name === 'inited') caps = data?.sources || caps;
  },
  request(url, options, cb) {
    requests.push({ url, options });
    fetch(url, {
      method: options?.method || 'GET',
      headers: options?.headers,
      body: options?.body,
      signal: AbortSignal.timeout(15000),
    }).then(async (r) => {
      const buf = Buffer.from(await r.arrayBuffer());
      cb(null, {
        statusCode: r.status,
        headers: Object.fromEntries(r.headers),
        body: buf,
      });
    }).catch((e) => cb(e, null));
  },
  utils: {
    crypto: cryptoStub,
    buffer: {
      from: (v) => toBuffer(v).buffer.slice(0),
      bufToString: (b, fmt) => toBuffer(b).toString(fmt === 'hex' ? 'hex' : 'utf8'),
    },
  },
};

const lx = traced(lxRaw, 'lx');
lx.utils = traced(lxRaw.utils, 'lx.utils');

const sandbox = {
  lx, console, setTimeout, clearTimeout, setInterval, clearInterval,
  Promise, JSON, Math, Date, Array, Object, String, Number, Boolean, RegExp, Error, Map, Set,
  Uint8Array, ArrayBuffer, TextDecoder, TextEncoder, Buffer, URLSearchParams, URL,
  encodeURIComponent, decodeURIComponent,
};
sandbox.globalThis = sandbox;
sandbox.window = sandbox;

const ctx = vm.createContext(sandbox);
try { vm.runInContext(code, ctx, { timeout: 20000 }); }
catch (e) { console.log('LOAD ERROR:', e.message); console.log('STACK:', String(e.stack).split('\n').slice(0,3).map(l=>l.slice(0,200)).join('\n')); }

const tail = accesses.slice(-12);
if (tail.length) console.log('lx 访问（末 12 次）:', tail.join(', '));
console.log('=== 能力表 ===');
for (const [key, info] of Object.entries(caps)) {
  console.log(` ${key}  ${info.name}  actions=[${(info.actions || []).join(',')}]  q=[${(info.qualitys || []).join(',')}]`);
}
console.log('handler:', typeof handler);
if (!handler) process.exit(0);

const hasSearch = Object.values(caps).some((i) => (i.actions || []).includes('search'));
console.log('任一平台支持 search:', hasSearch);

const key = Object.keys(caps).find((k) => (caps[k].actions || []).includes('search'));
if (!key) { console.log('没有平台声明 search，跳过'); process.exit(0); }

try {
  const res = await handler({ source: key, action: 'search', info: { keyword, page: 1, type: 'music' } });
  const list = res?.list || res?.data || [];
  console.log(`=== search(${key}, "${keyword}") ===`);
  console.log('条数:', list.length);
  console.log('第一条:', JSON.stringify(list[0])?.slice(0, 400));
  console.log('第二条:', JSON.stringify(list[1])?.slice(0, 200));

  if (list[0]) {
    const info = { musicInfo: list[0] };
    try {
      const url = await handler({ source: key, action: 'musicUrl', info: { musicInfo: list[0], type: '320k' } });
      console.log('musicUrl:', String(url).slice(0, 160));
    } catch (e) { console.log('musicUrl ERROR:', e.message); }
    try {
      const lyric = await handler({ source: key, action: 'lyric', info });
      const text = typeof lyric === 'string' ? lyric : (lyric?.lyric || lyric?.rawLrc || '');
      console.log('lyric:', String(text).slice(0, 120).replace(/\n/g, ' | '));
    } catch (e) { console.log('lyric ERROR:', e.message); }
  }
} catch (e) {
  console.log('search ERROR:', e.message);
}
process.exit(0);
