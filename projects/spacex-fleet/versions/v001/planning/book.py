import os
from reportlab.pdfgen.canvas import Canvas
from reportlab.lib.colors import HexColor
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.utils import ImageReader
from PIL import Image
from pathlib import Path
import hashlib,json,math
V=Path(__file__).resolve().parents[1]
S=Path(os.environ.get('STUDIO_ROOT',V.parents[4]/'3d-studio'))
inv=json.loads((V/'data/inventory.json').read_text())
rows={x['id']:x for x in inv['inventory']}
sc=json.loads((V/'data/storyboard.json').read_text())['shots']
W,H=1080,648
for tag,weight in [('c','Light'),('b','Medium')]:fm.registerFont(TTFont(tag,'/System/Library/Fonts/STHeiti '+weight+'.ttc',subfontIndex=1))
for tag,p in [('a','Arial'),('d','Arial Bold'),('n','Arial Narrow Bold')]: fm.registerFont(TTFont(tag,'/System/Library/Fonts/Supplemental/'+p+'.ttf'))
D='#101216';P='#f4f4f1';R='#e43124';M='#58616b';G='#b0b6bf';L='#c9cbce';B='#242930';A='#ff5546'
c=Canvas(str(V/'output/pdf/SpaceX-Fleet.pdf'),pagesize=(W,H),pageCompression=1)
c.setCreator('SpaceX Fleet / Production planning');c.setSubject('110 秒工业短片分镜与本地模型选型');c.setTitle('SpaceX 飞行器图鉴 | 从猎鹰 1 号到星舰');c.setAuthor('SpaceX Fleet · 制作提案 v001')
def rect(x,y,w,h,col):
 c.setFillColor(HexColor(col));c.rect(x,H-y-h,w,h,fill=1,stroke=0)
def ln(x,y,u,v,col=L,w=.55):
 c.setStrokeColor(HexColor(col));c.setLineWidth(w);c.line(x,H-y,u,H-v)
def tx(x,y,s,z=14,col=D,f='c',align='l',maxw=None):
 s=str(s);size=fm.stringWidth(s,f,z)
 if maxw and size>maxw:z*=maxw/size
 c.setFont(f,z);c.setFillColor(HexColor(col))
 {'l':c.drawString,'r':c.drawRightString,'m':c.drawCentredString}[align](x,H-y,s)
def wrap(x,y,s,maxw,z,col,f='c',step=20):
 line=''
 for t in s:
  if fm.stringWidth(line+t,f,z)>maxw and t not in '。，？！、：':
   tx(x,y,line,z,col,f);y+=step;line=''
  line+=t
 tx(x,y,line,z,col,f);return y
def tm(s):return '%02d:%02d'%(s//60,s%60)
art={}
expected={p['path']:p['sha256'] for p in json.loads((V/'data/plates.json').read_text())}
def img(key,x,y,w,h,fit=False):
 path='output/spacecraft/'+key+'.png' if '/' in key else rows[key]['thumbnail']
 p=S/path
 if key not in art:
  if hashlib.sha256(p.read_bytes()).hexdigest()!=expected[path]:raise ValueError('Plate changed: '+path)
  im=Image.open(p);art[key]=(ImageReader(str(p)),im.size,im.getbbox(),path,hashlib.sha256(p.read_bytes()).hexdigest())
 reader,(iw,ih),(l,t,r,b),_,_=art[key]
 scale=(max if fit else min)(w/(r-l),h/(b-t))
 c.saveState();cp=c.beginPath();cp.rect(x,H-y-h,w,h);c.clipPath(cp,stroke=0)
 c.drawImage(reader,x+w/2-(l+r)/2*scale,H-y-h/2-(ih-(t+b)/2)*scale,iw*scale,ih*scale,mask='auto');c.restoreState()
def page(i,title,sub,dark=False):
 fg,bg,mut,rule,hot=(P,D,G,'#41464d',A) if dark else (D,P,M,L,R)
 rect(0,0,W,H,bg);rect(38,26,6,10,hot);tx(52,36,'SPACEX   /   FLEET     +     01:50',12,fg,'d');tx(1042,36,sub,13,mut,'b','r')
 ln(38,51,1042,51,rule);tx(38,92,title,30,fg,'b');ln(38,608,1042,608,rule)
 tx(38,631,'SPACEX FLEET    /    V001     +     2027.01.01',10,mut,'d');tx(1042,631,'%02d    /    15'%i,11,fg,'d','r')
 c.bookmarkPage('p'+str(i));c.addOutlineEntry(title,'p'+str(i))
def done():c.showPage()
page(1,'SpaceX 飞行器图鉴','影片提案     /     110 秒     /     30 镜',True)
tx(38,151,'从猎鹰 1 号',41,P,'b');tx(38,204,'到星舰',41,P,'b')
tx(39,259,'一枚火箭升空后，',21,G,'c');tx(39,290,'哪几部分能回来？',21,P,'b')
tx(39,370,'01',13,A,'d');tx(76,370,'从喷口看动力',16,P,'b')
tx(39,407,'02',13,A,'d');tx(76,407,'从载荷看用途',16,P,'b')
tx(39,444,'03',13,A,'d');tx(76,444,'从着陆看回收',16,P,'b')
tx(38,538,'4 个系列   /   8 种整箭构型',15,P,'b')
tx(38,566,'26 个入镜模型，另附完整图库',14,G)
c.saveState()
cp=c.beginPath();cp.rect(362,H-501,675,426);c.clipPath(cp,stroke=0)
c.linearGradient(0,H-75,0,H-501,[HexColor(t) for t in ['#262a32','#555b64','#343a42','#181c22']],[0,.32,.73,1])
c.restoreState()
for h in range(0,121,10):
 y=501-h*3.18
 ln(345,y,1039 if h%20==0 else 354,y,'#646971' if h else G,.5)
 if h%20==0:tx(336,y+4,str(h),11,G,'a','r')
tx(336,95,'m',12,G,'d','r')
for x,key,name,h,num in zip([436,598,765,945],['falcon-1','falcon-9','falcon-heavy','starship-v3'],['猎鹰 1 号','猎鹰 9 号','重型猎鹰','星舰 V3'],[21.3,70,70,124.4],[1,9,27,33]):
 top=501-h*3.18
 img(key+'/front',x-65,top,130,501-top)
 tx(x,top-12,('~124' if h>100 else str(h))+' m',14,P,'d','m')
 tx(x,531,name,16,P,'b','m');tx(x,557,'一级 '+str(num)+' 台',14,A,'b','m')
tx(1041,592,'正视图按整箭高度对齐。星舰的 33 台仅计助推器，飞船另有 6 台。',12,G,'c','r')
done()
for j,title in enumerate(['从一台梅林到九台梅林','从一枚一级落地，到两枚同时回来','打开火箭顶端，看看谁在里面','星舰先练着陆，再与助推器合体','两次捕获，一张合影']):
 page(j+2,title,'分镜     /     '+tm(sc[j*2]['start'])+'   -   '+tm(sc[j*2+1]['end']),j%2==0)
 dark=j%2==0;fg,mut,hot,rule=(P,G,A,'#40454d') if dark else (D,M,R,L)
 for k in range(2):
  idx=j*2+k;s=sc[idx];y=120+k*245
  tx(38,y+17,'%02d'%(idx+1),22,hot,'n');tx(82,y+16,tm(s['start'])+'   -   '+tm(s['end']),15,fg,'d')
  tx(510,y+16,s['models'],14,mut,'b','r',303)
  if idx==9:
   rect(38,y+33,474,130,'#444950')
   for a,(rocket,hgt) in enumerate(zip(['falcon-1','falcon-9','falcon-heavy','starship-v3'],[21.3,70,70,124.4])):
    img(rocket+'/front',58+115*a,y+156-hgt*.94,80,hgt*.94)
  for a,key in enumerate(s['plates'] if idx!=9 else []):
   x=38+a*160;rect(x,y+33,154,130,'#282d33' if (a+idx)%2==0 else '#d7d9da')
   img(key,x,y+33,154,130,'/' in key and not (idx==8 and a<2))
  x=541;tx(x,y+18,s['title'],22,fg,'b');tx(x,y+48,s['metric'],16,hot,'b')
  wrap(x,y+81,s['action'],490,15,mut,'c',22)
  rect(x,y+145,3,39,hot);wrap(x+14,y+159,s['voice'],479,16,fg,'b',23)
  beats=s['beats'];w=474/len(beats)
  for n,beat in enumerate(beats):
   x=38+w*n;ln(x,y+180,x+w-7,y+180,hot if not n else rule,1.3)
   tx(x,y+201,str(beat['seconds'])+'s',12,hot,'d');tx(x+23,y+201,beat['detail'],13,fg,'b','l',w-25)
  if k==0:ln(38,y+223,1042,y+223,rule)
 tx(540,631,'左侧为选材参考与镜头时长，竖线旁为拟用旁白。',11,mut,'c','m')
 done()
page(7,'正片要用哪些模型？','选型     /     26 份 GLB 与对应 Blender 工程')
tx(38,124,'按文件计数。星舰第 16 飞的两级分别建模，星链装载组也单独占一份。',15,M)
for k,(title,items,desc) in enumerate([
 ('整箭与级段',inv['selection']['整箭'],'4 个系列，8 种构型。第 16 飞合看 B23 和 S43。'),
 ('试验箭与原型',inv['selection']['试验箭与原型'],'两条试飞支线。'),
 ('龙飞船',inv['selection']['龙飞船'],'一代与二代，货运和载人。'),
 ('星链',inv['selection']['星链'],'3 型卫星与 1 组装载态。'),
 ('配套设备',inv['selection']['配套设备'],'1 件舱内设备与 4 件地面设备。')]):
 y=147+88*k;ln(38,y,1042,y)
 tx(38,y+38,'%02d'%len(items),27,R,'n');tx(85,y+36,title,17,D,'b')
 tx(38,y+62,desc,12,M,'c','l',290)
 for a,key in enumerate(items):
  labels='F1,F9 v1.0,F9 v1.1,F9 FT,F9 B5,Heavy,V3 / F12,B23,S43,蚱蜢,F9R,星虫,SN8,SN15,一代货运,二代货运,载人龙,v0.9,V2 Mini,V3,31-3 组,投放器,发射台,快断臂,2 号塔,捕获臂'.split(',')
  x=363+77*a;img(key,x-33,y+5,66,55)
  tx(x,y+77,labels[sum(inv['selection'].values(),[]).index(key)],12,D,'b','m',74)
done()
page(8,'同一个圆心，五种排布','工程图设计     /     一级发动机底视图')
tx(38,124,'从第一台梅林开始。每次换型号，保持中心轴不动。红色标出这一镜要看的位置。',15,M)
layout=json.loads((V/'data/engine-layouts.json').read_text())['positions']
def circle(x,y,r,color,width,fill=None):
 c.setStrokeColor(HexColor(color));c.setLineWidth(width)
 if fill:c.setFillColor(HexColor(fill))
 c.circle(x,H-y,r,fill=int(bool(fill)),stroke=1)
for k,(id,name,t,scale,r,detail) in enumerate([
 ('falcon-1','猎鹰 1 号','00:00',1,35,'单台梅林 1C'),
 ('falcon-9-v1-0','猎鹰 9 号 v1.0','00:12',45,20,'九台排成方阵'),
 ('falcon-9','猎鹰 9 号 Block 5','00:32',47,19.5,'外围八台，中心一台'),
 ('falcon-heavy','重型猎鹰','00:39',16,6.6,'三个芯级，各九台'),
 ('super-heavy-b23','超级重型 B23','01:23',17.4,9.5,'由外向内 20、10、3 台')]):
 x=133+k*203.5;y=297
 tx(x-94,172,t,13,R,'d');tx(x+94,172,'FIG. 0'+str(k+1),11,M,'d','r')
 ln(x-95,185,x+95,185);ln(x-96,y,x+96,y,'#a5a9ad');ln(x,y-102,x,y+102,'#a5a9ad')
 if k==3:
  for e in [-68,0,68]:circle(x+e,y,30,D,.65)
 else:
  circle(x,y,86,D,.8);circle(x,y,90,'#a3aaaf',.45)
  for n in range(60):
   theta=math.pi*n/30;co=math.cos(theta);si=math.sin(theta)
   ln(x+90*co,y+90*si,x+(96 if n%5==0 else 92)*co,y+(96 if n%5==0 else 92)*si,M,.6)
 for xx,zz in layout[id]:
  a,b=x+xx*scale,y+zz*scale
  highlight=[True,xx==0 and zz==0,xx!=0 or zz!=0,abs(xx)>2,math.hypot(xx,zz)<1.8][k]
  ink=R if highlight else D
  circle(a,b,r,ink,.9,P);circle(a,b,r*.8,ink,.5);circle(a,b,r*.54,ink,.45,ink)
 tx(x,445,str(len(layout[id])).zfill(2),40,D,'n','m')
 tx(x,475,name,16,D,'b','m');tx(x,499,detail,13,M,'c','m')
ln(38,532,1042,532)
tx(38,562,'剪辑提示',15,R,'b');tx(128,562,'白底底视图上的圆，与黑棚实拍感的喷口对齐。设备运动时收起数字，停稳后再给参数。',15,D,'b')
tx(38,590,'按本地模型节点投影。各栏独立缩放，圆圈表达发动机数量与排布，不代表喷口直径或推力。',12,M)
done()
page(9,'把参考片的质感放在哪些镜头里？','视觉与声音     /     R6 参考片约 128 秒',True)
def link(x,y,t,url,col=A):
 tx(x,y,t,13,col,'b');c.linkURL(url,(x,H-y-3,x+fm.stringWidth(t,'b',13),H-y+14),relative=0)
link(39,126,'观看 B 站原片   /   豹儿zzz   /   BV1bGmRzzEJv','https://www.bilibili.com/video/BV1bGmRzzEJv/')
tx(1042,126,'时间点取自原片抽看。下方图片均为 3D Studio 的模型参考图。',13,G,'c','r')
for j,(key,t,title,body) in enumerate([
 ('falcon-9/base','00:04  /  00:17','把图纸接到实物','用同一圆心对准喷口和图纸，九个圆的位置变化直接解释两代一级的差别。'),
 ('starship-s43/tiles','00:20  /  00:26','让光扫过表面','焦点从一条瓦缝移到下一片陶瓷。钢板是宽亮边，隔热瓦只留细碎反光。'),
 ('starship-pez-dispenser/chain','00:59  /  01:10','让设备真的工作','跟着滚轮移动。小窗只放大卡爪松开的瞬间，下一拍卫星从舱门滑出。'),
 ('starbase-chopsticks/rail','01:28  /  02:05','让观众感到重量','捕获前抽掉鼓点。塔臂接住箭体时用一声低响，烟雾散去才露出全貌。')]):
 x=38+254*j;rect(x,150,242,161,B);img(key,x,150,242,161,True)
 tx(x,337,t,13,A,'d');tx(x,366,title,19,P,'b')
 wrap(x,394,body,229,14,G,'c',21)
ln(38,463,1042,463,'#40454d');tx(38,491,'资料链接',15,P,'b')
sources=[('猎鹰 1 号第五飞','https://spaceflightnow.com/falcon/005/index.html'),('猎鹰 9 号规格','https://www.spacex.com/vehicles/falcon-9/'),('十飞十落','https://www.spacex.com/launches/sl-27'),('重型猎鹰规格','https://www.spacex.com/vehicles/falcon-heavy/'),('货运龙抵站','https://www.nasa.gov/image-article/spacex-dragon-grappled-by-canadarm2/'),('首次载人','https://www.nasa.gov/news-release/nasa-astronauts-launch-from-america-in-historic-test-flight-of-spacex-crew-dragon/'),('首批 60 星','https://spaceflightnow.com/2019/05/24/spacexs-first-60-starlink-broadband-satellites-deployed-in-orbit/'),('SN15 着陆','https://spaceflightnow.com/2021/05/05/starship-sn15-test-flight/'),('星舰规格','https://www.spacex.com/vehicles/starship/'),('第 16 飞','https://www.spacex.com/launches/starship-flight-16/')]
for i,(label,url) in enumerate(sources):link(38+i%5*203,519+i//5*27,label+'  +',url)
tx(38,586,'后附 127 项本地资产。红色编号表示选入本片，灰色编号留作查阅。历史概念、地面试验件和场景也收录其中。',14,P)
done()
groups=[]
for name in ['猎鹰','龙飞船','星链','星舰与前身','地面设备与场景']:
 items=[x for x in rows.values() if x['family']==name]
 if name=='星舰与前身':
  groups+= [(name+'   /   1',items[:29]),(name+'   /   2',items[29:])]
 else:groups.append((name,items))
num=0
for ix,(name,items) in enumerate(groups):
 page(10+ix,name,'3D STUDIO     /     本页 '+str(len(items))+' 项     /     红色编号为入镜模型')
 cols=6 if len(items)>24 else 5 if len(items)<=20 else 6
 nr=math.ceil(len(items)/cols);w=1004/cols;h=486/nr
 for a,o in enumerate(items):
  x=38+(a%cols)*w;y=110+(a//cols)*h;num+=1
  ln(x,y,x+w-10,y);tx(x,y+16,'%03d'%num,12,R if o['selected_as'] else '#737982','d')
  if o['selected_as']:rect(x,y+21,19,2,R)
  img(o['id'],x+23,y+4,w-53,h-40)
  tx(x+(w-9)/2,y+h-21,o['name'],12.5,D,'b','m',w-13)
  tx(x+(w-9)/2,y+h-6,o['configuration'],10,M,'c','m',w-15)
 done()
assert num==127
c.save()
