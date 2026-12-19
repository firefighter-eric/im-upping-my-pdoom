# Daylit tabletop. Each type element has actual thickness, contact shadow and a paper hinge.
exec(part('map.py','bg.inputs','paper=group'))
bg.inputs[1].default_value=.76
s.view_settings.exposure=.12
navy='14365a';teal='008374';peach='ff7327';lemon='ffcb22';blue='3686d8';red='dc3726'
def text(t,x,y,z,h,m=navy,p=None):
    return label(t,x,y,z,h,m,p,'Arial Black.ttf' if t.isascii() else 'Arial Unicode.ttf')
def disc(x,y,z,r,m,p=None,h=.025):
    return tube((x,y,z),(x,y,z+h),r,m,p,k=56)
def strip(x,y,z,w,h,m,p=None):
    return box((x,y,z),(w,h,.035),m,.017,p)
def sticker(txt,x,y,z,w,h,c,p=None,fs=.26):
    g=group((x,y,z),p);strip(0,0,0,w,h,c,g);text(txt,0,0,.025,fs,milk,g);return g
def cameraDesk(near=10.8):
    camkeys([(0,(-.24,-3.04,near+.74),(-.12,0,0)),(100,(.21,-1.88,near),(.08,0,0))],45,6.7)
def pad():
    for j in range(3):
        o=box((0,.07,.048+j*.044),(7.84,4.46,.047),['41b8aa','f1bd71','fffce8'][j],.02);o.rotation_euler.z=[-.054,.034,0][j]
    for i in range(2):
        for j in range(15):disc(-3.74+i*7.48,1.98-j*.274,.162,.043,'b58563',h=.003)
def stub(x,y,z,back=False):
    g=group((x,y,z))
    box((0,0,0),(5.92,3.24,.11),peach,.054,g);box((-.035,.04,.047),(5.88,3.2,.053),orange,.025,g)
    for i in range(22):strip(.58,1.49-i*.14,.086,.018,.065,milk,g)
    if not back:
        text('上海漫游',-1.81,1.13,.086,.388,milk,g)
        text('90 次',1.72,.87,.086,.62,milk,g)
        text('¥390',1.72,.028,.086,.665,navy,g)
        text('计次票  /  示意',1.71,-.91,.086,.235,milk,g)
        for j in range(9):
            for i in range(10):
                o=disc(-2.551+.299*i,.68-.239*j,.085,.085,'fff4c2',g)
                if scene=='pass':pop(o,14+j*3+i,9)
                elif scene=='last' and i==9 and j==8:
                    for f,k in [(0,1),(48,1),(60,.001)]:key(o,f,scale=(k,)*3)
                elif scene=='last':o.data.materials[0]=mat('92411e')
    else:
        text('用满均价',-1.18,.98,.085,.354,milk,g)
        text('¥4.33',-1.18,0,.085,.896,navy,g)
        text('每  次',-1.18,-.94,.085,.28,milk,g)
        text('390',1.73,.55,.085,.61,milk,g);strip(1.72,0,.085,1.62,.035,milk,g);text('90',1.73,-.55,.085,.61,milk,g)
    return g
if scene in ['pass','price','last']:
    cameraDesk(9.1)
    g=stub(0,.14,.11,scene=='price')
    if scene=='pass':motion(g,[(0,(4.44,-2.6,.73),(0,.11,.34)),(25,(-.11,.21,.14),(0,0,-.073)),(35,(0,.146,.112),(0,0,-.042)),(100,(0,.146,.112),(0,0,.027))])
    elif scene=='price':motion(g,[(0,(0,.1,.92),(1.17,0,-.073)),(21,(0,.14,.11),(0,0,.026)),(100,(0,.14,.11),(0,0,.005))])
    else:
        g.rotation_euler.z=-.02
        seal=group((.15,-1.05,0));disc(0,0,0,.21,navy,seal,.32);disc(0,0,.32,.29,gold,seal,.12);disc(0,0,.44,.268,red,seal,.23)
        motion(seal,[(0,(.16,-1.07,4)),(51,(.16,-1.07,.207)),(60,(.16,-1.07,.22)),(81,(.16,-1.07,5))])
        pop(sticker('余 0 次',1.76,-.93,.3,1.75,.59,teal,fs=.346),57)
elif scene=='compare':
    cameraDesk()
    text('用满均价    /    元每次',0,1.72,.06,.332)
    for i,(num,cost) in enumerate([(35,'5.43'),(45,'4.67'),(60,'4.50'),(90,'4.33')]):
        x=(i-1.5)*1.865;g=group()
        box((0,0,0),(1.683,2.46,.071),[milk,milk,milk,peach][i],.035,g)
        text(str(num)+' 次',0,.69,.05,.405,navy,g)
        for k in range(7):strip(-.623+k*.207,.22,.064,.119,.02,navy,g)
        text(cost,0,-.355,.063,.478,teal if i<3 else milk,g)
        disc(0,-.941,.04,.108,[lemon,blue,teal,milk][i],g)
        t=3*i;motion(g,[(t,(0,-.9,.11+i*.14),(0,0,.18*i)),(t+35,(x,-.09,.12+i*.033),(0,0,0)),(65,(x,-.09,.12+i*.033)),(86,(x,.11 if i==3 else -.14,.49 if i==3 else .11),(0,0,.065 if i==3 else 0))])
elif scene in ('track','reverse','switch','trips','measure','odd','even','zero','rings'):
    cameraDesk()
    pic([(-4,-2.28,.02),(4,-2.28,.02),(4,2.28,.02),(-4,2.28,.02)],'summer-map.png')
    strip(-2.89,-1.45,.057,1.58,1.02,milk)
    text('16 号线',-2.89,-1.557,.093,.238,teal)
    for a in [-1,1]:
        g=group((a*3.03,.053,.03));disc(0,0,0,.795,milk,g,.055);disc(0,0,.064,.723,'94cf4c' if a<0 else '25bddd',g)
        if a<0:
            house(0,.018,1.27,g);tree(-.454,.195,.97,g);tree(.43,.22,1.1,g)
        else:
            for x in [-.22,.25]:
                oval((x,.06+x,.116),(.095,.23,.067),orange if x<0 else milk,g)
                tube((x,.06+x,.105),(x,.06+x,.67),.014,navy,g)
                mesh('sail',[(x,.06+x,.202),(x,.06+x,.68),(x+.176,.06+x,.226)],[(0,1,2)],milk,g)
        sticker('龙阳路' if a<0 else '滴水湖',a*3.03,-1,.12,1.45,.44,navy)
    if scene in ('odd','even','zero','rings'):
        y=.08
        strip(0,y,.078,4.68,.12,teal)
        if scene=='zero':disc(0,.2,.14,.875,milk)
        disc(0,0,0,.001,teal)
        if scene in ('odd','even'):
            flag=group();disc(0,0,0,.23,orange,flag,.114);disc(0,0,.12,.113,milk,flag)
            for j in range(10):
                x=(-1 if (j+int(scene=='even'))%2==0 else 1)*2.207
                key(flag,4+8.5*j,(x,y,.15))
                if j:
                    pop(disc(-1.719+.43*(j-1),1.43,.11,.17,teal if j<9 else orange),3+8.5*j,8)
                    pop(text(str(j),-1.719+.43*(j-1),1.43,.158,.24,milk),4+8.5*j,8)
            pop(sticker('第 1 天  ·  留在湖边' if scene=='odd' else '第 2 天  ·  回家吃饭',0,-1.19,.093,3.48,.52,orange if scene=='odd' else teal),64)
        else:
            for j in range(2):
                g=group()
                curve([(.897*cos(i*pi/16),.897*sin(i*pi/16),0) for i in range(33)],.059,peach if j else navy,g)
                motion(g,[(0,(3.03 if j and scene=='rings' else -3.03,.054,.165)),(81,(-3.03,.054,.22+j*.121))])
            if scene=='zero':
                pop(text('0',0,.255,.229,1.96,navy),2)
                pop(sticker('公里  ·  净位移',0,-.777,.196,2.69,.53,teal),13)
                g=group((-3,.14,.23));tube((0,0,0),(0,0,1.72),.031,gold,g);box((.382,0,1.56),(.7,.08,.35),red,.03,g);pop(g,24)
            else:text('起点      终点',0,1.395,.14,.373,navy)
    else:
        count={'track':1,'reverse':2}.get(scene,3)
        for j in range(count):
            y=.53-j*.493;d=-1 if j==1 else 1
            end=2.05*d
            g=group((-end,y,.128))
            strip(end,0,0,4.1,.104,[teal,blue,orange][j],g)
            mesh('arrow',[(end*2.05,.195,.008),(end*2.05,-.195,.008),(end*2.17,0,.008)],[(0,1,2)],navy,g)
            if j==count-1 or scene=='trips':
                t=11+j*19 if scene=='trips' else 5
                for f,q in [(t,.001),(t+(26 if scene=='trips' else 66),1)]:key(g,f,scale=(q,1,1))
            if scene=='track':
                for k in range(10):pop(disc(-1.91+k*.42,y,.198,.096,milk),9+k*6,8)
        msg={'track':'用满  ≈ 4.33 元 / 次','reverse':'假设可在闸内换向','switch':'第 3 趟    再到滴水湖','trips':'扣 1 次     乘 3 趟','measure':'58.962 × 3 ≈ 177 公里'}[scene]
        pop(sticker(msg,0,1.415,.154,4.74,.571,teal,fs=.321),4)
        if scene=='trips':pop(sticker('90  →  89',0,-1.086,.15,2.28,.58,orange,fs=.417),37)
        if scene in ['reverse','switch','track']:
            g=group();box((0,0,0),(.766,.26,.175),milk,.071,g);strip(0,-.011,.093,.683,.142,teal,g)
            for x in (-.25,-.125,0,.125,.25):strip(x,0,.114,.079,.107,navy,g)
            motion(g,[(4,(-1.913*d,y,.26)),(78,(1.913*d,y,.26))])

