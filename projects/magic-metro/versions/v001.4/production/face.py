# The same commuter seen from the other side of the platform.
mom=scene in ['hello','come','where','egg','stay','dinner']
call=scene in ['hello','come','where','egg','yes','gone','stay']
close=scene in ['idea','yes','gone','where','time','stay']
drink=scene in ['after','before']
shade()
bg.inputs[1].default_value=.73
s.view_settings.exposure=.17
sky=pic([(-9,9,-3.775),(9,9,-3.775),(9,9,6.35),(-9,9,6.35)],'pudong.png',1.38)
O=bpy.data.objects
skin=mat('e68a54',.52);blush='f78156';hair='2a1922';blue='519bea'
if not mom:
    hero();root=O['student'];head=clear(O['skull']);body=clear(O['chest'])
    for k in (-1,1):
        a=clear(O['arm'+str(k)])
        a.rotation_euler=(.14,-k*.186,0)
        curve([(k*.164,.036,.50),(k*.15,.11,.466),(k*.131,.13,.305),(k*.142,.139,.08),(k*.213,.047,.064)],.022,'994617',body)
    for j in range(3):oval((0,.15,.469-.043*j),(.009,.007,.009),milk,body)
else:
    root=group();body=group((0,0,.92),root);head=group((0,0,.68),body)
    oval((0,.0,.025),(.15,.146,.17),skin,head,40)
    for k in (-1,1):
        oval((k*.142,0,.003),(.026,.028,.045),skin,head)
        oval((k*.153,.008,-.023),(.012,.013,.014),gold,head)
    oval((0,-.044,.076),(.168,.158,.154),hair,head,40)
    oval((0,-.136,.20),(.096,.103,.092),hair,head,32)
    for i in range(11):
        a=i*.013
        curve([(-.07,-.032,.201),(-.078+a,.073,.197),(.019+a*.57,.114,.156),(.133,.072,.084),(.149,.024,.012)],.019,pick(['37202b','40222c',hair]),head,[.75,1,.94,1,.17])
    for k in (-1,1):
        oval((.123*k,.022,.107),(.048,.065,.10),hair,head,24)
        curve([(-.063,.082,.18),(-.107,.107,.131),(-.139,.076,.066)],.032,hair,head,[.9,1,.5])
    tube((0,0,.404),(0,0,.652),.076,skin,body)
    lathe([(-.245,0,0,.26,.177),(.06,0,0,.208,.149),(.336,0,0,.214,.166),(.49,0,0,.26,.119),(.518,0,0,.19,.104),(.544,0,0,.081,.082)],milk,body,soft=2)
    box((0,.154,.196),(.333,.067,.428),'ffc83e',.033,body)
    for k in [-1,1]:
        curve([(k*.119,.174,.337),(k*.123,.106,.491),(k*.121,.016,.518),(k*.119,-.096,.469)],.024,'ffbb28',body)
        oval((k*.121,.185,.367),(.016,.011,.016),gold,body)
        oval((k*.213,0,.391),(.083,.093,.109),milk,body)
        tube((k*.217,.004,.374),(k*.236,.055,.094),.054,skin,body,.038)
    for i in range(4):box((-.119+.08*i,.194,.241),(.012,.009,.298),milk,.004,body)
# Eye direction leads the turn. Brow and mouth have separate anticipation.
for k in [-1,1]:
    eye=group((k*.056,.134,.035),head)
    eye.rotation_euler.z=-.326*k
    oval((0,0,0),(.032,.018,.043),milk,eye,26)
    pupil=group((0,.016,.001),eye)
    oval((0,0,0),(.021,.009,.031),'673421',pupil,28)
    oval((0,.006,.001),(.017,.008,.026),'201723',pupil,28)
    oval((.007,.013,.011),(.006,.002,.007),'ffffff',pupil)
    oval((-.007,.013,-.011),(.002,.002,.003),milk,pupil)
    for f,z in [(0,1),(16,1),(21,.043),(25,1),(65,1),(68,1.12),(95,1)]:key(eye,f,scale=(1,.55+.45*z,z))
    for f,x in [(0,.002),(34,.003),(40,-.007 if not mom else .009),(73,-.005),(78,.002)]:key(pupil,f,(x,.016,.001))
    brow=group((k*.056,.13,.093),head);brow.rotation_euler.z=-.31*k
    curve([(-.036,0,0),(0,.007,.009),(.036,0,0)],.008,hair,brow,[.52,1,.46])
    for f,z,a in [(0,0,.065),(32,.002,0),(52,.014 if k==1 else .003,.28 if scene in ['before','where','time'] else .124),(86,.005,.026)]:
        key(brow,f,(k*.056,.13,.093+z),(0,k*a,-.31*k))
    cheek=oval((.085*k,.11,-.016),(.027,.009,.012),blush,head);cheek.rotation_euler.z=-.6*k
oval((0,.15,.006),(.019,.019,.016),skin,head,26)
mouth=group((0,.132,-.04),head)
curve([(-.037,-.004,.005),(0,.003,-.007),(.037,-.004,.005)],.004,'732d22',mouth,[.65,1,.65])
jaw=oval((0,.001,-.004),(.029,.006,.019),'742c29',mouth,24)
for f in range(0,112,5):
    talking=call and not (scene=='egg' and f<53)
    k=(.18+.82*abs(sin(f*.39))) if talking and 8<f<79 else (.99 if scene in ['after','time'] and 43<f<86 else .08)
    key(jaw,f,scale=(k**.69,1,k))
for f,k in [(0,.74),(35,.94),(52,1.29),(89,.9)]:key(mouth,f,scale=(k,1,-.84 if scene=='before' else k))
pos=-.181 if drink or scene in ['office','dinner'] else (.125 if mom else -.056)
root.location.x=pos;root.rotation_euler.z=pi+(-.19 if mom else .19)
for f,r,z in [(0,-.08,0),(21,-.014,-.013),(32,.01,.002),(53,.14,.017),(76,.09,-.004),(100,.063,.007)]:
    if scene=='yes':r=.215*cos(f*.114)
    if scene=='before':r=.208*sin(f*.069);z+=.04*sin(f*.093)
    if scene=='after':z+=.044 if f>43 else -.039
    if scene=='time':r=-.155*cos(f*.095)
    if scene=='where':r=.187*sin(f*.09)
    if scene=='come':r=-.109;z+=.014
    if scene=='stay':r=-.059
    key(body,f,(0,0,.92+z),(-.055,0,.02*sin(f*.09)))
    key(head,f,(0,0,.68),(r if scene=='yes' else -r,.06*sin(f*.074),(.22 if mom else -.24)*sin(f*.049)))
if call:
    k=1 if mom else -1
    phone=group((k*.171,.027,.67),body)
    phone.rotation_euler=(.24,0,-k*.31)
    box((0,0,0),(.023,.099,.202),ink,.011,phone)
    box((k*.009,0,0),(.012,.096,.194),'ff812d',.005,phone)
    oval((k*.046,-.003,-.05),(.036,.045,.064),skin,phone)
    for j in range(4):oval((k*.028,.041,-.086+.023*j),(.025,.022,.012),skin,phone)
    tube((k*.242,.043,.242),(k*.219,.029,.603),.044,skin,body,.033)
    oval((k*.239,.04,.26),(.048,.048,.049),skin,body)
if mom:
    for x in [-2.01,-1.04,.096,1.26,2.13]:
        box((x,1.76,1.65),(.056,.16,3.7),milk,.018)
    for i in range(13):
        box((-.587+i*.071,1.8,.593),(.068,.157,1.2),'a3c85f',.03)
    for k in (-1,1):
        for i in range(13):tube((k*(.68+i*.076),1.53,.5),(k*(.772+i*.086),1.53,2.8),.064,'ffcb38' if i%2 else milk,k=24)
    box((0,1.34,1.204),(4,.52,.101),'ef9851',.017)
    for j in range(4):tree(-.94+j*.17,1.247,.79,group((0,0,1.218)))
    box((0,-.62,1.199),(3.4,.91,.102),'ffc27f',.038)
    for x,y in [(-.176,-.426),(.273,-.51)]:
        lathe([(1.253,x,y,.069,.069),(1.287,x,y,.089,.089),(1.39,x,y,.147,.147),(1.401,x,y,.145,.145),(1.4,x,y,.132,.132),(1.354,x,y,.114,.114)],milk,k=52,soft=1)
        oval((x,y,1.39),(.131,.131,.044),milk)
        for j in range(24):
            a=R(-pi,pi);r=R(.008,.109)
            oval((x+r*sin(a),y+r*cos(a),1.427-.23*r),(.028,.021,.023),pick(['ed401a','ffaf1d','ffe435']) if x>0 else milk)
    egg=group()
    for k in [-1,1]:
        tube((.439,.084,.099+k*.018),(0,0,.018*k),.007,'8b3924',egg,.004)
    oval((.288,.048,.062),(.058,.044,.045),skin,egg)
    for j in range(3):oval((.257+j*.022,.017,.072),(.013,.023,.028),skin,egg)
    arm=tube((0,0,0),(0,0,1),.053,skin,None,.036)
    elbow=Vector((.349,-.086,1.301))
    oval(elbow,(.056,.054,.053),skin)
    e=group(par=egg)
    for j in range(7):oval((R(-.028,.028),R(-.015,.015),R(-.017,.018)),(.035,.02,.022),pick(['ffc10c','ffd73c','f69410']),e)
    if scene=='egg':
        motion(egg,[(0,(-.155,-.444,1.469)),(37,(-.197,-.414,1.511)),(70,(.115,-.173,1.566)),(88,(.126,-.172,1.564)),(100,(-.016,-.233,1.516))])
        for f,k in [(67,1),(79,.005)]:key(e,f,scale=(k,)*3)
    else:motion(egg,[(0,(-.118,-.421,1.526)),(64,(-.165,-.451,1.462)),(100,(-.154,-.421,1.471))])
    for f in range(0,101,4):
        s.frame_set(f)
        v=egg.location+Vector((.288,.048,.062))-elbow
        key(arm,f,elbow,v.to_track_quat('Z','Y').to_euler(),(1,1,v.length))
else:
    for x in [-1.627,-.918,.837,2.106]:
        box((x,.918,1.39),(.197,.204,3.07),'62cabb',.017)
    for z in [1.04,1.18,2.103,2.2]:box((0,1.29,z),(5.44,.057,.049),silver,.014)
    for i in range(12):
        g=group((-1.95+.34*i,1.686,.62));tree(0,0,R(.89,1.64),g)
    if drink or scene in ['office','home']:
        g=group((.372,.432,1.742))
        box((0,0,0),(.635,.112,.304),ink,.029,g)
        for k in [-1,1]:tube((k*.242,.018,.1),(k*.242,.018,.877),.014,silver,g)
        if drink:
            front('下 一 班',0,-.065,.079,.063,milk,g)
            front('3 分钟',0,-.064,-.045,.112,mat('ffb32e',emit=1.1),g)
        else:
            front('龙阳路',0,-.064,.028,.12,milk,g)
            front('LONGYANG ROAD',0,-.064,-.087,.034,mint,g)
    if scene=='after':
        g=group((.041,-.282,1.237))
        tube((0,0,0),(0,0,.177),.055,'ff9417',g,.073)
        tube((0,0,.16),(0,0,.181),.077,milk,g)
        tube((0,0,.18),(-.034,0,.33),.007,'de3825',g)
        sleeve=tube((-.034,0,.317),(-.048,0,.39),.01,milk,g)
        p=sleeve.location.copy()
        for f,z in [(0,0),(44,0),(62,.35),(88,.72)]:key(sleeve,f,p+Vector((z*.33,0,z)))
        oval((.026,.019,.055),(.057,.04,.066),skin,g)
        tube((.041,.032,.053),(.043,.247,-.172),.036,skin,g,.047)
    if scene=='office':
        box((-.19,-.332,.937),(.84,.39,.31),orange,.089)
        box((-.19,-.345,1.116),(.531,.286,.06),silver,.024)
        o=box((-.19,-.473,1.306),(.546,.036,.375),ink,.021);o.rotation_euler.x=.15
        oval((-.19,-.496,1.320),(.051,.016,.051),'ffd433')
if scene=='office':
    camkeys([(0,(-.17,-1.46,1.708),(-.18,0,1.58)),(40,(-.13,-1.49,1.717),(-.18,0,1.577)),(82,(0,-2.73,1.62),(0,0,1.417)),(100,(0,-2.643,1.55),(0,0,1.431))],54,4)
elif mom:
    camkeys([(0,(-.16,-1.87,1.693),(0,-.14,1.533)),(100,(.016,-1.53 if close else -1.802,1.69),(.037,-.13,1.56))],52,8)
else:
    d=1.144 if close else 1.99;cx=pos if close else 0;z=1.623 if close else 1.55
    camkeys([(0,(-.16,-d,1.57),(cx,0,z)),(100,(.026,-d+.156,1.65),(cx,0,z+.017))],50,4.5)
