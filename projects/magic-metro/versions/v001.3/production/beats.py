"""Hold back the answer until its spoken beat, keeping the first glyphs fixed."""
from PIL import Image,ImageDraw,ImageFont
from pathlib import Path
import os
font=ImageFont.truetype(os.getenv('METRO_FONT','/System/Library/Fonts/STHeiti Medium.ttc'),111,index=1)
for i,full in [(3,'差不多一万六千公里'),(5,'你不能有想去的地方')]:
    head=full[:3 if i==3 else 4]
    plate=Image.new('RGBA',(3840,2160))
    d=ImageDraw.Draw(plate)
    start=1920-round(font.getlength(full)/2)
    for x,y,c,w in [(5,12,'#123040a0',12),(0,0,'#122d41',8)]:
        d.text((start+x,1940+y),head,font=font,fill='white',anchor='lm',stroke_width=w,stroke_fill=c)
    plate.resize((1920,1080),Image.Resampling.LANCZOS).save(Path(__file__).resolve().parents[1]/'assets'/f'beat-{i}.png')
