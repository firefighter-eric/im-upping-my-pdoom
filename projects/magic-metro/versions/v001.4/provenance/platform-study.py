station()
O=bpy.data.objects
c=clear(s.camera)
body=O['chest'];h=O['skull'];bag=O['pack'];train=O['Line 16']
if scene in ('award','pm'):
    for o in list(s.objects):
        if o.type=='LIGHT':
            o.data.energy*=.35 if o.data.type=='SUN' else 1.17
            o.data.color=rgb('85a6ff' if o.data.type=='SUN' else 'ffdfa4')[:3]
    bg.inputs[0].default_value=(.12,.29,.87,1);bg.inputs[1].default_value=.56
    sky=O['print'].data.materials[0].node_tree
    node=sky.nodes.get('Emission')
    mix=sky.nodes.new('ShaderNodeMixRGB');mix.blend_type='MULTIPLY';mix.inputs[0].default_value=1
    mix.inputs[2].default_value=(.084,.224,.554,1)
    sky.links.new(sky.nodes.get('Image Texture').outputs[0],mix.inputs[1]);sky.links.new(mix.outputs[0],node.inputs[0])
    for i in range(48):
        x=R(-6.5,6.5);a=R(.09,.23)
        z=R(.5,2.28);box((x,7.5,0),(a*.97,.21,z*2),pick(['284477','173253','2e6187']))
        for j in range(14):
            if R(0,1)>.6:box((x,7.388,z-.046-j*.073),(a*.55,.014,.027),mat(pick(['ffdf76','ffba40','ffefb8']),emit=3))
    light('AREA',(1.5,1.4,2),(0,0,1),153,'82d7ff',1.6)
    light('AREA',(-.95,-1,2.3),(0,0,1.3),52,'ffd463',1)
if scene=='award':
    for f,d in [(0,4.31),(70,4.54),(100,4.55)]:aim(c,(0,-d,1.1),(0,0,.955),f)
    clear(train)
    for f in range(-5,112,5):key(train,f,(-25+.482*f,0,0))
    for k in [-1,1]:
        arm=clear(O['arm'+str(k)])
        for f,r in [(0,.17),(24,.36),(43,.16),(53,.05),(63,1.44),(70,2.56),(77,2.24),(85,2.39),(102,2.36)]:key(arm,f,rot=(.02,-k*r,.06*k))
    clear(body)
    for f,z in [(0,.92),(30,.95),(52,.864),(69,.976),(76,.913),(86,.933),(100,.92)]:key(body,f,(0,0,z),(-.046,0,0))
    for i in range(130):
        x=R(-2.32,2.32);z=R(.86,2.5);y=R(-1.1,.7)
        o=box((0,0,0),(.023,.057,.003),pick(['ff841a','ffda10','fff8a7','50f3c5','f0461f']))
        for f in [56,67,79,91,106]:
            u=(f-56)/38;a=-1 if x<0 else 1
            key(o,f,(a*2.91*(1-u)+u*x,y,.65+u*(z+4)-5*u*u),(i+u*8,3*i+u*11,u*7))
elif scene=='badge':
    c.data.lens=66
    for f,d in [(0,.98),(40,1.16),(100,1.97)]:aim(c,(.295,-d,1.302),(.274,-.34,1.30),f)
elif scene in ('shoe','am','pm'):
    c.data.lens=51
    for f,x in [(0,-.018),(100,.338)]:aim(c,(x,-1.55,.248),(.18,0,.195),f)
    for k in [-1,1]:
        foot=clear(O['shoe'+str(k)]);x=k*.108
        if scene=='shoe':
            for f,z,d in [(0,.18,.38),(24,.14,.26),(52,0,0),(66,.01,-.01),(80,0,0)]:key(foot,f+(19 if k==1 else 0),(x,.13+d,.034+z),(-z*1.6,0,-k*.16))
            leg=[o for o in O['student'].children if o.name.startswith('tailor')][int(k>0)]
            clear(leg)
            for f,z,d in [(0,.18,.38),(24,.14,.26),(52,0,0),(66,.01,-.01),(80,0,0)]:key(leg,f+(19 if k==1 else 0),(0,d,z))
        else:
            for f in range(0,111,12):key(foot,f,rot=(-.22 if (f//12)%2 and k==1 else 0,0,-k*.16))

