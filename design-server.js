const http=require('http');
const fs=require('fs');
const DB='/opt/km-verify/server/data/db.json';
const PORT=8096;
function send(r,st,b,ct){r.writeHead(st,{'Content-Type':ct||'application/json; charset=utf-8','Cache-Control':'no-store'});r.end(typeof b==='string'?b:JSON.stringify(b))}
function body(req,cb){let raw='';req.on('data',c=>raw+=c);req.on('end',()=>{try{cb(JSON.parse(raw||'{}'))}catch(e){cb({})}})}
function readDB(){try{return JSON.parse(fs.readFileSync(DB,'utf8'))}catch(e){return {}}}
function writeDB(d){fs.writeFileSync(DB,JSON.stringify(d,null,2))}
const PAGE=fs.readFileSync('/opt/km-verify/server/design.html','utf8');
http.createServer((req,res)=>{
  const p=req.url.split('?')[0];
  if(p==='/'||p==='/design'){return send(res,200,PAGE,'text/html; charset=utf-8')}
  if(p==='/api/get'){const d=readDB();const s=d.settings||{};return send(res,200,{ok:1,settings:{buttonLayout:s.buttonLayout||'vertical',buttonOrder:s.buttonOrder||'paste,activate,trial,cancel',buttonSpacing:s.buttonSpacing===undefined?10:s.buttonSpacing,buttonHeight:s.buttonHeight===undefined?52:s.buttonHeight,contentTopRatio:s.contentTopRatio===undefined?-1:s.contentTopRatio,buttonPositions:s.buttonPositions||'paste:0.5,0.60;activate:0.5,0.70;trial:0.5,0.80;cancel:0.5,0.90',buttonWidthRatio:s.buttonWidthRatio===undefined?0.86:s.buttonWidthRatio,buttonLayout2:s.buttonLayout,pasteBtn:s.pasteBtn||'粘贴卡密',trialBtn:s.trialBtn||'免费试用 1 小时',activateBtn:s.activateBtn||'激活并进入',cancelBtn:s.cancelBtn||'取消',pasteEnabled:s.pasteEnabled!==false,trialEnabled:s.trialEnabled!==false,cancelEnabled:s.cancelEnabled!==false,accentColor:s.accent||'#2563eb'}})}
  if(p==='/api/save'&&req.method==='POST'){body(req,b=>{const d=readDB();d.settings=d.settings||{};Object.assign(d.settings,b);writeDB(d);send(res,200,{ok:1})});return}
  send(res,404,{ok:0})
}).listen(PORT,'127.0.0.1',()=>console.log('design on '+PORT));