from pathlib import Path
exec(compile((Path(__file__).with_name("summer.py")).read_text(),'summer.py','exec'))
name=args.scene
unit,scene=name.split('_')
def part(path,a,b):
    text=(base/'production'/path).read_text()
    return text[text.index(a):text.index(b)]
exec(part('map.py','def tree','def model'))
def label(t,x,y,z,h,m=ink,p=None,font='Arial Unicode.ttf',th=.004):
    return title(t,(x,y,z),h,m,p,font,th)
def front(t,x,y,z,h,m,p=None):
    a=label(t,x,y,z,h,m,p);a.rotation_euler.x=pi/2;return a
def motion(o,keys):
    for k in keys:key(o,*k)
    return o
def pop(o,t,dt=13,sz=1):
    for f,k in [(0,.0002),(.55,1.085),(.8,.978),(1,1)]:key(o,t+dt*f,scale=(sz*k,)*3)
    return o
def camkeys(poses,l=45,stop=5):
    c=camera(*poses[0][1:],l,stop)
    for f,x,y in poses:aim(c,x,y,f)
    return c
def clear(o):
    o.animation_data_clear();return o
def shade():
    bg.inputs[1].default_value=.67;s.view_settings.exposure=.04
    light('SUN',(4,1,6),(0,0,0),6.2,'ffe8b9',.069)
    light('AREA',(-3,-4,5),(0,0,.7),195,'fff2e2',5)
def dots(g,h=.4,mat1=ink):
    for x in [-.26,.26]:oval((x,-.02,.18),(.064,.046,.125),mat1,g)
    curve([(-.43,-.05,-.13),(0,-.06,-.35),(.43,-.05,-.13)],.049,mat1,g)
exec(compile((base/'production'/(unit+'.py')).read_text(),unit+'.py','exec'))
s.render.image_settings.file_format='JPEG';s.render.image_settings.quality=99
s.render.motion_blur_shutter=.68
n=int(args.frames.split(':')[0])
indices=range(n) if ':' not in args.frames else [int(x) for x in args.frames.split(':')[1].split(',')]
for j in indices:
    ft=j*100/(n-1)
    out=dst/f'{j:04d}.jpg'
    if out.exists():raise FileExistsError(out)
    t=time.monotonic();s.frame_set(int(ft),subframe=ft-int(ft));s.render.filepath=str(out)
    bpy.ops.render.render(write_still=True)
    print('FRAME',j,round(time.monotonic()-t,3),flush=True)
