import fs from 'node:fs'
import path from 'node:path'
const v=path.resolve(import.meta.dirname,'..')
if(JSON.parse(fs.readFileSync(v+'/manifest.json')).status!=='draft')throw Error('Read-only version')
const src=JSON.parse(fs.readFileSync(v+'/data/beats.json'))
const track=JSON.parse(fs.readFileSync(v+'/manifest.json')).settings
const shots=[]
const {entries:features,directory}=JSON.parse(fs.readFileSync(v+'/data/features.json'))
const nearest=time=>src.pulses.reduce((a,b)=>Math.abs(b[1]-time)<Math.abs(a[1]-time)?b:a)
function cut(time,id,cam,end,opt={}){
 const [pulse,match]=nearest(time)
 const from=time===0?0:Math.round(match*track.fps)
 if(shots.length)shots.at(-1).to=from
 const [desc,title]=features[id-1]
 shots.push({id,title,desc,from,to:track.target_frames,pulse:time===0?null:pulse,cue:time===0?0:match,cam,end,...opt})
}
// 01. The propeller's axis becomes the fan axis. Keep the detached pieces
// visible through the sustained notes before the final, faster return.
cut(0,1,[6,6,2.8,0,1.42,4.22,.07,.01,0],[13,10,4,0,1.49,4.1,.055,0,0],{light:1})
cut(1.29,1,[14,10,5.8,0,1.6,3.46,.08,0,-4],[34,9,8,0,1.95,3.1,.06,0,-6],{light:1})
cut(2.49,1,[36,11,14.7,0,1.9,.35,.05,-.04,-5],[68,18,15.4,0,1.9,.2,.04,-.04,1],{action:'burst',light:1.2})
cut(7.29,1,[64,4,13,0,1.8,0,.08,-.075,4],[88,2,15.2,0,1.7,0,.07,-.06,-1],{light:1.3})
cut(8.89,2,[3,0,2.46,6.08,1.91,6.21],[22,1,4.7,6.08,1.91,6.48,.06],{mode:'fan',light:1})
const turbine={mode:'fan',action:'burst',light:.55,hold:[10.49,14.89]}
cut(10.49,2,[26,2,8,6.08,1.91,6.05,.075,0,0,-4],[55,12,16,6.08,1.91,6.35,.02,-.03,0,-7],turbine)
cut(12.49,2,[31,1,6.55,6.08,1.91,9.03,.04,-.034,0,-6],[48,6,6.95,6.08,1.91,8.96,.035,-.045,0,-8],{...turbine})
cut(13.69,2,[61,8,16.7,6.08,1.91,6.32,.035,-.03,0,-7],[72,5,14.3,6.08,1.91,6.05,.043,-.025,0,-3],turbine)
cut(15.29,2,[32,6,45,0,4.8,1,.015,-.04,-8],[67,3,48,0,4.8,.5,.012,-.058,-1],{light:1.15})
cut(18.49,3,[104,0,13.8,9.95,2.85,5.06,-.06],[126,4,14.3,9.95,2.85,4.95,-.07],{light:2.15})
cut(20.09,3,[-36,9,77,0,6,1,0,-.06,9,3],[-59,4,77,0,6,.5,0,-.05,6,0],{light:-.53})
cut(22.89,4,[58,4,21,0,6,30,.08],[38,7,27,0,5.8,28,.055],{light:1.1})
cut(24.89,4,[33,4,84,0,5.2,3,.01,-.045,-3],[60,1,86,0,4.3,2,.015,-.04,1],{action:'burst',light:1.31})
cut(29.29,5,[45,2,86,0,6,0,.02,-.045,0],[66,5,97,0,6.7,.5,.02,-.04,-3],{light:1.31})
cut(31.29,5,[86,2,43,0,7,19,0,0],[92,2,48,0,7,15,0,0],{light:1.42})
cut(32.69,6,[91,2,48,0,6,15,0,0],[86,2,63,0,6,9,0,0],{light:1.42})
cut(34.49,6,[21,7,98,0,8,0,.01,-.05,1],[4,3,105,0,7.4,0,0,-.06,0],{light:1})
cut(36.49,7,[47,5,83,0,9,3,0,-.03],[24,6,72,0,9,11,0,-.02],{mode:'ground',action:'whale',light:.38})
cut(40.49,8,[-9,5,103,0,5,1,0,-.07],[12,9,102,0,5,1,0,-.07],{mode:'air',action:'burst',light:.05})
cut(43.29,8,[45,4.2,53,0,7,23,.06],[21,6,43,0,7.7,27,.1],{mode:'ground',action:'open',light:1.41})
cut(46.49,9,[136,6,65,0,6,-1,.01,-.06],[166,6,49,0,5,-8,0,-.055],{mode:'ground',action:'ramp',light:2.5})
cut(49.29,9,[180,-1,14,0,3.15,-16,.05],[179,-1,10,0,3.45,-15,.08],{mode:'ground',action:'ramp',stroke:[1,1],light:3.6})
cut(50.49,10,[31,4,48,0,4.5,1,0,-.03,-6],[62,2,50,0,4.4,1,.02,-.028,2],{action:'water',stroke:[.71,.71],light:1.22})
cut(52.89,10,[42,-38,28,0,1,5,.03,-.04,0],[64,-52,26,0,1,4,.05,-.04,0],{action:'water',stroke:[.72,1],light:1})
cut(54.89,11,[27,3,36,0,3.2,0,0,-.04],[63,5,36,0,3.3,0,.04,-.03],{action:'osprey',stroke:[.36,1],light:1.14})
// The first camera watches the fan door. A low side view then holds
// the front downwash and the swivelling rear nozzle in one shot.
cut(58.09,12,[-73,36,13.2,0,2.7,1.75,.026],[-84,55,10.6,0,2.85,2.28,.035],{action:'lift',stroke:[.408,.777],swivel:[.41,.642],light:-1.22})
cut(60.09,12,[-104,1,21.3,0,1.24,-.52,0,-.015],[-89,-3,20.9,0,1.04,-.26,0,-.02],{action:'lift',stroke:[.777,1],swivel:[.642,1],light:-.95})
cut(62.89,13,[168,6,7,0,2.04,-7,.07],[190,0,8.7,0,2,-6.8,.09],{action:'nozzle',light:2.95})
cut(64.09,13,[133,22,24.5,0,2,-.25,0,-.05,-6],[106,12,24,0,2,0,0,-.075,-9],{light:2.55})
cut(65.69,14,[172,4,13,0,2.1,-6.5,.045],[136,12,17,0,2,-6,.04],{action:'burst',light:2.66})
cut(67.69,14,[-48,15,22.7,0,2,.55,0,-.04,7],[-33,6,22,0,2,.6,0,-.06,13],{light:.01,side:-1})
cut(68.89,15,[6,5,16.35,0,2.1,.8,0,-.035,0],[26,8,16.9,0,2,.65,.024,-.048,-5],{light:.96})
cut(70.89,16,[26,8,19.6,0,2.4,.7,.032,-.04,-5],[46,12,23.3,0,2.44,.6,.038,-.045,-10],{action:'pitch',stroke:[.07,.29],light:1.3})
cut(72.89,16,[39,18,24,0,2.32,.3,.045,-.022,-6],[67,25,28,0,2.28,.15,.024,-.027,1],{action:'burst',light:1.3})
cut(76.49,16,[59,6,24.5,0,2.4,.55,.015,-.05,-3],[75,2,28,0,2.35,0,.014,-.063,1],{light:1.34})
cut(77.69,17,[23,9,23.6,0,2.4,0,.01,-.04,-4],[33,15,24,0,2.4,0,.01,-.045,-5],{light:1.28})
cut(78.89,17,[2,83,44,0,2.2,0,0,-.026],[-3,87,45,0,2.2,0,0,-.028],{mode:'ground',action:'sweep',light:1.2,focal:2.85})
cut(81.69,18,[51,8,73,0,4.6,0,.015,-.043,-2],[71,5,76,0,4.6,0,.016,-.047,1],{light:1.21})
cut(83.29,18,[63,1,19,0,5,23,.055,-.08],[88,2,21,0,4.2,23,.053,-.08],{mode:'ground',action:'droop',light:1.75})
cut(85.69,19,[56,4,39.6,0,2.7,0,.012,-.059,-6],[35,10,34,0,2.7,0,.01,-.037,-8],{light:1.3})
cut(86.89,19,[71,36,40,0,2.6,0,.018,-.04,-4],[88,54,42,0,2.6,0,.015,-.04,0],{light:1.53})
cut(88.09,20,[8,14,65,0,2,0,0,-.025,-4],[2,29,65,0,2,0,0,-.03,0],{light:1.3})
cut(89.29,20,[2,65,63,0,2,0,0,-.042],[0,86,67,0,2,0,0,-.05],{light:.95})
cut(90.89,8,[0,4,51,-39,7,1,0,-.025],[0,5,122,-7.5,7.2,0,0,-.042],{duo:[-54,3.6,0],focal:5.6,light:.94})
cut(94.89,8,[28,3,114,0,7,0,.03,-.061,0],[48,0,122,0,7,0,.01,-.07,-4],{light:1.06})
// Both the arrival and the close follow measured onsets on the original
// audio. Keep a short, still assembled interval after the closing accent.
for(const r of shots)if(r.action==='burst'){
 const begin=r.hold?r.hold[0]:r.cue,finish=r.hold?r.hold[1]:(r.to/track.fps-((r.to-r.from)/track.fps>=80/30?.4:0))
 r.attack=Math.round(nearest(begin)[1]*track.fps)
 r.closed=Math.min(Math.round(nearest(finish)[1]*track.fps),r.hold?Infinity:r.to-1)
 delete r.hold
}
if(shots.some((c,i)=>c.to<=c.from||i&&c.from!==shots[i-1].to)||new Set(shots.map(s=>s.id)).size!==20)throw Error('sequence')
const chapters=features.map(([feature,model],i)=>({title:feature+' · '+model,frame:shots.find(x=>x.id===i+1).from}))
chapters.push({title:'翼展 88.40 米与 11.28 米 · 安-225 和 P-51D',frame:shots[43].from})
for(const [i,ch] of chapters.entries())ch.end=chapters[i+1]?.frame??track.target_frames
for(const [i,r] of shots.entries()){
 r.chapter=i<43?r.id-1:20
 r.menu=[...features[r.id-1]]
 r.directory=directory
 r.entry=chapters[r.chapter].frame
 r.exit=chapters[r.chapter].end
 // Most shots share a fixed upper-left feature line. Use a different
 // corner only when the airframe or a demonstration occupies that space.
 r.high=![3,4,9,10,18,22,23,24,27,28,29,30,35,39,40,42,43].includes(i)
 if([10,24,26,30].includes(i))r.side=-1
 if(i===0)r.high=true
 if(i===43)r.menu=['翼展是野马的几倍？','安-225 梦想号']
 if(i===44)r.menu=['世界飞机图鉴','20 架飞机']
 if(i===25)r.menu=['机背升力风扇','F-35B']
 if(i===26)r.menu=['尾喷口向下转','F-35B']
 if(i===19)r.menu=['机鼻向上开启',r.title]
 if(i===23)r.menu=['八扇投水舱门',r.title]
 if(i===8)r.menu=['翼下双涡扇',r.title]
 if(i===12)r.menu=['弯曲上翘的翼尖',r.title]
 if(i===39)r.menu=['机鼻两侧的边条',r.title]
 if(i===42)r.menu=['锯齿形后缘',r.title]
 if(i>=4&&i<8)r.menu[1]='C919  /  LEAP-1C'
}
// Identical adjacent captions never blink at a camera cut.
for(const [i,r] of shots.entries()){
 const same=b=>b&&!r.silent&&!b.silent&&!r.duo&&!b.duo&&r.high===b.high&&r.side===b.side&&r.menu.join()===b.menu.join()&&i!==3&&shots[3]!==b
 r.holdIn=!!same(shots[i-1])
 r.holdOut=!!same(shots[i+1])
}
fs.writeFileSync(v+'/data/storyboard.json',JSON.stringify({project_id:'AIRCRAFT_ATLAS',version:path.basename(v),variant:'main',fps:track.fps,chapters,shots},null,2)+'\n')
console.log(shots.length,'shots',chapters.length,'chapters')
