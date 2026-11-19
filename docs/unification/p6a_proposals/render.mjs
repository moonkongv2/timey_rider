// Proposal-artifact rendering only. Connects to an already running local
// headless Chrome; never launches or modifies the Flutter application.
import fs from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
const root=path.dirname(fileURLToPath(import.meta.url));
const port=process.env.P6A_CHROME_PORT||'9338';
const target=await fetch(`http://127.0.0.1:${port}/json/new?about:blank`,{method:'PUT'}).then(r=>r.json());
const ws=new WebSocket(target.webSocketDebuggerUrl);
await new Promise((resolve,reject)=>{ws.onopen=resolve;ws.onerror=reject});
let seq=0;const pending=new Map();
ws.onmessage=({data})=>{const m=JSON.parse(data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);m.error?p.reject(m.error):p.resolve(m.result)}};
const cdp=(method,params={})=>new Promise((resolve,reject)=>{const id=++seq;pending.set(id,{resolve,reject});ws.send(JSON.stringify({id,method,params}))});
const evaluate=async expression=>{const r=await cdp('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});if(r.exceptionDetails)throw new Error(JSON.stringify(r.exceptionDetails));return r.result.value};
await cdp('Page.enable');
async function load(url,w,h){
  await cdp('Emulation.setDeviceMetricsOverride',{width:w,height:h,deviceScaleFactor:1,mobile:false});
  await cdp('Page.navigate',{url});
  for(let i=0;i<100;i++){
    try{if(await evaluate(`location.href===${JSON.stringify(url)} && document.readyState==='complete'`))break}catch{}
    await new Promise(r=>setTimeout(r,40));
  }
  await evaluate(`(async()=>{await document.fonts.ready;await Promise.all([...document.images].map(i=>i.decode().catch(()=>{})));await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));return true})()`);
}
async function shot(name,full=false){
  const params={format:'png',captureBeyondViewport:full};
  if(full){await evaluate(`document.querySelector('.home-indicator')?.setAttribute('style','display:none')`);const m=await cdp('Page.getLayoutMetrics');params.clip={x:0,y:0,width:m.cssContentSize.width,height:m.cssContentSize.height,scale:1}}
  const r=await cdp('Page.captureScreenshot',params);
  await fs.writeFile(path.join(root,'png',name+'.png'),Buffer.from(r.data,'base64'));
}
await load(pathToFileURL(path.join(root,'index.html')).href,1440,1000);
const cases=await evaluate('window.proposalCases');
await fs.writeFile(path.join(root,'cases.json'),JSON.stringify(cases,null,2)+'\n');
const measurements=[];
for(const c of cases){
  const p=new URLSearchParams({mode:c.mode,s:c.s,b:c.b,lang:c.lang,scale:String(c.scale)});
  if(c.extra)for(const [k,v]of new URLSearchParams(c.extra))p.set(k,v);
  const url=pathToFileURL(path.join(root,'screen.html')).href+'?'+p;
  await load(url,c.w,c.h);
  const metrics=await evaluate(`(()=>{const rect=e=>{const r=e.getBoundingClientRect();return {x:r.x,y:r.y,width:r.width,height:r.height,bottom:r.bottom}};return {viewport:{width:innerWidth,height:innerHeight},safeInsets:{top:parseFloat(getComputedStyle(document.body).getPropertyValue('--safe-top')),bottom:parseFloat(getComputedStyle(document.body).getPropertyValue('--safe-bottom'))},content:{width:document.documentElement.scrollWidth,height:document.documentElement.scrollHeight},logo:rect(document.querySelector('.logo')),switcher:document.querySelector('.switcher')?rect(document.querySelector('.switcher')):null,intro:document.querySelector('.intro')?rect(document.querySelector('.intro')):null,entryActions:[...document.querySelectorAll('[data-entry-action]')].map(e=>({mode:e.dataset.entryAction,...rect(e)})),targets:[...document.querySelectorAll('.settings,.entry,.segmented a,.destination a')].map(e=>({label:e.textContent.trim()||e.getAttribute('aria-label'),...rect(e)})),images:[...document.images].map(i=>({src:i.getAttribute('src'),loaded:i.complete&&i.naturalWidth>0})),bodyFont:getComputedStyle(document.body).fontFamily}})()`);
  const result={...c,...metrics,horizontalOverflow:metrics.content.width>c.w,imagesLoaded:metrics.images.every(i=>i.loaded),targetsAtLeast48:metrics.targets.every(t=>t.width>=48&&t.height>=48),entryActionsAboveSafeBottom:metrics.entryActions.every(a=>a.bottom<=c.h-metrics.safeInsets.bottom)};
  measurements.push(result);
  await shot(c.id);
  if(c.scale>1||(c.mode==='entry'&&c.w<360))await shot(c.id+'-full',true);
  console.log(`${c.id}: overflow=${result.horizontalOverflow} images=${result.imagesLoaded} targets48=${result.targetsAtLeast48}${c.mode==='entry'?' entry-visible='+result.entryActionsAboveSafeBottom:''}`);
}
function board(title,items,width,height){return `<!doctype html><meta charset="utf-8"><style>*{box-sizing:border-box}body{margin:0;padding:28px;background:#f5eee4;color:#3d332b;font-family:-apple-system,'Apple SD Gothic Neo',sans-serif}h1{font-size:24px;margin:0 0 6px}p{font-size:14px;margin:0 0 20px;color:#7a6250}.frames{display:flex;gap:24px}h2{font-size:16px;margin:0 0 10px}.crop{height:${height}px;overflow:hidden;border:1px solid #d8c6b5;border-radius:24px}iframe{border:0;width:${width}px;height:844px;background:#fff8ef;display:block}</style><h1>${title}</h1><p>P6-a r1 · 시각 제안 / 최종 UI·브랜딩 미승인 · 실제 앱 자산 · logical px</p><div class="frames">${items.map(c=>`<div><h2>${c.label||c.id}</h2><div class="crop"><iframe src="screen.html?mode=${c.mode}&s=${c.s}&b=${c.b}&lang=${c.lang}&scale=${c.scale}"></iframe></div></div>`).join('')}</div>`}
const boards=[
 {id:'overview',title:'Timey Rider · 공용 진입과 양 모드 홈 헤더',items:cases.slice(0,3),w:390,h:844,vw:1278,vh:1000},
 {id:'switcher-comparison',title:'S1 segmented / S2 목적명 pill · 양방향 1탭 비교',items:['meal-s1-b1-ko-390','meal-s2-b1-ko-390','daily-s1-b1-ko-390','daily-s2-b1-ko-390'].map(id=>cases.find(c=>c.id===id)),w:390,h:610,vw:1696,vh:760},
 {id:'branding-comparison',title:'B1 Timey 단일 로고 / B2 작은 Yamyam mode 표식',items:['meal-s1-b1-ko-390','meal-s1-b2-ko-390'].map(id=>cases.find(c=>c.id===id)),w:390,h:700,vw:860,vh:850}
];
for(const b of boards){const dest=path.join(root,b.id+'.html');await fs.writeFile(dest,board(b.title,b.items,b.w,b.h));await load(pathToFileURL(dest).href,b.vw,b.vh);await evaluate(`new Promise(r=>setTimeout(r,300))`);await shot(b.id)}
await fs.writeFile(path.join(root,'measurements.json'),JSON.stringify({scope:'P6-a static proposal artifact checks only; no P6-d or native app verification',measurements},null,2)+'\n');
const bad=measurements.filter(c=>c.horizontalOverflow||!c.imagesLoaded||!c.targetsAtLeast48);
console.log(`Rendered ${cases.length} viewport proposals + full-scroll and comparison PNGs. Layout issues: ${bad.map(c=>c.id).join(', ')||'none'}`);
ws.close();
if(bad.length)process.exitCode=1;
