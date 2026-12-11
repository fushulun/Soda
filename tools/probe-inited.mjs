import fs from 'node:fs'; import vm from 'node:vm';
const code = fs.readFileSync(process.argv[2],'utf8');
let inited = null; const handlers = {};
const lx = new Proxy({
  EVENT_NAMES:{request:'request',inited:'inited',updateAlert:'updateAlert',downloadInfo:'downloadInfo'},
  version:'2.0.0', env:'mobile',
  on(n,f){ if(n==='request') handlers.request=f; },
  send(n,d){ if(n==='inited') inited = d; },
  request(u,o,cb){ setTimeout(()=>cb&&cb(null,{statusCode:200,body:'{}',headers:{}}),0); return {abort(){}} },
}, { get:(t,p)=>t[p], set:(t,p,v)=>((t[p]=v),true) });
const sb = { console:{log:()=>{},info:()=>{},warn:()=>{},error:()=>{}}, setTimeout,clearTimeout,setInterval,clearInterval,
  Promise,JSON,Math,Date,Array,Object,String,Number,Boolean,RegExp,Error,Map,Set,Uint8Array,
  encodeURIComponent,decodeURIComponent,TextDecoder,TextEncoder,Buffer, lx };
sb.globalThis=sb; sb.self=sb; sb.window=sb;
vm.runInContext(code, vm.createContext(sb), {timeout:20000});
setTimeout(()=>{
  if(!inited){ console.log('没有 inited 事件'); process.exit(0); }
  console.log(JSON.stringify(inited, null, 2));
  process.exit(0);
}, 600);
