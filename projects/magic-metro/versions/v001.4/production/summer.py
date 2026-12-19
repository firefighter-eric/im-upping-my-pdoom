"""Magic Metro, summer prologue. Blender 5.2. Frame 1 = t=0."""
import bpy, os, math, random, sys, time, argparse
from mathutils import Vector
from math import sin,cos,pi,radians as rad
from pathlib import Path
p=argparse.ArgumentParser()
p.add_argument('scene',type=str)
p.add_argument('output')
p.add_argument('--width',type=int,default=1920)
p.add_argument('--samples',type=int,default=8)
p.add_argument('--frames',type=str)
args=p.parse_args(sys.argv[sys.argv.index('--')+1:])
base=Path(__file__).resolve().parents[1]
dst=Path(args.output).resolve()
dst.mkdir(parents=True,exist_ok=True)
ranges={'station':(1,120),'table':(121,180),'sweep':(181,255),'pin':(256,405)}
start,end=ranges.get(args.scene,(1,100))
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene; col=s.collection.objects
s.render.engine='CYCLES'
pref=bpy.context.preferences.addons['cycles'].preferences
pref.compute_device_type='METAL'
pref.refresh_devices()
for d in pref.devices:d.use=d.type=='METAL'
assert any(d.use for d in pref.devices)
s.cycles.device='GPU';s.cycles.samples=args.samples;s.cycles.use_adaptive_sampling=False
s.cycles.max_bounces=3;s.cycles.diffuse_bounces=2;s.cycles.glossy_bounces=2;s.cycles.sample_clamp_indirect=4.0
s.cycles.use_denoising=True;s.cycles.denoiser='OPENIMAGEDENOISE';s.cycles.denoising_use_gpu=True
s.render.use_persistent_data=True
s.render.resolution_x=args.width;s.render.resolution_y=args.width*9//16;s.render.resolution_percentage=100
s.render.fps=30;s.render.use_motion_blur=True;s.render.motion_blur_shutter=.52
s.render.image_settings.file_format='PNG';s.render.image_settings.color_mode='RGB';s.render.image_settings.compression=12
s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast'
s.world=bpy.data.worlds.new('Summer');s.world.use_nodes=True
bg=s.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.61,.77,1,1);bg.inputs[1].default_value=1.0
s.view_settings.exposure=.42
random.seed(518);R=random.uniform;pick=random.choice
def rgb(c):return tuple((int(c[i:i+2],16)/255)**2.2 for i in (0,2,4))+(1,)
mats={}
def mat(c,rough=.48,metal=0,tex=0,emit=0):
    key=(c,rough,metal,tex,emit)
    if key in mats:return mats[key]
    m=bpy.data.materials.new(c);m.use_nodes=True
    nt=m.node_tree;b=nt.nodes.get('Principled BSDF');ip=b.inputs
    ip['Base Color'].default_value=rgb(c);ip['Roughness'].default_value=rough;ip['Metallic'].default_value=metal
    if emit:ip['Emission Color'].default_value=rgb(c);ip['Emission Strength'].default_value=emit
    if tex:
        n=nt.nodes.new('ShaderNodeTexNoise');n.inputs['Scale'].default_value=tex;n.inputs['Detail'].default_value=2
        bump=nt.nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.23;bump.inputs['Distance'].default_value=.0012
        nt.links.new(n.outputs['Fac'],bump.inputs['Height']);nt.links.new(bump.outputs['Normal'],ip['Normal'])
        ip['Sheen Weight'].default_value=.075
    mats[key]=m;return m
def place(o,loc,par=None,m=None):
    if par:o.parent=par
    o.location=loc
    if m:o.data.materials.append(mat(m) if isinstance(m,str) else m)
    return o
def obj(name,data,loc,par=None,m=None):
    o=bpy.data.objects.new(name,data);col.link(o);return place(o,loc,par,m)
def group(loc=(0,0,0),par=None,name='rig'):return obj(name,None,loc,par)
def mesh(name,vs,fs,m,par=None,loc=(0,0,0),smooth=False):
    geo=bpy.data.meshes.new(name);geo.from_pydata(vs,[],fs);geo.update()
    if smooth:
        for f in geo.polygons:f.use_smooth=True
    return obj(name,geo,loc,par,m)
def box(loc,size,m,r=0,par=None):
    a,b,c=[x*.5 for x in size]
    o=mesh('block',[(x,y,z) for z in (-c,c) for y in (-b,b) for x in (-a,a)],[(0,2,3,1),(4,5,7,6),(0,1,5,4),(2,6,7,3),(0,4,6,2),(1,3,7,5)],m,par,loc)
    if r:
        q=o.modifiers.new('rounded','BEVEL');q.width=r;q.segments=4 if r<.025 else 8;q.harden_normals=True
    return o
def oval(loc,sz,m,par=None,seg=18):
    vs=[];fs=[]
    for j in range(seg//2+1):
        t=pi*j/(seg//2)
        for i in range(seg):
            a=2*pi*i/seg;vs.append((sz[0]*sin(t)*cos(a),sz[1]*sin(t)*sin(a),-sz[2]*cos(t)))
            if j:
                b=(j-1)*seg+i;d=(j-1)*seg+(i+1)%seg;fs.append((b,d,d+seg,b+seg))
    return mesh('form',vs,fs,m,par,loc,True)
def lathe(rows,m,par=None,loc=(0,0,0),k=24,soft=0,wrinkle=0):
    vs=[];fs=[]
    for j,row in enumerate(rows):
        z,x,y,w,h=row
        for i in range(k):
            a=i*2*pi/k;u=1+wrinkle*(sin(6*a+z*10)+.43*cos(10*a-z*17))
            vs.append((x+cos(a)*w*u,y+sin(a)*h*u,z))
            if j:
                b=(j-1)*k+i;d=(j-1)*k+(i+1)%k;fs.append((b,d,d+k,b+k))
    fs.extend([list(reversed(range(k))),list(range(len(vs)-k,len(vs)))])
    o=mesh('tailor',vs,fs,m,par,loc,True)
    if soft:
        q=o.modifiers.new('soft','SUBSURF');q.levels=q.render_levels=soft
    return o
def tube(a,b,r,m,par=None,r2=None,k=14):
    v=Vector(b)-Vector(a);o=lathe([(0,0,0,r,r),(v.length,0,0,r if r2 is None else r2,r if r2 is None else r2)],m,par,a,k)
    o.rotation_euler=v.to_track_quat('Z','Y').to_euler();return o
def curve(pts,r,m,par=None,rads=None):
    c=bpy.data.curves.new('piping','CURVE');c.dimensions='3D';c.bevel_depth=r;c.bevel_resolution=2;c.resolution_u=5;c.use_fill_caps=True
    sp=c.splines.new('BEZIER');sp.bezier_points.add(len(pts)-1)
    for i,(b,pt) in enumerate(zip(sp.bezier_points,pts)):
        b.co=pt;b.handle_left_type=b.handle_right_type='AUTO'
        if rads:b.radius=rads[i]
    return obj('seam',c,(0,0,0),par,m)
def key(o,f,loc=None,rot=None,scale=None):
    for name,val in [('location',loc),('rotation_euler',rot),('scale',scale)]:
        if val is not None:
            setattr(o,name,val);o.keyframe_insert(data_path=name,frame=f)
def light(kind,pt,target,energy,color='fff1cf',size=1):
    d=bpy.data.lights.new('daylight',kind);d.energy=energy;d.color=rgb(color)[:3]
    if kind=='SUN':d.angle=size
    else:d.shape='DISK';d.size=size
    o=obj(kind,d,pt);o.rotation_euler=(Vector(target)-Vector(pt)).to_track_quat('-Z','Y').to_euler()
    return o
def camera(pt,target,lens,stop=6):
    d=bpy.data.cameras.new('lens');d.lens=lens
    o=obj('camera',d,pt);s.camera=o;d.dof.use_dof=True;d.dof.aperture_fstop=stop;d.dof.aperture_blades=8
    aim(o,pt,target);return o
def aim(cam,pt,target,f=None):
    cam.location=pt;d=Vector(target)-Vector(pt);cam.rotation_euler=d.to_track_quat('-Z','Y').to_euler();cam.data.dof.focus_distance=d.length
    if f is not None:
        key(cam,f,pt,cam.rotation_euler);cam.data.dof.keyframe_insert(data_path='focus_distance',frame=f)
def pic(vs,filename,emit=0,par=None):
    m=bpy.data.materials.new(filename);m.use_nodes=True;nt=m.node_tree
    im=nt.nodes.new('ShaderNodeTexImage');im.image=bpy.data.images.load(str(base/'assets'/filename),check_existing=True)
    b=nt.nodes.get('Principled BSDF')
    if emit:
        e=nt.nodes.new('ShaderNodeEmission');e.inputs[1].default_value=emit;nt.links.new(im.outputs[0],e.inputs[0]);nt.links.new(e.outputs[0],nt.nodes.get('Material Output').inputs[0])
    else:nt.links.new(im.outputs[0],b.inputs[0])
    o=mesh('print',vs,[(0,1,2,3)],m,par)
    uv=o.data.uv_layers.new()
    for p,co in zip(uv.data,[(0,0),(1,0),(1,1),(0,1)]):p.uv=co
    if emit:o.visible_shadow=False;o.visible_diffuse=False
    return o
def title(text,pt,height,m,par=None,font='Arial Bold.ttf',depth=.003):
    c=bpy.data.curves.new('type','FONT');c.body=text;c.align_x='CENTER';c.align_y='CENTER'
    file=Path('/System/Library/Fonts/Supplemental')/font
    if file.is_file():c.font=bpy.data.fonts.load(str(file),check_existing=True)
    c.size=height;c.extrude=depth;c.bevel_depth=depth*.19;c.bevel_resolution=3
    return obj('inscription',c,pt,par,m)
silver=mat('a7bec6',.27,.73);milk='fff9e8';ink='122842';mint='16c89c';gold=mat('f7b136',.3,.38);orange='ff6415'
def leaves(loc,par,extent=1,shadow=False):
    for j in range(12):
        a=R(0,2*pi);p=Vector(loc)+Vector((cos(a)*R(.15,1),sin(a)*R(.1,1),R(-.12,.12)))*extent
        if not shadow:curve([loc,(p+Vector(loc))*.5+Vector((0,0,.12)),p],.009,'62512a',par,[1,.68,.2])
        for i in range(14):
            x=p+Vector((R(-.27,.27),R(-.25,.25),R(-.15,.15)))*extent
            l=R(.055,.14)*extent
            o=mesh('leaf',[(0,0,0),(.38*l,.42*l,.13*l),(0,l,0),(-.38*l,.42*l,.11*l),(0,.48*l,.03*l)],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)],pick(['599d22','abcd26','97d52c','3f930f','b5dc27']),par,x)
            o.rotation_euler=[R(-1.6,1.6),R(-1,1),R(-pi,pi)]
            if shadow:o.visible_camera=False;o.visible_glossy=False
    for f,t in [(start-2,0),(start+30,.07),(start+80,-.06),(end+2,.04)]:
        key(par,f,rot=(.25*t,.19*t,t))

def hero():
    # dimensions in metres, pivot at pelvis
    root=group((.18,0,0),name='student')
    skin=mat('e68a54',.52);shirt=mat('4f9be9',.58,0,110);denim=mat('202e4b',.65,0,100)
    body=group((0,0,.92),root,'chest')
    for f,h,turn,bend in [(0,0,-6,-2),(21,.016,-8,-5),(37,.002,-4,-3),(54,.046,6,-7),(77,.052,9,-8),(94,.009,10,-4),(107,.0,6,-1),(122,.01,2,-3)]:
        key(body,f,(.012*sin(f*.078),0,.92+h),(rad(bend),0,rad(-turn)))
    for side in [-1,1]:
        x=side*.108
        shoe=group((x,.13,.034),root,'shoe'+str(side))
        for f,u in [(0,0),(24,.07),(39,0),(54,.225),(76,.24),(94,0),(123,0)]:
            key(shoe,f,rot=(-u,0,-side*.16))
        box((0,-.082,0),(.124,.28,.061),mat('faf9ed',.53),.028,shoe)
        box((0,-.082,-.026),(.122,.276,.016),'c67534',.007,shoe)
        oval((0,-.072,.044),(.061,.14,.048),milk,shoe)
        box((0,-.157,.061),(.119,.125,.107),milk,.037,shoe)
        box((0,-.214,.074),(.071,.019,.05),'1c9281',.009,shoe)
        for j in range(3):box((0,-.219,.009*j+.062),(.037,.011,.003),milk,.001,shoe)
        tube((0,-.145,.07),(0,-.145,.217),.042,milk,shoe)
        leg=lathe([(z,side*q,y,w,h) for z,q,y,w,h in [
            (.16,.111,-.01,.066,.069),(.175,.112,-.01,.075,.078),(.19,.11,-.016,.075,.078),(.201,.11,-.02,.064,.07),(.215,.115,-.02,.079,.082),(.24,.12,-.023,.069,.079),(.43,.113,.005,.086,.092),(.48,.11,.016,.082,.085),(.5,.11,.009,.092,.088),(.54,.106,.02,.083,.095),(.64,.105,.014,.091,.1),(.84,.093,-.001,.101,.123),(.91,.088,0,.107,.128),(1,.08,0,.1,.115)]],denim,root,soft=2,wrinkle=.026)
        for f,u in [(0,0),(24,.012),(39,0),(55,.05),(76,.052),(94,0),(123,0)]:key(leg,f,(0,0,u))
    lathe([(z,0,0,w,h) for z,w,h in [(-.115,.21,.161),(-.11,.223,.169),(-.09,.218,.157),(-.04,.215,.152),(.01,.228,.141),(.065,.193,.137),(.18,.192,.136),(.27,.205,.141),(.42,.228,.138),(.48,.256,.123),(.53,.171,.098),(.55,.09,.08)]],shirt,body,soft=2,wrinkle=.049)
    for side in [-1,1]:
        arm=group((side*.211,0,.461),body,'arm'+str(side))
        for f,u in [(0,.13),(25,.0),(51,-.085),(74,.02),(101,.15),(122,.10)]:
            key(arm,f,rot=(u*side+.095,-side*(.21+u*.35),0))
        lathe([(z,0,y,a,b) for z,y,a,b in [(-.553,.026,.033,.036),(-.49,.002,.036,.036),(-.39,-.014,.049,.05),(-.32,-.012,.054,.055),(-.275,-.01,.046,.048),(-.16,0,.067,.065),(.01,0,.052,.061)]],skin,arm,soft=1)
        lathe([(z,0,0,a,b) for z,a,b in [(-.245,.074,.081),(-.238,.09,.092),(-.212,.091,.093),(-.209,.083,.089),(-.19,.091,.092),(-.081,.083,.097),(-.025,.089,.104),(.04,.072,.08),(.056,.026,.05)]],shirt,arm,soft=2,wrinkle=.04)
        oval((0,.04,-.575),(.041,.05,.065),skin,arm)
        for j in range(4):
            oval((side*.017,.005+j*.021,-.622+.005*abs(j-1)),(.021,.014,.035),skin,arm)
        oval((-side*.027,.078,-.59),(.015,.02,.04),skin,arm)
        if side<0:
            tube((0,.012,-.522),(0,.016,-.49),.043,ink,arm)
            oval((-.007,-.026,-.504),(.024,.01,.024),silver,arm)
    tube((0,0,.5),(0,0,.663),.081,skin,body)
    oval((0,0,.541),(.122,.109,.047),mat('77bcfa'),body)
    head=group((0,0,.68),body,'skull')
    for f,u in [(0,20),(20,17),(45,-7),(78,-32),(94,-35),(112,-15),(121,-14)]:key(head,f,rot=(rad(-3),rad(3*sin(f*.05)),rad(u)))
    oval((0,.0,.025),(.142,.145,.171),skin,head,32)
    for side in [-1,1]:
        oval((.139*side,0,.003),(.026,.028,.045),skin,head)
        oval((.146*side,-.016,.005),(.017,.015,.032),'c76645',head)
    hair=mat('261c23',.42)
    oval((0,-.029,.076),(.161,.163,.151),hair,head,32)
    oval((0,-.072,.016),(.137,.092,.102),hair,head,28)
    for j in range(112):
        a=R(-pi,pi);h=R(.48,2.12);r=R(.14,.166)
        pt=Vector((cos(a)*r*sin(h),-.024+sin(a)*r*sin(h),.077+r*cos(h)))
        if args.scene.startswith('face') and pt.y>.061 and pt.z<.13:continue
        endpt=pt+Vector((R(.005,.063),R(-.038,.02),R(-.085,-.039) if h>1.14 else R(.0,.041)))
        curve([pt*.79,pt,endpt],R(.013,.029),pick([hair,hair,'251b1c','37242a']),head,[.83,1,.02])
    amber=mat('ed6817',.58,0,160);rust=mat('ac3d13',.55,0,120);strap=mat('7d341a',.65,0,130)
    for i in [-1,1]:
        curve([(i*.155,.067,.355),(i*.159,0,.51),(i*.148,-.104,.476),(i*.147,-.138,.414),(i*.144,-.149,.16),(i*.185,-.083,.052),(i*.22,.022,.106)],.028,strap,body)
        curve([(i*.155,.056,.376),(i*.16,0,.53),(i*.15,-.12,.485),(i*.144,-.155,.398)],.019,amber,body)
    bag=group((0,-.188,.231),body,'pack')
    for f,y in [(0,0),(24,.006),(41,-.006),(59,.014),(79,.002),(94,-.015),(103,.004),(122,.0)]:key(bag,f,(0,-.188,.231+y),(y,0,y))
    curve([(-.064,0,.19),(-.06,0,.256),(0,0,.27),(.06,0,.256),(.064,0,.19)],.013,strap,bag)
    box((0,0,0),(.39,.192,.464),amber,.087,bag)
    box((0,-.021,-.171),(.373,.171,.117),rust,.048,bag)
    box((0,-.057,.013),(.363,.135,.418),amber,.061,bag)
    for side in [-1,1]:
        box((side*.181,-.02,-.087),(.057,.118,.159),rust,.021,bag)
        box((side*.184,-.02,-.077),(.056,.119,.133),amber,.018,bag)
        box((side*.166,.016,-.234),(.024,.012,.138),strap,.004,bag).rotation_euler.y=side*.125
    for j,y in enumerate([-.064,-.103]):
        x=.19-j*.014
        curve([(-x,y,-.131),(-x,y,.082),(-x+.026,y,.179),(0,y,.226-j*.015),(x-.026,y,.179),(x,y,.081),(x,y,-.131)],.005,strap if j==0 else rust,bag)
    box((0,-.133,-.063),(.295,.066,.173),amber,.03,bag)
    box((0,-.163,-.016),(.255,.009,.012),strap,.004,bag)
    box((0,-.167,-.104),(.081,.009,.039),'6d3627',.004,bag)
    for x,z,y in [(-.104,-.016,-.174),(.176,.072,-.114),(.193,.046,-.076)]:
        box((x,y,z-.017),(.012,.009,.04),gold,.003,bag)
        oval((x,y-.005,z-.03),(.004,.002,.006),strap,bag)
    for j in range(25):box((-.12+j*.01,-.166,-.031),(.004,.002,.0015),'ffb055',0,bag)
    badge=group((.091,-.133,.115),bag)
    oval((0,0,0),(.047,.011,.047),gold,badge,32)
    oval((0,-.005,0),(.043,.01,.043),'ffcd05',badge,32)
    for x in [-.014,.014]:oval((x,-.015,.011),(.004,.002,.007),ink,badge)
    curve([(-.023,-.013,-.004),(0,-.016,-.022),(.023,-.013,-.004)],.003,ink,badge)

def station():
    bg.inputs[1].default_value=.57
    s.view_settings.exposure=.31
    cam=camera((0,-4.26,1.10),(0,0,.955),34,7)
    for f,y in [(0,-4.64),(122,-4.28)]:aim(cam,(0,y,1.1),(0,0,.955),f)
    pic([(-14,21,-8.6),(14,21,-8.6),(14,21,7.16),(-14,21,7.16)],'pudong.png',1.13)
    light('SUN',(5,1.59,3.95),(0,0,0),9.5,'ffdf98',.036)
    light('AREA',(-3,-3,4),(0,0,1),104,'fff0dc',4)
    light('AREA',(2,.9,3),(0,0,1),123,'fff0b4',2)
    tiles=mat('dde0d9',.24,.12,135)
    box((0,0,-.076),(17,8,.067),'9c9b91')
    for j in range(5):
        for i in range(-5,6):box((i*.8+.135,1.1-.801*j,-.025),(.797,.797,.05),tiles,.004)
    box((0,.812,.002),(10,.16,.008),'f8b329',.003)
    for j in range(2):
        for i in range(-45,46):oval((i*.07,.77+j*.078,.01),(.02,.02,.004),'ffca2f')
    rail=mat('d8e0da',.25,.56)
    for z in [.075,.441,1.04,1.12]:
        box((0,1.32,z),(10,.1,.06 if z>.8 else .115),rail,.009)
    for i in range(-4,5):
        x=i*1.41-.39
        box((x,1.33,.591),(.062,.108,1.18),rail,.009)
        box((x+.03,1.32,.61),(.018,.11,1.113),ink,.004)
        box((x+.705,1.36,.268),(1.37,.025,.25),'c0cecf',.008)
        for j in range(15):
            box((x+.064+.089*j,1.29,.912),(.041,.011,.032),milk,.004)
    for x in [-.76,-3.3,3.42]:
        box((x,.28,1.91),(.61,.48,3.85),mat('82c6bf',.42),.018)
        box((x,.28,.084),(.627,.493,.168),silver,.008)
        for z in [.182,.86,1.61,2.44]:
            box((x,.28,z),(.614,.481,.008),'679896')
        box((x+.187,.012,1.48),(.126,.056,.128),silver,.013)
        box((x+.187,-.023,1.48),(.102,.03,.102),mat('ffaf1d',emit=2),.009)
        box((x,.027,1.136),(.565,.035,.196),mat('fffce7',emit=.25),.015)
        box((x,.003,1.054),(.54,.016,.023),'0bc398',.002)
        for text,z,h,ft in [('龙阳路',1.166,.109,'Arial Unicode.ttf'),('LONGYANG ROAD',1.098,.029,'Arial Bold.ttf')]:
            t=title(text,(x,.001,z),h,ink,font=ft,depth=.001)
            t.rotation_euler.x=pi/2
        for j in [-1,1]:tube((x,.28,1.96),(x+j*.88,.28,2.58),.073,milk)
    for j in range(8):
        y=.5+j*.535
        box((0,y,2.723),(14,.084,.16),milk,.012)
    for x in [-3,-.76,1.96,3.2]:box((x,2.25,2.62),(.18,4,.17),milk,.015)
    for i in range(27):
        box((-5+i*.38,2.25,2.818),(.21,4,.031),milk,.003)
    for x in [-2,1.61]:
        box((x,.54,2.53),(1.15,.14,.065),silver,.008)
        box((x,.54,2.494),(1.08,.12,.02),mat('fffacc',emit=2),.005)
    # Moving coupled cars with inset windows, door lights and reflections
    train=group(name='Line 16')
    for f in range(-5,131,5):key(train,f,(-19+f*.385,0,0))
    dark=mat('133753',.14,.54);paint=mat('f0f6f2',.27,.16)
    for a in range(4):
        root=group((a*7.78,2.62,0),train)
        box((0,.57,1.08),(7.68,1.08,2.79),paint,.175,root)
        for z,h,m in [(.544,.24,'08b39d'),(.358,.039,'0dbbac'),(2.185,.091,'04b2a0')]:
            box((0,.026,z),(7.49,.018,h),m,.008,root)
        for x in [-2.97,-2.01,2.01,2.97]:
            box((x,.01,1.12),(.959,.047,2.1),silver,.022,root)
            box((x,-.02,1.12),(.908,.041,2.047),paint,.022,root)
            box((x,-.044,.54),(.904,.019,.242),'0eaf99',.008,root)
            box((x,-.06,1.414),(.654,.058,1.01),dark,.028,root)
            box((x,-.091,1.46),(.55,.023,.815),'326e80',.009,root)
        for x in [-.694,.694]:
            box((x,.002,1.44),(1.336,.107,1.052),dark,.05,root)
            box((x,-.049,1.44),(1.264,.031,.965),mat('537987',.18,.42),.015,root)
            box((x,-.07,1.657),(1.27,.01,.032),dark,0,root)
            for j in range(3):
                box((x+R(-.45,.45),-.071,1.462),(.084,.012,.888),'a2ccca').parent=root
            for j in range(2):
                xx=x+R(-.42,.42)
                oval((xx,-.089,1.33),(.108,.015,.128),ink,root)
                oval((xx,-.089,1.071),(.196,.013,.198),pick([ink,'1c3d44','335971']),root)
    for i in range(2):
        # Wind-blown plane-tree canopy and moving light on the ground.
        g=group(((-1 if i==0 else 1)*1.958,-.64,2.035+i*.15))
        leaves((0,0,0),g,.78)
    leaves((0,0,0),group((3.2,1.15,2.35)),1.22,True)
    for i in range(18):
        a=R(-3,2.7);h=R(.6,2.95)
        petal=oval((0,0,0),(.037,.014,.003),pick(['e9f57a','9dcc32','fff5b7','6cbd22']))
        for f in range(-1,136,15):
            t=f/30
            key(petal,f,(a+1.13*t+sin(i+t*4)*.146-2.18,-.6+.68*sin(i+t),h-.49*t+.16*sin(i+3*t)),(t*4,i+t,t*3))
    hero()

