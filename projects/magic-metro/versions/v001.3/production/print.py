"""Original, nongeographic printed prop artwork and subtitle plates."""
from PIL import Image,ImageDraw,ImageFont
import numpy as np,math,os,random
from pathlib import Path
root=Path(__file__).resolve().parents[1];out=root/'assets'
random.seed(223);r=random.uniform;pick=random.choice
family=os.getenv('METRO_FONT','/System/Library/Fonts/STHeiti Medium.ttc')
def font(n):return ImageFont.truetype(family,n,index=1)
def sheet():
    im=Image.new('RGB',(4000,2300),'#fff5d8');d=ImageDraw.Draw(im)
    for x in range(-40,4100,152):
        for y in range(-30,2350,106):
            d.rounded_rectangle((x,y,x+140,y+93),9,pick(['#f7e9cd','#faedcf','#e6e8ce','#f1dfbf','#e0e8da','#e8ead6','#f6dfc2']))
            if r(0,1)<.22:d.rounded_rectangle((x+5,y+3,x+132,y+89),12,pick(['#b1d788','#c9e199','#c6dfa4']))
            else:
                for i in range(7):
                    a=x+r(7,115);b=y+r(8,70);d.rectangle((a,b,a+r(10,21),b+12),'#e6d6b8')
    for n in range(51):
        x=r(-200,4100);y=r(-600,1800);dx=r(-1450,1300)
        d.line((x,y,x+dx,y+1400),'#fff9e9',int(r(7,23)))
    for i in range(4):
        pts=[(x,round(760+340*math.sin(x/650+.9)+165*math.sin(x/265+1.55))) for x in range(-100,4200,5)]
        d.line(pts,['#ffffec','#8fcbbf','#5fcad5','#7fddde'][i],[200,166,154,120][i])
    d.ellipse((2650,428,3740,1518),'#c8dd91')
    d.ellipse((2730,508,3660,1438),'#f8f5dc')
    d.ellipse((2757,535,3633,1411),'#71cdd4')
    for i in range(35):
        t=r(0,6.28);x=3195+math.cos(t)*r(0,373);y=973+math.sin(t)*r(0,360)
        d.line((x,y,x+35,y),'#b6ece3',3)
    for path,c in [([(0,270),(980,270),(2100,1390),(2360,1390),(3160,2190)],'#f3a345'),([(1450,0),(1450,1160),(1000,1610),(1000,2300)],'#ad99cf'),([(0,1780),(640,1780),(1140,1280),(1470,1280),(1780,1590),(3080,1590),(3970,700)],'#00a084')]:
        d.line(path,'#fffdf0',51,joint='curve');d.line(path,c,30,joint='curve')
        for (x,y),(a,b) in zip(path,path[1:]):
            n=max(1,round(math.hypot(a-x,b-y)/320))
            for k in range(n):
                i=x+(a-x)*k/n;j=y+(b-y)*k/n
                d.ellipse((i-22,j-22,i+22,j+22),'#fff9ec',c,9)
    d.rounded_rectangle((76,66,807,353),24,'#fffdf1')
    d.text((130,96),'上海漫游',font=font(124),fill='#103f57')
    d.text((140,247),'SHANGHAI    /    16',font=font(57),fill='#027e75')
    d.ellipse((420,1654,672,1906),'#fffcf4','#ef5516',21)
    d.ellipse((485,1719,607,1841),'#f55715')
    d.rounded_rectangle((354,1921,740,2058),42,'#103954')
    d.text((548,1988),'龙阳路',font=font(87),fill='white',anchor='mm')
    d.text((3777,2106),'示意图',font=font(53),fill='#4e6351',anchor='rm')
    for x in range(500,4000,500):d.line((x,0,x,2300),'#fffbed',4)
    im.save(out/'summer-map.png')
def subs():
    for i,line in enumerate(['在上海，花390块钱坐地铁','能坐多远？','我拿地图算了一下','差不多一万六千公里','但你得先克服一个困难','你不能有想去的地方']):
        im=Image.new('RGBA',(3840,2160));d=ImageDraw.Draw(im)
        for x,y,c,w in [(5,12,'#123040a0',12),(0,0,'#122d41',8)]:
            d.text((1920+x,1940+y),line,font=font(111),fill='white',anchor='mm',stroke_width=w,stroke_fill=c)
        im.resize((1920,1080),Image.Resampling.LANCZOS).save(out/f'caption-{i}.png')
    im=Image.new('RGBA',(3840,2160));d=ImageDraw.Draw(im)
    d.rounded_rectangle((145,105,467,196),46,fill='#06354c9c')
    d.ellipse((178,140,199,161),'#ffe33d')
    d.text((323,149),'纸上推演',font=font(52),fill='white',anchor='mm')
    im.resize((1920,1080),Image.Resampling.LANCZOS).save(out/'note.png')
sheet();subs()
