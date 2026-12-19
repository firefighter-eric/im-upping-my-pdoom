"""Composite the photographed exposures, position supers and time the punchlines."""
from pathlib import Path
import sys,os,math,json,functools,random,re
from PIL import Image,ImageFont,ImageDraw
from math import sin,cos,pi
v=Path(__file__).resolve().parents[1]
seq=Path(sys.argv[1]);opening=Path(sys.argv[2]);mode=sys.argv[3]
board=json.loads((v/'data/storyboard.json').read_text())['shots']
chapters=[(1,'一个简单的问题'),(6,'寻找极致的性价比'),(19,'时间就是金钱'),(25,'一份稳定的工作'),(31,'遥遥领先'),(40,'一个被忽略的数学问题'),(55,'伟大的旅程')]
# Long takes bridge multiple dialogue cues. The departure and arrival use the same negative.
takes='''original original original original original
paper_pass paper_price paper_compare face_idea paper_track city_launch city_ride shoes paper_reverse paper_switch paper_trips paper_measure paper_price
desk_limit desk_margin desk_coins face_time face_before face_after
desk_work desk_timetable shift desk_rest desk_pay face_office
city_fly desk_stacks city_vista desk_loop desk_cost city_teal city_red city_road city_road
face_home desk_phone face_hello face_yes face_come face_gone face_where face_egg desk_nine desk_math paper_odd paper_even desk_beds face_stay desk_hotel
city_harbour paper_last city_festival city_ledger city_ledger city_ledger city_ledger paper_rings paper_zero patch reprise city_harbour arrival arrival black'''.split()
assert len(takes)==len(board)==69
W,H=1920,1080
note=Image.open(v/'assets/note.png').convert('RGBA');note_pos=note.getbbox()[:2];note=note.crop(note.getbbox())
basefont=os.getenv('METRO_FONT','/System/Library/Fonts/STHeiti Medium.ttc')
numfont=os.getenv('METRO_NUM','/System/Library/Fonts/Supplemental/Arial Black.ttf')
cache=functools.lru_cache
@cache(None)
def font(n,num=False):
    return ImageFont.truetype(numfont if num else basefont,n,index=0 if num else 1)
white='#fffef3';ink='#112e44';teal='#006c65';orange='#ff7428';lemon='#ffdb4a'
@cache(350)
def letters(t,h,fg=white,edge=ink,sw=4,num=False):
    ft=font(h*2,num);w=math.ceil(ft.getlength(t)/2)+sw*4+18
    a=Image.new('RGBA',(w*2,(h+sw*3+28)*2))
    pen=ImageDraw.Draw(a)
    for x,y,c,r in [(4,10,'#08263980',sw+2),(0,0,fg,sw)]:
        pen.text((a.width//2+x,a.height//2+y),t,font=ft,fill=c,stroke_width=2*r,stroke_fill=edge if not x else '#0c233977',anchor='mm')
    return a.resize((w,a.height//2),Image.Resampling.LANCZOS)
def stamp(im,a,x,y,zoom=1):
    if zoom<=.03:return
    if zoom!=1:a=a.resize((max(1,round(a.width*zoom)),max(1,round(a.height*zoom))),Image.Resampling.BICUBIC)
    im.paste(a,(round(x-a.width/2),round(y-a.height/2)),a)
def ease(u):
    u=min(1,max(0,u));return u*u*(3-2*u)
def spring(u):
    if u<=0:return 0
    if u>1:return 1
    return 1-(1-u)**3*cos(u*6.6)
@cache(80)
def strip(txt,c=ink,h=38):
    f=font(h);w=round(f.getlength(txt))+72
    a=Image.new('RGBA',(w,h+42))
    d=ImageDraw.Draw(a);d.rounded_rectangle((0,0,w-1,h+37),radius=14,fill=c)
    d.rectangle((0,12,8,h+26),fill=lemon)
    d.text((w//2+4,h//2+16),txt,font=f,fill=white,anchor='mm',stroke_width=1)
    return a
def crop(im,u,x,y):
    a=W/u;b=H/u
    l=min(W-a,max(0,x-a/2));top=min(H-b,max(0,y-b/2))
    return im.resize((W,H),Image.Resampling.BICUBIC,box=(l,top,l+a,top+b))
def subtitle(c):
    t=c['text'].strip('。，！　—')
    return t.replace('15919.74','15,919.74')
splits={47:('本次列车开往|滴水湖',.595),1:('在上海，花390块钱坐地铁|能坐多远？',.72),3:('差不多|一万六千公里',.276),5:('你不能有|想去的地方',.398),6:('上海地铁有一张90次的计次票|售价390元',.62),10:('既然刷一次都是这个价|那我每多坐一站|是不是就相当于多赚一站？',.347,.582),12:('我家住龙阳路，出门坐到滴水湖|单程将近59公里',.565),14:('假设我能在闸内换个方向|坐回龙阳路',.624),16:('这一进一出，卡上扣了一次|我坐了三趟',.628),21:('那么，连等车的时间都算进去|我每分钟的成本只有1.88分钱',.441),22:('这时候，我发现自己对时间的态度|发生了根本性的变化',.556),25:('接下来，就是如何在30天之内|用完这90次',.658),31:('那么，经过一个月的辛勤劳动|我究竟能坐多远呢？',.604),34:('如果把这些路程首尾相连|足够绕着上海地铁4号线|跑上474圈',.321,.68),38:('当然，开它们的人|也有一个我无法比拟的优势',.376),50:('我从龙阳路出发，一天坐九趟|晚上就得留在滴水湖',.552),51:('第二天从滴水湖出发，再坐九趟|才能回家吃上晚饭',.612),52:('我妈看完我的排班表|问了我一个非常专业的问题',.453),61:('累计行驶里程|15,919.74公里',.28)}
def lines():
    for sh in board:
        i=sh['shot']
        for j,c in enumerate(sh['cues']):
            start=c['start'];end=min(sh['end_frame'],c['end']+min(3,c['after']))
            spec=splits.get(i) if j==0 else None
            if spec:
                cuts=[start]+[start+round((end-start)*a) for a in spec[1:]]+[end]
                for k,t in enumerate(spec[0].split('|')):yield i,cuts[k],cuts[k+1],t
            else:yield i,start,end,subtitle(c)
cues=list(lines())
def smpte(n):
    t=round(n*1000/30);return f'{t//3600000:02d}:{t//60000%60:02d}:{t//1000%60:02d},{t%1000:03d}'
if mode=='subs':
    meta=[';FFMETADATA1']
    for i,(n,t) in enumerate(chapters):
        a=board[n-1]['start_frame']
        b=board[chapters[i+1][0]-1]['start_frame'] if i+1<len(chapters) else board[-1]['end_frame']
        meta+=['[CHAPTER]','TIMEBASE=1/30',f'START={a}',f'END={b}',f'title={t}']
    (v/'data/chapters.ffmeta').write_text('\n'.join(meta)+'\n')
    (v/'data/film.srt').write_text(''.join(f'{j+1}\n{smpte(a)} --> {smpte(b)}\n{t}\n\n' for j,(i,a,b,t) in enumerate(cues)))
    (v/'data/cuts.json').write_text(json.dumps([dict(shot=i+1,set=n,start=board[i]['start_frame'],end=board[i]['end_frame']) for i,n in enumerate(takes)],indent=2)+'\n')
    sys.exit(0)
@cache(6)
def read(path):
    with Image.open(path) as im:
        assert im.size==(W,H)
        return im.convert('RGB')
@cache(90)
def exposures(take):
    fs=sorted((seq/take).glob('*.jpg'));assert fs,take
    return fs
def source(i,f,u):
    take=takes[i-1]
    def orig(n):return read(opening/f'{round(n):04d}.png').copy()
    if take=='original':return orig(1+int(f*1.5))
    if take=='black':return Image.new('RGB',(W,H))
    if take=='reprise':return orig(1+round(119*u))
    if take=='shoes':return crop(orig(76+33*u),2.43+.31*u,1031,876)
    if take=='shift':
        half=board[26]['cues'][1]['start']
        t=(f-half)/30 if f>=half else u*2
        im=crop(orig(14+int(41*t)),1.044,993,549)
        if f>=half:im=im.point([min(255,round(a*k+b)) for k,b in [(.61,4),(.76,5),(.91,22)] for a in range(256)])
        return im
    if take=='patch':return crop(orig(71+37*u),2.68-.95*ease(u),1065,478)
    if take=='arrival':
        q=(f-board[66]['start_frame'])/(board[67]['end_frame']-board[66]['start_frame']-1)
        # The identical platform is the punchline. The train tail clears the pillar at the last station name.
        return orig(19+100*q)
    if i in (38,39):u=(f-board[37]['start_frame'])/(board[38]['end_frame']-board[37]['start_frame']-1)
    if 58<=i<=61:u=(f-board[57]['start_frame'])/(board[60]['end_frame']-board[57]['start_frame']-1)
    if i==18:u=.35+.62*u
    if i==47 and u<.284:take='city_ride';u=.56+.35*u
    elif i==47:u=(u-.284)/.716
    if i==51 and u>.7:take='face_dinner';u=(u-.7)/.3
    elif i==51:u=u/.7
    if i==66:u=.58+u*.42
    if i==40 and u<.27:take='city_fly';u=.69+u
    elif i==40:u=(u-.27)/.73
    fs=exposures(take);a=read(fs[round(max(0,min(1,u))*(len(fs)-1))])
    if i==57:
        im=crop(a,1.465-.283*ease(u),968,564)
        if u<.32:
            # Punch through the last ticket hole to reveal the night skyline.
            r=round(12+1248*ease(u/.32));cx,cy=944,712
            mask=Image.new('L',(W,H))
            ImageDraw.Draw(mask).ellipse((cx-r,cy-r,cx+r,cy+r),fill=255)
            im=Image.composite(im,Image.new('RGB',(W,H),'#ff7329'),mask)
        return im
    if i==18:return crop(a,1.18,951,544)
    if i in (7,9,15,17,19,21,22,25,28,29,33,35,37,41,44,46,48,49,52,54,63):
        return crop(a,1+.084*ease(u),1120 if i==21 else 960,533)
    return a.copy()


rng=random.Random(291)
streamers=[(rng.choice([-1,1]),rng.uniform(290,1570),rng.uniform(0,.27),rng.uniform(6,15),rng.uniform(1.5,4.4),rng.choice([white,'#fc4f32','#24dabb','#ffd539','#f89133','#a775ff'])) for _ in range(148)]
def confetti(im,t):
    pen=ImageDraw.Draw(im)
    for k,v,delay,r,w,c in streamers:
        q=t-delay
        if q<0:continue
        x=W*.5+k*(1040-v*q)+48*sin(w*4+q*7)
        y=891-(1256+w*410)*q+1676*q*q
        a=q*12+w;dx=r*sin(a);dy=r*cos(a);b=.44*cos(7*q+w)
        pen.polygon([(x+dx*i+dy*j*b,y+dy*i-dx*j*b) for i,j in [(-1,-1),(-1,1),(1,1),(1,-1)]],fill=c)
def overlay(im,i,f,u):
    if i==69:return
    im.paste(note,note_pos,note)
    sh=board[i-1];j=f-sh['start_frame'];d=sh['end_frame']-sh['start_frame']
    def tag(t,x=1547,y=157,k=0,c=ink,h=37):
        stamp(im,strip(t,c,h),x,y,1 if k<0 else spring((j-k)/11))
    if i in [11,12,14,15,16,17,34,50] or i==51 and u<.7:
        t='线路示意' if i in [11,12] else '假设闸内换向 · 未逐班验证' if i in (14,15,16,17) else '里程换算' if i==34 else '行程推演'
        a=strip(t,'#12354ad9',29);stamp(im,a,1847-a.width/2,91)
    if i==12:
        tag('龙阳路   →   滴水湖',423,205,0,teal,48)
        if u>.509:tag('单程约 59 公里',412,313,.509*d,ink,47)
    if i==13:tag('终点下车',423,287,0,teal,51)
    if i==18:tag('只扣 1 次',1507,824,0,teal,43)
    if i in [23,24]:
        tag('以 前' if i==23 else '现 在',289,249,0,teal if i==23 else '#c04e14',58)
    if i==27:
        half=board[26]['cues'][1]['start']
        tag('08:00    上 班' if f<half else '20:00    下 班',1483,197,0 if f<half else half-sh['start_frame'],ink,62)
        pos=(f-half+4)/8
        if 0<=pos<=1:
            x=int(2300*pos-325);pen=ImageDraw.Draw(im);pen.rectangle((x,0,x+290,H),fill='#8acbc0');pen.rectangle((x+271,0,x+301,H),fill='#609e98')
    if i==30 and u>.54:tag('办公地点   /   地铁站',447,755,d*.54,teal,44)
    if i==33:
        a=f-sh['cues'][1]['start']
        if a>=0:
            k=spring((a+1)/14)
            stamp(im,letters('15,919.74',155,lemon,ink,9,True),960,315,k)
            stamp(im,strip('公 里    /    30 天推算',ink,40),960,479,k)
    if i in (36,37):tag('小米 SU7' if i==36 else '特斯拉',378,218,0,ink,50)
    if i==40:tag('第 1 天    /    第 8 趟',420,224,0,teal,44)
    if i==47 and u<.284:tag('第 9 趟',965,763,1,ink,45)
    if i==55:tag('第 30 天    /    夜',424,214,0,ink,51)
    if i==56:tag('最后一次',1544,170,0,teal,43)
    if i==57:stamp(im,letters('本 月 乘 车 报 告',106,white,ink,8),960,393,spring((j-10)/16))
    if 58<=i<=61:
        labels=['累计乘坐','闸内预算','累计票款','累计里程']
        numbers=['270','345','390','15,919.74']
        unit=['趟','小时','元','公里']
        k=i-58
        # Keep completed values small, make the spoken one the focal point.
        for a in range(k):
            stamp(im,strip(labels[a]+'   '+numbers[a]+' '+unit[a],'#112c45df',37),361,240+100*a)
        stamp(im,strip(labels[k],teal,54),1164,210,spring((j+1)/10))
        reveal=sh['cues'][0]['start']+round([.45,.33,.36,.249][k]*d)
        stamp(im,letters(numbers[k],180 if k<3 else 132,lemon,ink,8,True),1172,417,spring((f-reveal+3)/12))
        stamp(im,letters(unit[k],65,white,ink,5),1172,579,spring((f-reveal+1)/12))
    if i==64:confetti(im,u*.86)
    if i==68 and u>.22:
        # A pair of hand-drawn laurels unfurls around the arrival stamp.
        pen=ImageDraw.Draw(im)
        for k in [-1,1]:
            last=(1517,557)
            for h in range(15):
                a=1.89*h/14
                bx=1517+262*k*sin(a);by=332+225*cos(a)
                if h/26>u-.22:break
                pen.line([last,(bx,by)],fill='#ec9525',width=7)
                pen.line([last,(bx,by-2)],fill='#fff293',width=3)
                last=bx,by
                if h%2:
                    for sign in [-1,1]:
                        th=a+sign*.78
                        tx,ty=cos(th)*k,-sin(th)
                        pen.polygon([(bx,by),(bx+tx*23-ty*11,by+ty*23+tx*11),(bx+tx*55,by+ty*55),(bx+tx*31+ty*11,by+ty*31-tx*11)],fill='#ffd447',outline='#9c651d',width=2)
                        pen.line([(bx,by),(bx+tx*42,by+ty*42)],fill='#fff0ad',width=3)

    if i==65:tag('出 发',1468,218,1,teal,55)
    if i==66:tag('第 30 天',336,215,0,teal,45)
    if i==68:
        confetti(im,u*1.17)
        tag('成 功 抵 达',1517,247,3,teal,62)
        if u>.24:stamp(im,letters('龙阳路',104,lemon,ink,7),1517,397,spring((j-12)/11))
    for n,a,b,t in cues:
        if n!=i or not (a<=f<b):continue
        col=lemon if i in (42,44,46,53) else white
        if len(t)>19:h=51
        else:h=56
        if t in ['怎么还要三分钟啊？','怎么才三分钟啊？']:
            col=lemon;h=63
        if i in (3,5) and f>=next(x[2] for x in cues if x[0]==i):
            t=subtitle(sh['cues'][0])
        stamp(im,letters(t,h,col,ink,4),960,975+round(10*(1-ease((f-a)/4))))
def frame(i,f):
    a=board[i-1];u=(f-a['start_frame'])/max(1,a['end_frame']-a['start_frame']-1)
    im=source(i,f,u);overlay(im,i,f,u);return im
if mode=='review':
    out=Path(sys.argv[4]);out.mkdir(exist_ok=True,parents=True)
    for item in sys.argv[5:]:
        i,b=item.split(':');i=int(i);a=board[i-1]
        f=a['start_frame']+int(float(b)*(a['end_frame']-a['start_frame']-1))
        frame(i,f).resize((768,432),Image.Resampling.LANCZOS).save(out/f'{i:02d}-{b}.jpg',quality=96)
if mode=='stream':
    for shot in board:
        for f in range(shot['start_frame'],shot['end_frame']):
            sys.stdout.buffer.write(frame(shot['shot'],f).tobytes())
        print('EXPOSED',shot['shot'],shot['end_frame'],file=sys.stderr,flush=True)

if mode=='preflight':
    assert len(cues)==109 and all(a<b for _,a,b,_ in cues)
    assert all(cues[i][2]<=cues[i+1][1] for i in range(len(cues)-1))
    assert (v/'data/chapters.ffmeta').read_text().count('[CHAPTER]')==7
    for row in board:
        for n in (row['start_frame'],row['end_frame']-1):
            assert frame(row['shot'],n).size==(1920,1080)
    print('Checked every cut and both ends of all 69 beats.')
if mode in ('export','codec-test'):
    import subprocess,concurrent.futures
    m=json.loads((v/'manifest.json').read_text())
    settings=m['settings']
    audio=v.parents[1]/m['inputs']['audio']['path']
    vf='scale=out_color_matrix=bt709:out_range=tv,format=yuv444p,eq=contrast=1.052:brightness=0.008:saturation=1.125,vignette=angle=PI/10,format=yuv420p'
    cmd=['ffmpeg','-nostdin','-v','error','-n','-f','rawvideo','-pix_fmt','rgb24','-video_size','1920x1080','-framerate','30','-i','pipe:0','-i',str(audio),'-map','0:v:0','-map','1:a:0','-vf',vf,'-c:v','libx264','-crf',str(settings['crf']),'-preset',settings['preset'],'-pix_fmt','yuv420p','-colorspace','bt709','-color_trc','bt709','-color_primaries','bt709','-c:a','copy','-movflags','+faststart','-metadata','title=上海地铁，390 元能坐多远？',sys.argv[4]]
    if mode=='export':
        idx=cmd.index('-map')
        cmd[idx:idx]=['-f','ffmetadata','-i',str(v/'data/chapters.ffmeta'),'-map_chapters','2']
    if mode=='codec-test':
        cmd[cmd.index('-i',cmd.index('pipe:0')):cmd.index('-i',cmd.index('pipe:0'))]=['-t','1.6']
    def rgb(pair):return frame(*pair).tobytes()
    with subprocess.Popen(cmd,stdin=subprocess.PIPE) as enc,concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        plan=[(r['shot'],f) for r in board for f in range(r['start_frame'],r['end_frame'])]
        if mode=='codec-test':plan=[(8,421)]*12+[(23,1627)]*12+[(2,99)]*12+[(69,4740)]*12
        for offset in range(0,len(plan),12):
            for picture in pool.map(rgb,plan[offset:offset+12]):enc.stdin.write(picture)
            if offset%120==0:print('FRAME',offset,'/',len(plan),flush=True)
        enc.stdin.close()
        assert enc.wait()==0
