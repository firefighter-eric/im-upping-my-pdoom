from PIL import Image,ImageFont,ImageDraw
from glob import glob
from pathlib import Path
font=glob('/System/Library/AssetsV2/*Font*/*/AssetData/PingFang.ttc')[0]
ink='#17151D'
yellow='#FFDF20'
def line(im,y,text,size,bg,fg):
    f=ImageFont.truetype(font,size,index=11)
    d=ImageDraw.Draw(im)
    l,t,r,b=d.textbbox((0,0),text,font=f)
    x=im.width//2
    w=(r-l)//2+48
    h=size//2+23
    d.rounded_rectangle((x-w,y-h+8,x+w,y+h+8),30,fill=ink)
    d.rounded_rectangle((x-w,y-h,x+w,y+h),30,fill=bg,outline=ink,width=6)
    d.text((x-(r+l)//2,y-(b+t)//2),text,font=f,fill=fg,stroke_width=2,stroke_fill=fg)
for i,caption in enumerate(['疯狂点击 Nano Banana','再点一下。','最后一下。','问问 Gemini，香蕉怎么关？']):
    im=Image.new('RGBA',(1800,360))
    if i==0: line(im,83,'当我用 Skydive',76,ink,'white')
    line(im,227,caption,110 if i==0 else 82,yellow,ink)
    im.save(Path('production')/f'card{i}.png')
