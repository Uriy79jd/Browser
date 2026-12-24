// Prototype of the plumage drawing. Same arithmetic will be ported to Swift.
const hex=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16));
const mix=(a,b,t)=>{a=hex(a);b=hex(b);return '#'+a.map((v,i)=>Math.round(v+(b[i]-v)*t).toString(16).padStart(2,'0')).join('')};
function feather(S,th,L,W,bend,N=30){
  const d=[Math.cos(th),Math.sin(th)],n=[-d[1],d[0]],A=[],B=[],mid=[];
  for(let i=0;i<=N;i++){const s=1-Math.pow(1-i/N,1.7);
    const cx=S[0]+d[0]*L*s+n[0]*bend*L*s*s, cy=S[1]+d[1]*L*s+n[1]*bend*L*s*s;
    const tip=s>0.7?Math.sqrt(Math.max(0,1-Math.pow((s-0.7)/0.3,2.3))):1, h=W*(0.62+0.38*Math.min(1,s/0.7))*tip;
    const tx=d[0]+n[0]*2*bend*s,ty=d[1]+n[1]*2*bend*s,m=Math.hypot(tx,ty),nx=-ty/m,ny=tx/m;
    A.push([cx+nx*h*1.15,cy+ny*h*1.15]);B.push([cx-nx*h*0.7,cy-ny*h*0.7]);mid.push([cx,cy]);}
  return {out:A.concat(B.slice().reverse()),lead:B,mid};
}
const path=(c,p,close=true)=>{c.beginPath();p.forEach((q,i)=>i?c.lineTo(...q):c.moveTo(...q));if(close)c.closePath()};
function wing(c,w,h,T,spread=1){
  const g=c.createLinearGradient(0,0,0,h);T.ground.forEach((k,i)=>g.addColorStop(i/(T.ground.length-1),k));c.fillStyle=g;c.fillRect(0,0,w,h);
  const u=Math.min(w,h*0.62), F=T.form, X=x=>w/2+(F.flip?-1:1)*(x-0.5)*Math.max(w,u);
  for(const tier of T.tiers){
    const n=tier.n;
    for(let i=0;i<n;i++){
      const t=n>1?i/(n-1):0;
      const px=F.ax+(F.bx-F.ax)*t, py=F.ay+(F.by-F.ay)*t+F.sag*Math.sin(Math.PI*t);
      const S=[X(px),u*(py+(tier.drop||0))];
      let a=F.a0+(F.a1-F.a0)*Math.pow(t,F.pow||1); a=90+(a-90)*(0.35+0.65*spread); if(F.flip)a=180-a;
      const L=u*tier.len*(tier.l0+(1-tier.l0)*Math.pow(t,1.2))*(0.86+0.14*spread), W=u*tier.wid;
      const f=feather(S,a*Math.PI/180,L,W,(F.flip?-1:1)*F.bend);
      const lead=F.flip?f.lead:f.lead;
      for(const [o,al] of [[.034,.07],[.020,.08],[.008,.12]]){c.save();c.translate(0,u*o);path(c,f.out);c.fillStyle='rgba('+T.shade+','+al*(T.depth||1)+')';c.fill();c.restore();}
      const e=f.mid[f.mid.length-1],cs=tier.colors[i%tier.colors.length];
      const lg=c.createLinearGradient(S[0],S[1],e[0],e[1]);cs.forEach(([p,k])=>lg.addColorStop(p,k));
      path(c,f.out);c.fillStyle=lg;c.fill();
      path(c,f.mid.slice(0,-4),false);c.strokeStyle='rgba('+T.shade+',0.13)';c.lineWidth=u*.0035;c.stroke();
      path(c,f.out);c.strokeStyle='rgba(255,255,255,'+(T.rim??0.30)+')';c.lineWidth=u*.0022;c.stroke();
    }}
}
const solid=(...ks)=>ks.map(k=>Array.isArray(k)?k:[[0,k],[1,k]]);
const THEMES={tern:{ground:['#EEF1F4','#D3D9E0'],shade:'30,38,52',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:true},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#C9D0D9'],[0.7,'#A9B3C0'],[0.83,'#23272F'],[1,'#121419']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#D5DBE2'],[1,'#F9FAFB']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#B9C2CD'],[1,'#D5DBE2']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#EEF1F4'],[1,'#FFFFFF']]]}]},
kingfisher:{ground:['#0B2F78','#08205A'],shade:'2,10,40',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:false},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#0A3E94'],[0.7,'#0B61C4'],[1,'#1688DC']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#0C87C9'],[1,'#25CFE2']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#D94E08'],[1,'#FF8526']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#FFE9CC'],[1,'#FFFFFF']]]}]},
flamingo:{ground:['#FFD3D8','#FFBCC6'],shade:'130,10,50',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:false},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#F6446A'],[0.74,'#FF6E86'],[0.87,'#33121F'],[1,'#1C0A14']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#F03E63'],[1,'#FF6F85']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#FF7F6B'],[1,'#FFA590']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#FFC2C6'],[1,'#FFE3E3']]]}]},
mallard:{ground:['#10352A','#0A211A'],shade:'0,14,10',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:true},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#6B5B4B'],[1,'#A8957E']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#1D2FA0'],[0.78,'#3B4DE2'],[0.8,'#11131C'],[0.87,'#11131C'],[0.89,'#FFFFFF'],[1,'#FFFFFF']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#0A4B37'],[1,'#129268']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#D99E00'],[1,'#FFD136']]]}]},
puffin:{ground:['#E9EDED','#C9D2D5'],shade:'14,20,30',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:false},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#151920'],[1,'#303947']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#E8ECEC'],[1,'#FFFFFF']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#E8450C'],[1,'#FF7A1F']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#FFBB1C'],[1,'#FFD868']]]}]},
goldfinch:{ground:['#EAD8A6','#D9BE7C'],shade:'50,28,4',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:true},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#17130F'],[0.86,'#241D16'],[0.88,'#FFFDF6'],[1,'#FFFDF6']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#EDAE00'],[1,'#FFD21C']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#17130F'],[1,'#2C241B']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#A9101B'],[1,'#E5262F']]]}]},
roller:{ground:['#BFE6D8','#8FCDBF'],shade:'30,20,80',form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:false},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#1E3FBF'],[0.65,'#2D5BE8'],[1,'#152C86']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#27B5DB'],[1,'#86E6F0']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#9A55C4'],[1,'#CF97EA']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#5E9A3C'],[1,'#9BCF63']]]}]},
raven:{ground:['#08090D','#000000'],shade:'0,0,0',rim:.16,depth:3,form:{ax:1.16,ay:-.30,bx:-.02,by:-.16,sag:.05,a0:70,a1:122,bend:.13,flip:true},tiers:[{n:13,len:2.55,l0:.42,wid:.128,drop:0,colors:[[[0,'#0B0C12'],[0.55,'#1A2146'],[1,'#3E4FB0']]]},{n:13,len:1.72,l0:.50,wid:.118,drop:0,colors:[[[0,'#0B0C12'],[0.55,'#142C38'],[1,'#2A7488']]]},{n:13,len:1.12,l0:.58,wid:.104,drop:0,colors:[[[0,'#0D0E15'],[1,'#3B2A66']]]},{n:13,len:.66,l0:.70,wid:.092,drop:0,colors:[[[0,'#0B0B10'],[1,'#22232F']]]}]}};
const GROUND={"tern": ["#EEF1F4,#D3D9E0", "#1A1D23,#0E1013"], "kingfisher": ["#D6ECF6,#AED6EA", "#0B2C6E,#061A45"], "flamingo": ["#FFDDE0,#FFC3CB", "#3A1222,#1E0911"], "mallard": ["#E2E8D8,#C3D0B8", "#10352A,#081A14"], "puffin": ["#E9EDED,#C9D2D5", "#161B22,#0A0D11"], "goldfinch": ["#F3E6C0,#E0CB92", "#2A1F0D,#140E05"], "roller": ["#C9EADF,#97D2C5", "#10264A,#081327"], "raven": ["#DADCE6,#B9BDCF", "#08090D,#000000"]};