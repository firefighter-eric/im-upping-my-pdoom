# Elevated track and harbour miniature. Trains move as coupled cars, with a second set of rails.
night=scene in ('harbour','festival','ledger','terminal')
if night:
    bg.inputs[0].default_value=(.13,.25,.74,1);bg.inputs[1].default_value=.57
    light('SUN',(-2,2,5),(0,0,0),1.94,'a2caff',.042)
    light('AREA',(1,-4,4),(0,0,1),157,'ffbb65',4)
    light('AREA',(-2,3,3),(0,0,0),338,'52bfff',3)
    s.view_settings.exposure=.42
else:shade()
water=mat('0daacb' if not night else '14509f',.185,.31)
glow=mat('ffcb63',emit=3.6);neon=mat('36e6da',emit=1.8)
glass=mat('123b53',.155,.49)
def metro(x,y,z,k=1,num=3):
    convoy=group((x,y,z));convoy.scale=(k,)*3
    for j in range(num):
        a=group((-j*1.798,0,0),convoy)
        box((0,0,.233),(1.744,.364,.405),mat('eef6ef',.32,.15),.089,a)
        for i in [-1,1]:
            box((0,i*.184,.272),(1.647,.019,.161),glass,.009,a)
            box((0,i*.184,.119),(1.64,.019,.058),mint,.009,a)
            for q in range(8):
                xx=-.68+.19*q
                box((xx,.195*i,.279),(.132,.008,.116),glow if night else '407794',.004,a)
                if q in [1,6]:box((xx,.202*i,.214),(.012,.012,.287),milk,.003,a)
        box((0,0,.443),(1.094,.21,.046),silver,.019,a)
        for q in range(12):box((-.411+.071*q,0,.467),(.015,.164,.009),ink,.003,a)
        for q in [-.53,.53]:
            box((q,0,.031),(.34,.269,.092),ink,.021,a)
            for h1 in [-.098,.098]:
                tube((q+h1,-.144,.038),(q+h1,.144,.038),.048,silver,a,k=24)
        if j==0:
            box((.856,0,.278),(.081,.297,.213),glass,.039,a)
            for i in [-1,1]:
                oval((.868,i*.103,.134),(.016,.041,.019),glow,a)
            box((.897,0,.328),(.01,.101,.026),glow,.004,a)
    return convoy
if scene in ('teal','red','road'):
    box((0,0,-.142),(40,40,.25),'fff6dc',.055)
    def car(x,y,m):
        g=group((x,y,.002))
        shell=mat(m,.244,.27)
        box((0,0,.42),(1.575,3.34,.596),shell,.288,g)
        box((0,-.04,.286),(1.57,3.237,.223),shell,.098,g)
        box((0,.084,.71),(1.326,2.144,.683),glass,.308,g)
        box((0,.202,1.008),(1.146,1.231,.117),shell,.055,g)
        for i in [-1,1]:
            for j in [-1,1]:
                a=i*.752
                tube((a-.108,j*1.031,.295),(a+.108,j*1.031,.295),.301,ink,g,k=48)
                tube((a,j*1.031,.295),(a+i*.119,j*1.031,.295),.202,silver,g,k=40)
                tube((a+.12*i,j*1.031,.295),(a+i*.127,j*1.031,.295),.084,ink,g,k=40)
                for k in range(5):
                    ang=k*2*pi/5
                    o=box((a+.127*i,j*1.031+.132*cos(ang),.295+.132*sin(ang)),(.012,.094,.037),milk,.005,g);o.rotation_euler.x=ang
            box((i*.501,-1.639,.502),(.399,.083,.114),glass,.041,g)
            box((i*.501,-1.685,.523),(.311,.024,.048),glow,.012,g)
            box((i*.728,-.571,.77),(.209,.113,.09),shell,.045,g)
            box((i*.67,.153,.749),(.031,.079,.458),shell,.014,g)
        box((0,-1.644,.301),(.928,.081,.136),ink,.038,g)
        box((0,-1.688,.29),(.31,.01,.104),milk,.004,g)
        return g
    if scene=='road':
        box((0,0,.0),(6.7,100,.044),'87a6ae')
        box((0,0,.024),(24,2.99,.035),'87a6ae')
        for i in range(-22,23):
            for a in (-1,1):
                box((a*1.052,i*.623,.05),(.038,.334,.022),milk)
                if abs(i)>6:box((i*.623,.04,.053),(.299,.043,.021),milk)
        for a in [-1,1]:
            g=car(a*2.14,6,'15b8bf' if a<0 else 'eb2e29');g.scale=(.721,)*3
            for f,x,y,b in [(0,2.17,6,0),(36,2.17,1.364,0),(55,2.514,.451,.468),(70,3.664,0,pi/2),(100,8.62,0,pi/2)]:key(g,f,(x*a,y,.046),(0,0,b*a))
            box((a*.336,0,.098),(.059,78,.089),silver)
            for j in range(8):tree(a*(3.99+.63*(j%4)),(-1 if j<4 else 1)*R(2,3.3),R(1.46,2.48),None)
        g=metro(0,6,.176,2.16,2);g.rotation_euler.z=-pi/2
        for j in range(-4,111,10):key(g,j,(0,6-.092*j,.17))
        camkeys([(0,(4.69,-8.99,5.33),(0,1.96,0)),(53,(.06,-3.21,10.23),(0,.21,0)),(100,(-.036,-1.59,12.7),(0,-1.4,0))],36,7)
    else:
        tube((0,0,-.06),(0,0,.139),2.323,milk,k=96)
        tube((0,0,.024),(0,0,.062),2.345,gold,k=96)
        g=car(0,0,'13b6bc' if scene=='teal' else 'df282b');g.location.z=.143
        for i in range(9):
            tube((0,0,.003),(0,0,.017),2.61+i*.236,'fff4ce',k=96) if i==0 else None
            o=box((-5+1.32*i,4.73,1.74),(1.227,.331,5.42),['faf0cb','ffdd71','fed7ab'][i%3],.154)
        if scene=='red':
            drop=oval((.532,-1.743,.611),(.051,.053,.098),mat('61cfff',.1,.32),g,32)
            for f,z,k in [(0,.562,.006),(34,.511,.89),(69,.24,1.11),(82,-.024,.61),(93,-.14,.02)]:key(drop,f,(.532,-1.741,z),scale=(k,k,k))
            camkeys([(0,(2.21,-5.237,1.63),(.24,-1.407,.664)),(100,(.898,-3.072,.66),(.45,-1.691,.532))],61,4.2)
        else:
            mic=group((-.992,-2.031,.197));tube((0,0,0),(0,0,.886),.023,ink,mic)
            oval((0,0,.897),(.081,.085,.126),ink,mic)
            box((0,-.002,.744),(.195,.156,.11),orange,.018,mic)
            front('?',0,-.088,.746,.11,milk,mic)
            pop(mic,27,27)
            camkeys([(0,(-4.1,-6.742,2.38),(0,-.384,.641)),(100,(-1.84,-6.08,1.516),(-.258,-.92,.652))],52)
else:
    box((0,0,-.1),(55,60,.185),water)
    if not night:
        # A fixed cyclorama with a mirror seam behind the camera.
        for i in range(-32,32):
            a=i*pi/32;b=(i+1)*pi/32
            vs=[(22*sin(t),22*cos(t),z) for t,z in [(a,-13.8),(b,-13.8),(b,20.2),(a,20.2)]]
            o=pic(vs,'pudong.png',1.27)
            centre={'ride':-4,'fly':7,'launch':0,'vista':0}.get(scene,0)
            u=lambda q:abs((.5-(q-centre)/30)%2-1)
            for p,co in zip(o.data.uv_layers.active.data,[(u(i),0),(u(i+1),0),(u(i+1),1),(u(i),1)]):p.uv=co
    else:
        box((0,16,7.11),(70,.16,26),mat('15378c',emit=.696))
        for j in range(100):
            x=R(-14,14);y=R(4.4,12.6);h=R(1,5.02)
            oval((x,13,R(3.1,10)),(.022,.019,.018),glow)
            if j<42:
                box((x,y,h/2),(.548,.613,h),pick(['263e75','173879','37528f']),.049)
                for k in range(int(h*4)):
                    if R(0,1)>.37:box((x,y-.314,h-.173-.245*k),(.437,.02,.055),pick([glow,neon]))
    for i in range(105):
        x=R(-10,10);y=R(-5.82,2.11)
        oval((x,y,.005),(R(.036,.174),.012,.009),pick([glow,neon] if night else [milk,'7affea','ffe981']))
    for k in [-1,1]:
        g=group((k*4.21,2.71,0))
        oval((0,0,.03),(3.98,1.38,.271),pick(['8fc34b','9bcb2a']),g,48)
        for j in range(21):
            x=R(-3.65,3.65);y=R(-.78,.874)
            tree(x,y,R(.9,2.06),group((0,0,.174),g))
        for j in range(6):house(-2.84+j*1.055,.09,1.34,group((0,0,.224),g),milk,'f46531' if j%2 else '2eb0d5')
    tower(group((0,2.83,0)),-1.249,0,2.047)
    for i in range(-13,14):
        x=i*1.521;g=group((x,0,0))
        box((0,0,.562),(.298,.565,1.124),'ecd9bc',.072,g)
        box((0,0,1.105),(1.525,.865,.186),milk,.034,g)
        for k in [-1,1]:box((0,k*.123,1.217),(1.522,.042,.06),silver,0,g)
        for j in range(7):box((-.646+j*.212,0,1.201),(.065,.429,.044),ink,.004,g)
        if scene=='launch':pop(g,11+i*2.37,15)
        if night:box((x,-.43,1.111),(1.499,.023,.035),neon)
    train=metro(0,0,1.25,1,4)
    startx,speed=(-6.6,.147)
    if scene=='ride':startx,speed=(-4.91,.128)
    if scene in ('ledger','festival','vista'):startx,speed=(-6,.167)
    if scene=='harbour':startx,speed=(-4.26,.121)
    for j in range(-10,121,5):key(train,j,(startx+j*speed,0,1.25))
    if scene=='launch':
        g=group((-.07,.81,2.217));box((0,0,0),(1.134,.158,1.103),mint,.072,g)
        t=title('16',(0,-.092,0),.79,milk,g,'Arial Black.ttf',.02);t.rotation_euler.x=pi/2
        pop(g,14,22)
        camkeys([(0,(4.21,-6.23,2.12),(-.42,0,.86)),(62,(.11,-5.4,1.851),(0,.13,1.764)),(100,(-1.96,-6.21,2.91),(1.15,0,1.582))],36,4.5)
    if scene=='ride':
        camkeys([(0,(-1.34,-3.38,1.875),(-4.71,0,1.478)),(50,(3.76,-3.83,2.3),(.96,0,1.468)),(100,(9.51,-4.07,3.5),(6.16,0,1.39))],40,5.4)
    if scene=='fly':
        camkeys([(0,(-8.796,-2.28,1.875),(-6.02,0,1.572)),(56,(-1.87,-4.32,2.74),(1.1,0,1.42)),(100,(3.571,-7.916,5.833),(4.211,0,1.49))],35,3.5)
    if scene in ['festival','vista','ledger']:
        for i in range(9):
            a=R(.04,.15)
            o=curve([(-7+j*.425,.88+.073*i+.57*sin(.3*j),2.85+.081*i+.39*cos(j*.36+i*.12)+j*.017) for j in range(36)],.032,pick([neon,glow,'d089ff'] if night else ['ac7cf0','e595ff','87eccc']))
            for f,q in [(2+i*3,0),(65+i*3,1)]:o.data.bevel_factor_end=q;o.data.keyframe_insert(data_path='bevel_factor_end',frame=f)
        camkeys([(0,(4.74,-9.69,3.47),(0,0,2.219)),(100,(-2.061,-9.62,5.438),(.13,0,2.66))],40,7)
    if scene=='harbour':camkeys([(0,(1.22,-4.423,1.396),(-2.612,0,1.62)),(100,(6.122,-6.72,2.169),(3.58,0,2))],38,5)
