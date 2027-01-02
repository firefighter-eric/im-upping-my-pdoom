"""Compose the director's book with existing studio plates, without rendering film."""
from inventory import V,S,read,digest,Image
from reportlab.pdfgen.canvas import Canvas
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.utils import ImageReader
from reportlab.lib.colors import HexColor as hx
from functools import lru_cache
from io import BytesIO
out=V/'output/pdf';out.mkdir(parents=True,exist_ok=True)
for f,n in [('h','Medium'),('c','Light')]:fm.registerFont(TTFont(f,f'/System/Library/Fonts/STHeiti {n}.ttc',subfontIndex=1))
for f,n in [('r','Arial'),('b','Arial Bold'),('n','Arial Narrow Bold')]:fm.registerFont(TTFont(f,f'/System/Library/Fonts/Supplemental/{n}.ttf'))
inv=read(V/'data/inventory.json');data=read(V/'data/storyboard.json');shots=data['shots']
W,H=1280,720
C=Canvas(str(out/'Aircraft-Atlas.pdf'),pagesize=(W,H),pageCompression=1,invariant=True)
C.setTitle('世界飞机图鉴 | 20 架飞机的识别镜头与补机建议');C.setAuthor('Aircraft Atlas / v001')
ink='#0c2135';paper='#f4f6f5';soft='#dce6eb';navy='#132e45';blue='#456076';light='#b9d0de';orange='#ff8850';red='#b64312';rule='#bfd0d6';white='#ffffff'
def box(x,y,w,h,k):
 C.setFillColor(hx(k));C.rect(x,H-y-h,w,h,stroke=0,fill=1)
def line(x,y,u,v,k=rule,z=1):
 C.setStrokeColor(hx(k));C.setLineWidth(z);C.line(x,H-y,u,H-v)
def t(x,y,s,z=16,k=ink,f='c',align='l',limit=None):
 s=str(s)
 if limit:z=min(z,z*limit/max(fm.stringWidth(s,f,z),1))
 C.setFillColor(hx(k));C.setFont(f,z)
 {'l':C.drawString,'r':C.drawRightString,'m':C.drawCentredString}[align](x,H-y,s)
def para(x,y,s,w,z=17,k=ink,dy=24):
 buf=''
 for a in s:
  if fm.stringWidth(buf+a,'c',z)>w and a not in '。？、，':t(x,y,buf,z,k);buf='';y+=dy
  buf+=a
 t(x,y,buf,z,k)
def time(q):return '%02d:%02d'%divmod(q,60)
def interval(i):return time(shots[i-2][0] if i>1 else 0)+' - '+time(shots[i-1][0])
@lru_cache(None)
def get(i,n):
 a=inv['plates'][str(i)+'/'+n];p=S/a['path'];assert digest(p)==a['sha256']
 im=Image.open(p);return ImageReader(BytesIO(p.read_bytes()) if a['format']=='PNG' else im.copy()),im.size,im.getbbox()
def pic(i,x,y,w,h,n='preview',scale=None):
 im,(iw,ih),(l,top,r,bot)=get(i,n);s=scale or min(w/(r-l),h/(bot-top))
 C.drawImage(im,x+w/2-(r+l)/2*s,H-y-h/2-(ih-(top+bot)/2)*s,iw*s,ih*s,mask='auto')
def go(x,y,w,h,i):
 C.linkURL('https://3d-studio-hazel.vercel.app/#models/'+shots[i-1][1],(x,H-y-h,x+w,H-y),relative=0,thickness=0)
def page(no,title,side,black=False):
 bg,fg,sub,accent,edge=(ink,white,light,orange,blue) if black else (paper,ink,blue,red,rule)
 box(0,0,W,H,bg);box(42,27,27,6,accent);t(81,36,'AIRCRAFT ATLAS     /     01',14,fg,'b')
 t(1236,36,side,16,sub,'h','r');line(42,53,1238,53,edge)
 t(42,101,title,35,fg,'h');line(42,665,1238,665,edge)
 t(42,695,'世界飞机图鉴     /     分镜提案     +     v001',14,sub,'h');t(1238,695,'%02d    /    11'%no,15,fg,'b','r')
 C.bookmarkPage('p'+str(no));C.addOutlineEntry(title,'p'+str(no))
end=C.showPage
page(1,'世界飞机图鉴','导演分镜册     /     横屏 16:9     /     02:00',True)
t(42,208,'只看一个细节，',52,white,'h');t(42,276,'能认出哪架飞机？',52,white,'h')
t(45,369,'从野马的螺旋桨开始，',23,light);t(45,405,'在一整片黑色飞翼前停下。',23,light)
t(45,532,'20',67,orange,'b');t(128,530,'架飞机',21,white,'h');t(250,532,'05',67,orange,'b');t(335,530,'章',21,white,'h')
t(45,611,'开场留一道题，最后八秒揭晓。',20,white)
pic(1,508,130,723,433);go(508,130,723,433,1)
line(550,590,1238,590,blue);t(550,619,'01     /     P-51D   MUSTANG',17,orange,'b');t(1238,619,'安-225 的翼展是它的几倍？',19,white,'h','r');end()
page(2,'放映顺序  /  20 架飞机','每行从左向右阅读   ·   点击飞机可打开 3D 模型')
for j,cap in enumerate(['桨叶与风扇','两层机身','舱门与旋翼','辨认细节','俯视轮廓']):
 y=121+105*j;line(42,y,1238,y)
 t(43,y+33,'0'+str(j+1),22,red,'b');t(43,y+60,cap,19,ink,'h');t(43,y+85,time(shots[j*4-1][0] if j else 0)+' - '+time(shots[j*4+3][0]),15,blue,'b')
 for a in range(4):
  i=j*4+a+1;x=202+259*a
  pic(i,x+15,y+6,215,69);t(x+122,y+95,'%02d   '%i+shots[i-1][2],16,ink,'h','m')
  go(x,y,247,104,i)
end()
for j,(title,lead,sound) in enumerate(data['chapters']):
 a=j*4+1;b=a+3
 page(3+j,'0%d   /   '%(j+1)+title,interval(a)[:5]+' - '+interval(b)[-5:]+'     /     镜头 %02d 至 %02d'%(a,b))
 t(43,135,lead,18,blue)
 for idx in range(4):
  i=a+idx;stop,key,label,cue,cam,cut,detail=shots[i-1];x=42+611*(idx%2);y=156+235*(idx//2)
  line(x,y,x+585,y);t(x,y+28,'%02d'%i,18,red,'b');t(x+36,y+29,label,21,ink,'h')
  t(x+585,y+27,interval(i),16,blue,'b','r')
  box(x,y+43,273,120,soft);pic(i,x+5,y+48,260,109);go(x,y+43,273,120,i)
  box(x+277,y+43,308,120,'#cad9e2');pic(i,x+281,y+47,300,112,detail)
  t(x,y+187,cue,17,ink,'h');t(x+585,y+187,cut,15,red,'c','r',342)
  para(x,y+212,cam,582,15.5,ink,18)
 t(42,649,'声音',17,red,'h');t(105,649,sound,17,blue);end()
page(8,'三个动作，哪些瞬间要留给观众？','动作参考     /     从左到右为起点、过程与终点')
for j,(i,stem,mid,words) in enumerate([(11,'side','66',['旋翼向上','短舱前转','转到前方']),(17,'planDatum','50',['主翼展开','两翼同步后掠','停放位置']),(18,'droop','55',['机鼻抬平','遮风罩滑入','机鼻低下'])]):
 y=129+j*171;line(42,y,1238,y);t(42,y+44,shots[i-1][2],20,ink,'h');t(42,y+75,interval(i),16,red,'b')
 for a,suffix in enumerate(['0',mid,'100']):
  x=250+a*332;pic(i,x,y+9,316,117,'action-'+stem+'-p'+suffix);t(x+158,y+151,words[a],17,blue,'h','m')
t(42,650,'动作图来自模型检查机位，各格单独取景。动作行程用于讲清外形变化，节奏按镜头设计。',15,blue);end()
page(9,'片尾  /  两架飞机共用一把尺','01:52 - 02:00     /     模型初始姿态 · 正俯视',True)
for q in range(0,91,10):
 x=690+5.45*q;line(x,142,x,636,blue,.55);t(x,133,str(q),13,light,'r','m')
for y in range(145,640,55):line(690,y,1180,y,blue,.45)
t(42,175,'安-225 的翼展约为野马的',25,white,'h');t(38,280,'7.84',100,orange,'b');t(262,279,'倍',31,white,'h')
for i,x,y in [(1,158,445),(8,931,392)]:
 span=inv['aircraft'][i-1]['xyz_m'][0];w=5.45*span
 pic(i,x-w/2,y-245,w,490,'ortho-plan')
 l=x-w/2;r=x+w/2;u=(503 if i==1 else 627)
 line(l,u,r,u,orange,2)
 for xx in (l,r):line(xx,u-6,xx,u+6,orange,2)
 t(x,u+25,shots[i-1][2]+'    %.2f m'%span,17,white,'h','m')
t(42,596,'01:52    先看野马，镜头沿标尺后退。',17,light)
t(42,628,'01:55    安-225 入画，最后两秒保留答案。',17,light)
t(651,133,'m',14,orange,'b')
end()
page(10,'画面排版  /  先看轮廓，再报机名','示意帧     /     01:25     /     主体与文字位置')
box(42,130,896,504,ink);pic(16,102,185,765,318)
t(70,168,'04   /   辨认细节',17,white,'h');t(907,168,'16    /    20',17,orange,'b','r')
t(70,555,'歼-20',36,white,'h');t(70,591,'主翼前的一对鸭翼',19,light,'c')
for i in range(20):box(71+42*i,610,38,4,orange if i<16 else blue)
for j,(title,s) in enumerate([('机名晚半拍','特征先出现，机名再进入。片内只留一个识别点。'),('固定两个角','章节在左上，序号在右上。左下给机名，遇到主体遮挡就换到右下。'),('一镜只比一件事','比较轮廓时对齐机鼻，比较尺寸时统一米尺。两者分开拍。'),('先让声音带路','建议首版无旁白。每章选一种声音做转场，曲目待定。')]):
 y=160+j*123;t(966,y,'0%d'%(j+1),16,red,'b');t(1000,y,title,19,ink,'h');para(966,y+32,s,265,17,blue,24)
end()
page(11,'还缺哪些飞机？','候选清单     /     未计入本片 120 秒')
t(42,139,'现有 20 架已能独立成片。若只补两架，我会先选 A320neo 和 737-800，让 C919 有两位同场对手。',19,ink,'h')
for x,txt in zip([42,135,362,790],['顺序','机型','新增看点','剪辑建议']):t(x,184,txt,16,blue,'h')
for j,(tier,name,idea,use) in enumerate(data['wishlist']):
 y=199+j*35;line(42,y,1237,y,blue if j in (0,3,8) else rule)
 t(42,y+24,tier,16,red if j<3 else blue,'h');t(135,y+24,name,17,ink,'h');t(362,y+24,idea,16,ink,'c','l',413);t(790,y+24,use,16,blue,'c','l',444)
t(42,647,'图源   /   3D Studio · 航空模型库与本地检查图。尺寸按模型外廓取值，新增机型为选题建议，具体构型待核。',15,blue);end()
C.save()
