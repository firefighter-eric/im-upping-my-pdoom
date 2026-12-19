exec(part('paper.py','# Daylit','if scene in [\'pass\''))
cameraDesk(10.35)
pad()
if scene in ('limit','margin','coins','cost'):
    if scene in ['limit','margin']:
        clock=group((-1.81,.15,.19))
        disc(0,0,0,1.604,navy,clock,.147);disc(0,0,.15,1.523,'ffd359',clock,.08);disc(0,0,.24,1.405,milk,clock)
        for i in range(60):
            a=i*pi/30
            o=strip(1.249*sin(a),1.249*cos(a),.28,.025 if i%5 else .062,.109 if i%5 else .233,navy if i<57 else red,clock)
            o.rotation_euler.z=-a
        for i in range(4):
            a=i*pi/2;text(str(i if i else 4),.886*sin(a),.886*cos(a),.29,.346,navy,clock)
        hand=group((0,0,.37),clock);strip(0,.461,0,.078,1.337,red,hand)
        disc(0,0,.389,.122,peach,clock,.055)
        for f,d in ([(0,0),(66,1),(79,1.079),(98,1.07)] if scene=='limit' else [(0,1.04),(47,.958),(100,.958)]):key(hand,f,rot=(0,0,-d*2*pi))
        x=1.565
        if scene=='limit':
            sticker('进闸 至 出闸',x,1.242,.219,3.05,.476,teal)
            text('4 小时',x,.313,.22,.798)
            pop(sticker('超时另付',x,-.713,.22,2.873,.672,red,fs=.43),64)
        else:
            sticker('预留 10 分钟',x,1.242,.219,3.05,.476,teal)
            text('240 − 10',x,.625,.211,.37)
            pop(text('230',x,-.071,.228,.942,teal),39)
            text('分钟 / 次',x,-.785,.211,.323)
            text('乘车约 171 分钟    +    候车、换向及步行 59 分钟',0,-1.611,.211,.221)
    else:
        for i in range(4):
            h=R(3,9)
            for j in range(int(h)):
                x=-2.984+i*.48;y=-.226+sin(i*4)*.393;z=.184+j*.092
                g=group();disc(0,0,0,.346,gold,g,.089);disc(0,0,.089,.292,lemon,g,.008)
                text('¥',0,0,.107,.39,peach,g)
                # Separate stacks in depth.
                x=-2.963+i*.684;y=.21+(-1)**i*.417
                f=i*5+j*3
                motion(g,[(f,(x,y,7+j*.12)),(f+14,(x,y,z)),(f+17,(x,y,z+.035)),(f+20,(x,y,z))])
        x=1.458
        if scene=='coins':
            sticker('390 元 ÷ 20,700 分钟',x,1.231,.217,3.75,.491,teal,fs=.284)
            pop(text('1.88',x,.213,.23,1.132,peach),42)
            text('分 / 分钟',x,-.557,.218,.377)
            text('含候车时间  ·  按每次 230 分钟估算',0,-1.427,.211,.236)
        else:
            text('平均票款',x,1.309,.216,.315)
            text('2.45',x,.31,.22,1.158,teal)
            for i,txt in enumerate(['分 / 公里','元 / 百公里']):
                g=sticker(txt,x,-.737,.239,3.17,.605,[teal,peach][i],fs=.389)
                for f,k in [(0,1-i),(46,1-i),(50,0),(57,i),(100,i)]:key(g,f,scale=(1,max(.001,k),1))
elif scene in ('work','rest','beds','ask','stacks'):
    if scene=='stacks':
        sticker('每日 9 趟',0,1.574,.229,3,.543,teal,fs=.361)
        for j in range(30):
            g=group((0,-.364+j*.018,.21+j*.031))
            for i in range(9):
                x=(i-4)*.724
                strip(x,0,0,.678,1.141,[mint,peach,'76bbee'][i//3],g)
                disc(x,.332,.024,.062,milk,g)
                if j in (0,29):text(str(i+1),x,-.093,.034,.421,navy,g)
            pop(g,0 if j==0 else 28+j*1.28,10)
        pop(sticker('30 天    270 趟',0,-1.345,.217,3.43,.535,navy,fs=.327),58)
    else:
        main={'work':'员工排班表    /    工种  乘客','rest':'出勤 30 天      休息 0 天','beds':'奇数日住哪儿？','ask':'15 晚     /     住宿待定'}[scene]
        sticker(main,0,1.609,.212,5.47,.552,navy,fs=.342)
        for j in range(30):
            x=(j%10-4.5)*.658;y=.814-(j//10)*.694
            g=group((x,y,.203))
            strip(0,0,0,.601,.609,'f7dfb2' if scene not in ['ask','beds'] or j%2==0 else 'b5e2d7',g)
            text(str(j+1),0,.138,.036,.247,navy,g)
            if scene in ['work','rest']:
                for i in range(3):pop(disc(-.158+i*.158,-.126,.039,.064,teal if i<2 else peach,g),j*1.69+i*2,9)
            elif j%2==0:
                b=group((0,-.118,.026),g);box((0,0,.06),(.408,.231,.136),milk,.065,b)
                for a in [-1,1]:strip(.149*a,0,.126,.024,.172,peach,b)
                pop(b,14+j*1.35 if scene=='beds' else 11+j*.57,13,1 if scene=='beds' else 1.28)
            else:
                disc(0,-.119,.024,.116,teal,g);disc(0,-.119,.054,.087,milk,g)
        pop(sticker({'work':'每天用 3 次','rest':'闸内累计 345 小时','beds':'回家吃饭   /   隔日一次','ask':'第 29 天   ·   滴水湖'}[scene],0,-1.43,.22,4.8,.501,teal,fs=.321),48)
elif scene=='timetable':
    text('地铁乘客   /   当日排班',0,1.48,.223,.375)
    for j,t in enumerate(['08:00–11:50','12:05–15:55','16:10–20:00']):
        y=.77-j*.92
        g=group((-1.22,y,.209));strip(0,0,0,4.019,.63,[navy,teal,navy][j],g);text(t,0,0,.029,.393,milk,g);pop(g,j*11)
        if j<2:
            b=group((2.08,y-.435,.216));box((-.608,0,.05),(.636,.513,.134),peach,.064,b)
            box((-.608,0,.122),(.546,.437,.072),milk,.035,b)
            disc(-.669,.016,.173,.13,lemon,b);disc(-.49,.062,.173,.093,red,b)
            text('休 15 分',.45,0,.035,.331,navy,b);pop(b,47+j*16)
elif scene=='pay':
    strip(0,1.604,.331,5.504,.299,navy)
    text('本月工资单',0,1.05,.226,.386)
    for i in range(19):strip(-2.347+i*.26,.573,.217,.162,.023,navy)
    text('¥390',.51,-.123,.216,1.067,navy)
    sign=strip(-1.736,-.127,.244,.723,.192,red)
    pop(sign,37,9)
    pop(sticker('实发   /   负三百九十元',0,-1.226,.21,4.62,.501,red,fs=.293),51)
elif scene in ('phone','hotel'):
    g=group((0,.02,.263))
    box((0,0,0),(2.315,4.182,.165),navy,.08,g)
    box((0,0,.089),(2.179,4.02,.055),teal if scene=='phone' else 'ffe0ab',.026,g)
    strip(0,1.836,.137,.475,.082,navy,g)
    if scene=='phone':
        disc(0,.823,.134,.52,'ffb934',g);text('妈',0,.818,.18,.579,navy,g)
        text('来 电',0,-.073,.153,.289,milk,g)
        for i in [-1,1]:
            disc(.568*i,-1.009,.147,.334,red if i<0 else '62d749',g)
            text('挂' if i<0 else '接',.568*i,-1.009,.197,.292,milk,g)
        for f in range(0,105,6):key(g,f,rot=(0,0,-.14+(.056 if f%12 else -.056)))
    else:
        text('住宿预订',0,1.29,.163,.342,navy,g)
        for j in range(3):
            y=.595-j*.68
            strip(0,y,.161,1.877,.533,milk,g)
            box((-.546,y,.219),(.55,.349,.138),blue,.064,g)
            box((-.68,y,.291),(.165,.301,.063),milk,.031,g)
            text('查看房价',.321,y,.202,.23,teal,g)
        sticker('共 15 晚',0,-1.463,.183,1.808,.428,red,g)
        motion(g,[(0,(0,0,.265),(0,0,.11)),(29,(0,0,.27),(0,0,.08)),(47,(0,0,1.42),(0,1.58,0)),(64,(0,0,.271),(0,pi,-.16)),(74,(0,0,.35),(0,pi,-.155)),(84,(0,0,.263),(0,pi,-.155))])
elif scene in ('nine','math'):
    for j in range(12):strip(0,1.61-j*.289,.176,6.72,.013,'b3dbe0')
    for j in range(22):strip(-3.04+j*.289,0,.176,.013,3.531,'b3dbe0')
    for i in range(9):
        x=(i-4)*.739
        pop(disc(x,.287,.214,.253,lemon if i<8 else peach,h=.078),i*4 if scene=='nine' else -19)
        if i%2==0 and i<8:pop(strip(x+.37,-.121,.224,1.193,.064,teal),23+i*4)
    if scene=='nine':
        text('小学二年级    /    奇偶数',0,1.281,.239,.33)
        pop(text('9 = 2 × 4 + 1',0,-.961,.247,.535),42)
    else:
        text('每公里  0.0245 元',0,1.234,.229,.403)
        pop(text('9 = 2 × 4 + 1',0,-.974,.249,.533),36)
    o=curve([(2.956+.359*cos(i*.22),.29+.346*sin(i*.22),.316) for i in range(59)],.031,red)
    for f,k in [(44,0),(86,1)]:o.data.bevel_factor_end=k;o.data.keyframe_insert(data_path='bevel_factor_end',frame=f)
elif scene=='loop':
    for j in range(22):
        o=curve([(-1.61+(1.184+j*.022)*cos(i*pi/32),.02+(1.04+.021*j)*sin(i*pi/32),.222+.022*j) for i in range(65 if j<21 else 52)],.034,['8e58d4','ac87ef','b293fa'][j%3])
        for f,k in [(j*2.93,0),(j*2.93+(27 if not j else 14),1)]:o.data.bevel_factor_end=k;o.data.keyframe_insert(data_path='bevel_factor_end',frame=f)
    text('4 号线',-1.61,.074,.245,.44)
    text('等长换算',1.67,1.108,.247,.33)
    pop(text('≈474',1.684,.211,.25,.912,'7141af'),49)
    text('圈',1.672,-.511,.255,.388)
    text('33.6 公里 / 圈',1.688,-1.175,.265,.265)

