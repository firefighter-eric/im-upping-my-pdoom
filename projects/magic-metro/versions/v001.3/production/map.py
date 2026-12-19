# The desk is built at 10x scale so paper edges, fibres, pencil marks and pins hold up in macro.
bg.inputs[1].default_value=.64
light('SUN',(5,4,6),(0,0,0),6.25,'ffe7b9',.044)
light('AREA',(-3,-3,7),(0,0,0),162,'fff7dd',6)
s.view_settings.exposure=-.04
wood=mat('d28a45',.54,0,95)
nt=wood.node_tree;b=nt.nodes.get('Principled BSDF')
coords=nt.nodes.new('ShaderNodeTexCoord');mapping=nt.nodes.new('ShaderNodeVectorMath');mapping.operation='MULTIPLY'
mapping.inputs[1].default_value=(4,182,10)
noise=nt.nodes.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=2;noise.inputs['Detail'].default_value=5
ramp=nt.nodes.new('ShaderNodeValToRGB');ramp.color_ramp.elements[0].color=rgb('a55722');ramp.color_ramp.elements[1].color=rgb('f4ba78')
for a1,a2 in [(coords.outputs['Generated'],mapping.inputs[0]),(mapping.outputs[0],noise.inputs['Vector']),(noise.outputs[0],ramp.inputs[0]),(ramp.outputs[0],b.inputs[0])]:nt.links.new(a1,a2)
for j in range(-5,6):box((0,j*1.35,-.19),(38,1.346,.36),wood,.012)
for x,y in [(-3.64,1.92),(4.7,-2.3),(3.4,2.6),(-2.42,-2.35)]:
    g=group((x+2,y+1.6,2.4));leaves((0,0,0),g,2.05,True)
for y,m,z in [(1.93,orange,.103),(2.25,'ffca27',.075)]:
    g=group((-4.73,y+.265,z));g.rotation_euler.z=-1.18
    tube((-1,0,0),(1,0,0),.07,m,g,k=6);tube((1,0,0),(1.23,0,0),.07,'efc38c',g,.019)
    tube((1.23,0,0),(1.29,0,0),.02,ink,g,0);tube((-1.18,0,0),(-1,0,0),.075,silver,g)
    tube((-1.33,0,0),(-1.18,0,0),.066,'ec7880',g)
for x,y in [(-4.31,-1.23),(-4.56,-.7),(4.22,.14),(4.45,.6)]:
    g=group((x,y,.031));g.rotation_euler.z=R(-1,1)
    curve([(.03,.12,0),(.03,-.12,0),(-.038,-.158,0),(-.06,.12,0),(.002,.2,0),(.07,.15,0),(.07,-.04,0)],.013,gold,g)
pot=group((4.31,2.45,0))
lathe([(0,0,0,.39,.39),(.03,0,0,.416,.416),(.58,0,0,.51,.51),(.62,0,0,.49,.49),(.615,0,0,.455,.455),(.54,0,0,.46,.46)],milk,pot,k=54)
tube((0,0,.52),(0,0,.566),.454,'57301b',pot,k=46)
for j in range(30):
    a=R(0,6.28);r=R(.1,.46)
    o=oval((cos(a)*r,sin(a)*r,.71+(.46-r)*.68),(.15,.086,.38),pick(['399327','a7c615','79c415','67a836']),pot)
    o.rotation_euler=(0,r*2.6,a)
paper=group((0,0,.035))
if args.scene=='table':
    cam=camera((.08,-2.06,10.85),(0,0,0),41,6)
    for f,x,l in [(120,-.45,44),(146,0,41),(159,.16,42),(172,-.21,43),(181,0,46)]:
        aim(cam,(x,-2.1,10.8),(x,0,0),f);cam.data.lens=l;cam.data.keyframe_insert(data_path='lens',frame=f)
    for f,z,a in [(120,1.1,.18),(130,.18,-.075),(143,.038,.02),(152,.035,0)]:key(paper,f,(-.5*z,.1*z,z),(0,.042*z,a))
for side in [1,-1]:
    prev=paper
    for j in range(4):
        g=group((0 if j==0 else side,0,0),prev)
        prev=g
        pts=[(x,y,.001) for x,y in [(min(side,0),-2.30),(max(side,0),-2.30),(max(side,0),2.30),(min(side,0),2.30)]]
        sideface=pic(pts,'summer-map.png',par=g)
        low=4+j if side==1 else 3-j
        for p,(u,v) in zip(sideface.data.uv_layers.active.data,[(0,0),(1,0),(1,1),(0,1)]):p.uv=((low+u)/8,v)
        box((side*.5,0,-.012),(1,4.6,.016),'fbf5d7',.005,g)
        if args.scene=='table':
            for f,h in [(119,1.33),(123,1.29),(138,.03),(142,.155),(150,.015),(181,.014)]:
                key(g,f+(2 if side==1 else 0),rot=(0,-side*((-1)**j)*h*(1 if j==0 else 2),0))
            if j==3:
                for f,a in [(150,.036),(155,.45),(161,-.015),(165,.138),(172,.005),(180,.032)]:
                    key(g,f+(8 if side<0 else 0),rot=(0,-side*a,0))
        else:g.rotation_euler.y=-side*((-1)**j)*.013*(1 if j==0 else 2)
# Scaled miniature buildings, each hinged at its own paper footprint.
def tree(x,y,k,par,z=.015):
    g=group((x,y,z),par);g.scale=(k,k,k)
    tube((0,0,0),(0,0,.32),.03,'8d5125',g,.017,k=7)
    m=pick(['74bd1b','498f24','8ec625','98cd28','299953'])
    for xx,yy,h,r in [(-.086,0,.26,.111),(.068,.023,.27,.125),(0,0,.4,.144),(.007,-.052,.28,.104)]:
        oval((xx,yy,h),(r,r,r*1.16),m,g,10)
def house(x,y,k,par,wall=milk,roof='ef5021'):
    g=group((x,y,.015),par);g.scale=(k,k,k)
    box((0,0,.213),(.57,.48,.43),wall,.013,g)
    for i in [-1,1]:
        a=box((0,i*.135,.507),(.65,.34,.047),roof,.012,g);a.rotation_euler.x=-i*.603
        box((i*.156,-.244,.278),(.109,.02,.132),ink,.006,g)
        box((i*.156,-.26,.28),(.01,.015,.135),milk,0,g)
    box((0,-.257,.101),(.115,.02,.206),'0b988e',.005,g)
    box((.161,.114,.584),(.087,.082,.17),'f8b058',.006,g)
    for i in [-1,1]:
        mesh('gable',[(i*.28,-.24,.41),(i*.28,.24,.41),(i*.28,0,.61)],[(0,1,2)],wall,g)
    return g
def tower(g,xx,yy,k):
    root=group((xx,yy,0),g);root.scale=(k,k,k)
    for i in range(3):
        a=i*2*pi/3;tube((cos(a)*.26,sin(a)*.26,0),(0,0,.55),.035,milk,root)
        tube((cos(a)*.046,sin(a)*.046,.43),(cos(a)*.046,sin(a)*.046,1.46),.027,'a6c9d3',root)
    for z,r in [(.45,.198),(1.23,.126),(1.57,.052)]:
        oval((0,0,z),(r,r,r),'ed3458',root,24)
        tube((0,0,z-.024),(0,0,z+.024),r*1.01,'f7e9ca',root,k=32)
    tube((0,0,1.26),(0,0,1.85),.033,milk,root,.006)
    tube((0,0,1.58),(0,0,1.73),.017,'ee3653',root,.01)
def model(x,y,kind,up,down):
    g=group((x,y,.081))
    for f,h in [(up-6,.001),(up+2,1.11),(up+6,.958),(up+9,1),(down,1),(down+2,1.054),(down+7,.001)]:
        key(g,f,rot=((1-min(1,h))*1.12,0,0),scale=(min(1,h*2),min(1,h*2),h))
    tube((0,0,0),(0,0,.08),.891,milk,g,k=64)
    tube((0,0,.08),(0,0,.105),.843,pick(['96c63b','79c459']),g,k=64)
    if kind==0:
        for j in range(4):
            a=j*1.571;house(.412*cos(a),.412*sin(a),.858,g,pick(['ffe691','fff4d4','fcb479']))
        for j in range(9):oval((-.64+j*.155,-.64+.014*(j-4)**2,.53),(.056,.062,.089),pick(['ff3f10','ffb11c']),g)
        tree(-.49,.42,.85,g);tree(.46,.41,.88,g)
    if kind==1:
        for j in range(14):
            a=.4*j;tree(.596*cos(a),.59*sin(a),R(.84,1.38),g,.108)
        tower(g,0,0,.79)
    if kind==2:
        tube((0,0,.105),(0,0,.129),.68,'10b8d1',g,k=64)
        for j in range(7):tree(.738*cos(j*.74),.738*sin(j*.74),R(.53,.78),g,.102)
        for j in [-1,1]:
            a=group((j*.24,j*.18,.16),g)
            oval((0,0,0),(.205,.073,.05),orange,a)
            tube((0,0,0),(0,0,.406),.012,ink,a)
            mesh('sail',[(0,0,.05),(.175,0,.06),(.03,0,.42)],[(0,1,2)],milk,a)
            a.rotation_euler.x=-.93
            a.rotation_euler.z=.48*j
    return g
def hand(grasp):
    hand=group(name='wrist')
    # Radial side in -Y. Fingers point to left, thumb closes from below.
    skin=mat('ef9964',.61);nail=mat('fbb88e',.4)
    g=group((0,0,0),hand)
    def segment(pts,r,t):curve(pts,r,skin,g,t)
    def finger(pts,r,t):
        segment(pts,r,t)
        oval(pts[-1],(r*t[-1],r*t[-1],r*t[-1]),skin,g)
    oval((1.84,.0,.41),(.868,.62,.327),skin,g,32)
    tube((1.94,.01,.4),(4.53,.03,.48),.407,skin,g,.52,k=32)
    oval((1.41,.012,.347),(.58,.59,.33),skin,g,28)
    if grasp:
        finger([(1.36,.21,.38),(1.03,.31,.5),(.43,.35,.37),(.042,.255,.038)],.191,[1.13,1,.85,.79])
        finger([(1.74,-.252,.31),(1.16,-.484,.24),(.69,-.406,.029),(.152,-.254,.0)],.229,[1.44,1.16,.9,.86])
        oval((.173,-.266,.169),(.129,.108,.03),nail,g,22)
        oval((1.23,-.31,.295),(.51,.327,.298),skin,g)
        for i in range(3):
            yy=.48-i*.25
            finger([(1.51,yy,.272),(1.12,yy+.132,.295),(.83+i*.095,yy+.127,-.077),(1.24,yy,-.267)],.167-i*.014,[1,1.01,.92,.89])
    else:
        finger([(1.52,-.126,.178),(.958,-.12,.263),(.36,-.09,.137),(.003,0,0)],.164,[1.18,1,.95,.814])
        oval((.084,0,.135),(.119,.096,.031),nail,g)
        for i in range(3):
            yy=.113+i*.205
            finger([(1.63,yy,.3),(1.08,yy+.02,.321),(.74+.09*i,yy+.08,.0),(1.11,yy,-.097)],.158-i*.012,[1,1,.96,.74])
        finger([(1.82,-.29,.3),(1.51,-.51,.156),(1.13,-.63,.093)],.217,[1.21,1,.8])
    tube((2.64,.03,.47),(4.94,.03,.5),.566,mat('5ba5fb',tex=75),g,.687,32)
    tube((2.53,.03,.465),(2.81,.03,.485),.572,'90c8ff',g,.59,32)
    bpy.ops.object.select_all(action='DESELECT')
    members=[o for o in g.children if o.data.materials[0]==skin]
    for o in members:o.select_set(True)
    bpy.context.view_layer.objects.active=members[0]
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.join()
    o=bpy.context.active_object
    o.data.remesh_voxel_size=.022
    bpy.ops.object.voxel_remesh()
    sm=o.modifiers.new('round knuckles','SMOOTH');sm.factor=.73;sm.iterations=7
    for poly in o.data.polygons:poly.use_smooth=True
    return hand

if args.scene=='table':
    h=hand(False)
    for f,x,y,z in [(121,6,-2,1.2),(144,4.9,-1.8,1),(154,3.79,-1.29,.71),(160,3.724,-1.29,.245),(163,3.72,-1.28,.263),(171,4.87,-1.26,1.18),(179,7,-1,1.19)]:
        key(h,f,(x,y,z),(0,-.23,-.29))
if args.scene=='pin':
    cam=camera((0,-3.26,10.84),(0,0,0),43,7.8)
    for f,x,y,l in [(255,-.12,-3.6,42),(315,0,-3.25,44),(335,.025,-3.25,44),(372,.11,-2.65,42),(406,.03,-2.6,44)]:
        aim(cam,(x,y,10.86),(x,.003,0),f);cam.data.lens=l;cam.data.keyframe_insert(data_path='lens',frame=f)
    for j,x in enumerate([-2.37,0,2.37]):
        model(x,.31,j,263+j*19,357+j*5)
        plate=group((x,-.823,.082))
        box((0,0,0),(1.2,.354,.052),['ec5520','128866','0d719f'][j],.024,plate)
        title(['小吃街','公 园','圆 湖'][j],(0,0,.035),.30,milk,plate,'Arial Unicode.ttf')
        for f,k in [(255,.001),(262+j*19-4,.001),(266+j*19,1.08),(270+j*19,1),(357+j*5,1),(365+j*5,.001)]:key(plate,f,scale=(k,k,k))
    case=group((3.298,-1.674,.109))
    box((0,0,0),(1.17,.888,.138),orange,.066,case)
    box((0,0,.071),(1.047,.763,.037),'ffcb6d',.017,case)
    lid=group((0,-.422,.086),case)
    box((0,.422,.422),(1.165,.879,.082),orange,.038,lid)
    for x in [-.552,.552]:box((x,0,.26),(.056,.863,.42),orange,.026,case)
    for y in [.015,.829]:box((0,y-.422,.26),(1.118,.06,.42),orange,.025,case)
    tube((0,.422,.462),(0,.422,.479),.266,'ffdf4e',lid,k=48)
    for x in [-.076,.076]:oval((x,.485,.482),(.023,.041,.007),ink,lid)
    curve([(-.136,.392,.483),(0,.299,.483),(.136,.392,.483)],.014,ink,lid)
    for f,a in [(254,2.26),(372,2.26),(380,1.35),(388,-.044),(392,.031),(397,0),(408,0)]:
        key(lid,f,(a,-.422,.086))
    holder=group()
    pin=group((0,0,0),holder)
    shiny=mat('f33e1a',.19,.14)
    oval((0,0,0),(.174,.174,.174),shiny,pin,42)
    tube((0,0,-.14),(0,0,-.718),.033,silver,pin,.003)
    tube((0,0,-.124),(0,0,-.23),.082,gold,pin,.059)
    h=hand(True)
    for f,x,y,z in [(254,-3.28,3.9,2.45),(264,-2.07,.35,1.99),(271,-2.01,-.155,1.19),
        (277,-1.89,.22,2.04),(284,.26,.38,2.49),(291,.29,-.149,1.48),
        (297,.46,.16,2.02),(304,2.14,.24,1.98),(312,2.27,-.071,1.24),(318,2.11,-.14,1.91),
        (329,2.09,-.113,1.96),(336,2.19,-.025,2.13),(351,2.77,-1.09,1.57),(363,3.443,-1.645,.437),(368,3.49,-1.64,.387),(378,3.49,-1.64,.387)]:
        key(holder,f,(x,y,z),(0,.93 if f<352 else 1.57,.11))
        key(h,f,(x,y,z),(0,-.31,.56+.24*sin(f*.056)))
    for f,x,y,z in [(373,4.05,-1.53,.83),(382,6,-1.3,1.86),(409,7,0,2.31)]:key(h,f,(x,y,z))
if args.scene=='sweep':
    for j in range(35):
        i=pick([-1,1])
        tree(-3.8+j*.224,R(2.69,3.36),R(.69,1.84),paper)
    for xx in [-1,1]:
        for n in range(3):
            house(xx*(.42+.47*n),2.19,.65,paper)
    for j in range(10):
        x=R(-1.32,1.32)
        if abs(x)>.48:tree(x,R(-1.98,-1.53),R(.47,.72),paper)
    
    cam=camera((0,-6.6,4.22),(0,0,.43),44,3.1)
    for f,x,y,z,ty,look,l in [(180,-.45,-.09,1.36,1.6,.14,33),(193,-.45,-1.85,1.77,.835,.29,34),(209,.19,-5.88,3.88,.05,.38,39),(226,.08,-6.46,4.66,.0,.38,41),(256,0,-6.7,5.16,.0,.36,42)]:
        aim(cam,(x,y,z),(x*.32,ty,look),f);cam.data.lens=l;cam.data.keyframe_insert(data_path='lens',frame=f)
    for i in [-1,1]:
        for j in range(20):
            x=i*(1.98+.54*(j%4)+R(-.051,.051));y=-1.68+.61*(j//4)+R(-.041,.041)
            if j in [2,4,7,9,12,14,17,19]:house(x,y,.745,paper,pick([milk,'f9b453','fff9bd']))
            else:tree(x,y,R(.65,1.25),paper)
        for j in range(6):
            root=group((i*(1.91+.5*(j%3)),1.33+.56*(j//3),.056))
            w=R(.22,.42);h=R(.51,1.41)
            box((0,0,h/2),(w,w,h),pick(['35abc9','ffc76d','d5eaf9','399bbf']),.022,root)
            for k in range(1,int(h/.104)):
                box((0,0,k*.102),(w+.018,w+.016,.017),milk,.006,root)
    tower(paper,-1.46,1.49,.99)
    for i in range(8):
        tree((-1)**i*(.51+.25*(i//2)),R(1.04,1.38),.53,paper)
    pts=[(.38*sin(2.76*y),y,.086) for y in [2.23-j*.22 for j in range(21)]]
    rail=curve(pts,.062,mat('01c388',.24,0,emit=.14))
    for f,k in [(179,.0),(190,.48),(202,1)]:rail.data.bevel_factor_end=k;rail.data.keyframe_insert(data_path='bevel_factor_end',frame=f)
    for x in [-1.43,1.43]:
        for y in [-1.58,-1.18,-.69]:tree(x,y,.76,paper)
    for j in range(10):
        y=2.14-j*.439
        pt=group((.38*sin(y*2.76),y,.124))
        tube((0,0,0),(0,0,.035),.071,milk,pt,k=28)
        tube((0,0,.035),(0,0,.04),.03,'03a977',pt)
        for f,a in [(177+j*2,.001),(182+j*2,1.31),(186+j*2,1)]:key(pt,f,scale=(a,)*3)
    for txt,sz,yy,zz,ft,lift in [('≈16,000',1.18,-.026,.823,'Arial Black.ttf',0),('公 里',.532,-.936,.453,'Arial Unicode.ttf',6)]:
        g=group((0,yy,zz))
        for depth,m,thick in [(0,mat('006458',.35),.094),(.113,'fff7ba',.031),(.15,'ffb811' if lift else '009976',.013)]:
            title(txt,(0,0,depth),sz,m,g,ft,thick)
        for f,k in [(192+lift,.001),(205+lift,1.075),(211+lift,.971),(216+lift,1),(257,1)]:
            key(g,f,(0,yy,zz*k),(rad(51)*k,0,0),(k,k,k))
    for i in range(48):
        x=R(-2.7,2.7);y=R(.5,1.22);h=R(1.07,2.35)
        c=box((0,0,0),(.112,.048,.021),pick(['ffb500','f65439','119e7b','33a4ea']),.003)
        for f,k in [(198,0),(213,1),(241,0)]:
            key(c,f,(x*(.8+(f-198)/48),y-.022*(f-198),.05+k*h),(f*.14,i*.77,f*.216),(max(.001,k),)*3)

