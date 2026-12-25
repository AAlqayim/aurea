import bpy, math, sys, random, bmesh, time, os
sys.argv_=sys.argv; import bottle as B
from mathutils import Vector, noise
def go(sm):
    B.SAMPLES=sm; B.reset(); s=bpy.context.scene; s.render.resolution_x=s.render.resolution_y=360
    c=s.camera; c.data.lens=85; c.location=(0,-7.9,4.33); t=bpy.data.objects.new('t',None); s.collection.objects.link(t); t.location=(0,0,.0)
    k=c.constraints.new('TRACK_TO'); k.target=t; k.track_axis='TRACK_NEGATIVE_Z'; k.up_axis='UP_Y'
    for o in list(s.collection.objects):
        if o.type=='MESH': bpy.data.objects.remove(o)
    def area(loc,e,sz):
        l=bpy.data.lights.new('a','AREA'); l.energy=e; l.size=sz; o=bpy.data.objects.new('a',l); s.collection.objects.link(o); o.location=loc; k=o.constraints.new('TRACK_TO'); k.target=t; k.track_axis='TRACK_NEGATIVE_Z'; k.up_axis='UP_Y'
    area((-3,-3,4),250,2.2); area((3.5,-1,2),100,1.6); area((0,4,3),260,2.5)
    n=s.world.node_tree.nodes; n['Map Range'].inputs[4].default_value=.5; n['Map Range'].inputs[3].default_value=.12
def M(col,r=.35,**k):
    def lin(c): return tuple((x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4) for x in c)
    return B.mat('m',Base_Color=(*lin(col),1),Roughness=r,**k)
def setm(o,m): o.data.materials.append(m); return o
def ball(r,loc,m,sc=(1,1,1),disp=0,f=2,sub=5,seed=0):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=sub,radius=1,location=loc); o=bpy.context.object
    for v in o.data.vertices:
        p=v.co.copy(); d=1+disp*noise.noise(p*f+Vector((seed*7.1,seed*3.3,0))) if disp else 1
        v.co=Vector((p.x*sc[0],p.y*sc[1],p.z*sc[2]))*r*d
    B.smooth(o,80); return setm(o,m)
def glassy(c,ior=1.45,r=.05): return M(c,r,Transmission_Weight=1,IOR=ior)
def petal(L,Wd,cup,curl,m,n=14):
    me=bpy.data.meshes.new('p'); bm=bmesh.new(); g=[]
    for i in range(n+1):
        t=i/n; w=Wd*math.sin(math.pi*min(1,t*.93+.04))**.7; row=[]
        for j in range(9):
            u=j/4-1; row.append(bm.verts.new((u*w,t*L*(1-.05*u*u),cup*u*u*w+curl*t*t*L+.03*math.sin(5*u+t*7)*t)))
        g.append(row)
    for a,b in zip(g,g[1:]):
        for j in range(8): bm.faces.new((a[j],a[j+1],b[j+1],b[j]))
    bm.to_mesh(me); o=bpy.data.objects.new('p',me); bpy.context.collection.objects.link(o); B.smooth(o,80)
    x=o.modifiers.new('s','SOLIDIFY'); x.thickness=.02; return setm(o,m)
def tube(pts,r,m,taper=None):
    cu=bpy.data.curves.new('c','CURVE'); cu.dimensions='3D'; cu.bevel_depth=r; cu.bevel_resolution=6; cu.use_fill_caps=True; sp=cu.splines.new('NURBS'); sp.points.add(len(pts)-1); sp.use_endpoint_u=True; sp.order_u=3
    for i,p in enumerate(pts): sp.points[i].co=(*p,1); sp.points[i].radius=taper[i] if taper else 1
    o=bpy.data.objects.new('c',cu); bpy.context.collection.objects.link(o); return setm(o,m)
def noisebump(m,scale,strength,c2=None,stretch=None,dist=.05):
    n=m.node_tree.nodes;l=m.node_tree.links;t=n.new('ShaderNodeTexNoise');t.inputs['Scale'].default_value=scale;t.inputs['Detail'].default_value=6;tc=n.new('ShaderNodeTexCoord');mp=n.new('ShaderNodeMapping');l.new(tc.outputs['Object'],mp.inputs[0]);l.new(mp.outputs[0],t.inputs['Vector'])
    if stretch: mp.inputs[3].default_value=stretch
    b=n.new('ShaderNodeBump');b.inputs['Strength'].default_value=strength;b.inputs['Distance'].default_value=dist;l.new(t.outputs[0],b.inputs['Height']);l.new(b.outputs[0],n['Principled BSDF'].inputs['Normal'])
    if c2:
        r=n.new('ShaderNodeValToRGB');r.color_ramp.elements[0].color=n['Principled BSDF'].inputs[0].default_value;r.color_ramp.elements[1].color=M(c2).node_tree.nodes['Principled BSDF'].inputs[0].default_value;r.color_ramp.elements[0].position=.35;r.color_ramp.elements[1].position=.65
        l.new(t.outputs[0],r.inputs[0]);l.new(r.outputs[0],n['Principled BSDF'].inputs[0])
    return m
def rot(o,x=0,y=0,z=0): o.rotation_euler=(math.radians(x),math.radians(y),math.radians(z)); return o
R=random.Random(4)
def citrus():
    # half an orange, cut face towards us
    root=bpy.data.objects.new('r',None); bpy.context.collection.objects.link(root); obs=[]
    rind=noisebump(M((.98,.55,.08),.38),38,.25,dist=.02)
    o=ball(1.0,(0,0,0),rind,sub=6); bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,0),plane_no=(0,0,1),clear_outer=True); bm.to_mesh(o.data); bm.free(); obs.append(o)
    pith=setm(B.lathe('p',[(0,-.02),(.985,-.02),(.99,.0),(.97,.02),(0,.02)]),M((1,.94,.80),.6)); obs.append(pith)
    flesh=noisebump(M((1,.60,.12),.18,Transmission_Weight=.35),16,.5,(1,.74,.28),dist=.04)
    for i in range(10):
        a0=2*math.pi*i/10+.035; a1=2*math.pi*(i+1)/10-.035; p=[]
        am=(a0+a1)/2; p=[(.09*math.cos(am),.09*math.sin(am))]+[(.88*math.cos(a0+(a1-a0)*t/8),.88*math.sin(a0+(a1-a0)*t/8)) for t in range(9)]
        e=B.extrude('s',p,.10,.035,0,4); e.rotation_euler=(math.pi/2,0,0); e.location=(0,0,.03); B.smooth(e,60); setm(e,flesh); obs.append(e)
    for o in obs: o.parent=root
    root.rotation_euler=(math.radians(38),math.radians(-14),0)
def floral():
    m=M((.96,.55,.68),.45,Subsurface_Weight=.3); m2=M((.99,.76,.82),.45,Subsurface_Weight=.3)
    for ring,(n,L,curl,tilt,mm) in enumerate([(7,1.05,.10,14,m),(6,.82,.25,34,m2),(5,.55,.35,56,m)]):
        for i in range(n):
            p=petal(L,.36*L+.08,.35,curl,mm); p.rotation_mode='ZXY'; p.rotation_euler=(math.radians(tilt),0,2*math.pi*(i+ring*.5)/n)
    y=M((.98,.80,.35),.5)
    for i in range(26): a=i*2.4; r=.035*math.sqrt(i); ball(.045,(r*math.cos(a),r*math.sin(a),.16-.3*r*r),y,sub=2)
def fruity():
    m=M((.72,.05,.16),.12,Subsurface_Weight=.25,Coat_Weight=1); st=M((.30,.42,.14),.5)
    for x,y,z,r in((-.48,-.1,-.38,.50),(.46,.05,-.30,.52)):
        o=ball(r,(x,y,z),m,(1,1,.94)); tube([(x,y,z+r*.86),(x*.8,y+.05,z+r+.35),(.08,.1,.98)],.026,st)
    l=petal(.85,.24,.3,.1,M((.35,.58,.20),.35)); l.location=(.08,.1,.98); rot(l,-8,20,-70)
def spicy():
    # star anise
    m=noisebump(M((.42,.20,.09),.5),14,.5,(.60,.32,.15)); sd=M((.62,.28,.10),.08,Coat_Weight=1)
    for i in range(8):
        a=2*math.pi*i/8; p=[(0,.10),(.25,-.0),(.62,-.10),(.98,.10),(.62,.15),(.25,.17)]
        o=B.extrude('c',p,.26,.05,0,4); B.smooth(o,60); setm(o,m); o.rotation_euler=(0,0,a); ball(.115,(.56*math.cos(a),.56*math.sin(a),.13),sd,(1,.75,.6)).rotation_euler=(0,0,a)
    ball(.14,(0,0,.1),m)
def aromatic():
    # lavender sprigs
    g=M((.45,.58,.36),.6); v=M((.58,.48,.86),.5,Subsurface_Weight=.2); v2=M((.70,.60,.94),.5)
    for k,(x,lean) in enumerate(((-.34,-15),(.02,2),(.36,17))):
        L=math.radians(lean); d=Vector((math.sin(L),0,math.cos(L))); b=Vector((x*.25,-.06*k,-1.05)); tube([tuple(b),tuple(b+d*1.1),tuple(b+d*2.05)],.024,g)
        for i in range(9):
            c=b+d*(1.02+i*.125); w=.125*(1-.055*i)
            for j in range(6): a=j*math.pi/3+i*.5; ball(.082*(1-.05*i),tuple(c+Vector((w*math.cos(a),w*math.sin(a),0))),v if (i+j)%3 else v2,(1,1,1.35),sub=2)
def green():
    m=M((.20,.50,.20),.32,Subsurface_Weight=.15); 
    for a,L,t in((0,1.35,30),(52,1.1,12),(-52,1.1,12)):
        p=petal(L,.42*L,.22,-.10,m,24); p.location=(0,-.45,-.25); rot(p,t,0,a)
        p=tube([(0,0,.012),(0,L*.5,-.02),(0,L*.95,-.085*L)],.016,M((.50,.72,.36),.4)); p.location=(0,-.45,-.24); rot(p,t,0,a)
def marine():
    m=M((.42,.74,.86),.22,Coat_Weight=.8,Subsurface_Weight=.15); me=bpy.data.meshes.new('s');bm=bmesh.new();g=[];NU,NV=180,36
    for i in range(NU+1):
        u=(i/NU*2-1); a=u*math.radians(78); row=[]
        for j in range(NV+1):
            v=j/NV; rib=math.cos(u*math.pi*9); R_=1.62*v*(1-.10*u*u)*(1+.018*rib*v); z=.62*math.sin(math.pi*min(1,v*.86+.03))*math.cos(u*1.25)+.055*rib*v**.8+.012*math.sin(v*60)*v
            row.append(bm.verts.new((R_*math.sin(a),R_*math.cos(a)-.85,z)))
        g.append(row)
    for a,b in zip(g,g[1:]):
        for j in range(NV): bm.faces.new((a[j],a[j+1],b[j+1],b[j]))
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-4);bm.to_mesh(me);o=bpy.data.objects.new('s',me);bpy.context.collection.objects.link(o);B.smooth(o,80);x=o.modifiers.new('s','SOLIDIFY');x.thickness=.05;setm(o,m)
    n=m.node_tree.nodes;l=m.node_tree.links;tc=n.new('ShaderNodeTexCoord');sp=n.new('ShaderNodeSeparateXYZ');l.new(tc.outputs['Generated'],sp.inputs[0]);r=n.new('ShaderNodeValToRGB')
    r.color_ramp.elements[0].color=M((.95,.97,.98)).node_tree.nodes['Principled BSDF'].inputs[0].default_value;r.color_ramp.elements[1].color=M((.25,.62,.80)).node_tree.nodes['Principled BSDF'].inputs[0].default_value;l.new(sp.outputs['Y'],r.inputs[0]);l.new(r.outputs[0],n['Principled BSDF'].inputs[0])
    w=B.extrude('w',[(-.36,0),(.36,0),(.24,.26),(-.24,.26)],.16,.04,0,4);B.smooth(w,60);setm(w,M((.90,.95,.97),.25,Coat_Weight=.8));w.location=(0,-.96,.02);rot(w,-90,0,0)
    r_=bpy.data.objects.new('r',None);bpy.context.collection.objects.link(r_)
    for q in(o,w): q.parent=r_
    r_.scale=(.68,)*3; rot(r_,42,0,-10); ball(.13,(.72,-.75,-.55),M((.98,.96,.95),.12,Coat_Weight=1))
def fresh():
    # water drops
    m=glassy((.62,.88,.96),1.33,0); pr=[]
    for i in range(41): t=i/40; pr.append((.72*math.sin(math.pi*t)*(math.sin(math.pi*t/2)**1.5 if t<1 else 0),1.05-1.85*t))
    B.smooth(setm(B.lathe('d',pr[::-1]),m),80); ball(.2,(.82,-.3,-.55),m); ball(.12,(-.85,-.2,-.35),m)
def woody():
    # log slices
    def log(r,h,loc,rx,ry,rz):
        root=bpy.data.objects.new('r',None); bpy.context.collection.objects.link(root)
        bark=noisebump(M((.34,.21,.13),.8),7,1,(.46,.30,.19),(1,1,.25),.12); o=B.lathe('l',B.rc(r,0,h,.03)); B.smooth(o,60); setm(o,bark)
        w=M((.80,.58,.36),.5); n=w.node_tree.nodes;l=w.node_tree.links;wv=n.new('ShaderNodeTexWave');wv.wave_type='RINGS';wv.rings_direction='Z';wv.inputs['Scale'].default_value=3.4/r*.8;wv.inputs['Distortion'].default_value=2.2;wv.inputs['Detail Scale'].default_value=1.4;tc=n.new('ShaderNodeTexCoord');l.new(tc.outputs['Object'],wv.inputs[0]);rr=n.new('ShaderNodeValToRGB');rr.color_ramp.elements[0].color=M((.60,.38,.20)).node_tree.nodes['Principled BSDF'].inputs[0].default_value;rr.color_ramp.elements[1].color=M((.86,.66,.43)).node_tree.nodes['Principled BSDF'].inputs[0].default_value;l.new(wv.outputs[0],rr.inputs[0]);l.new(rr.outputs[0],n['Principled BSDF'].inputs[0])
        f=B.lathe('f',B.rc(r*.94,h-.01,h+.012,.008)); setm(f,w); f.parent=o.parent=root; root.location=loc; rot(root,rx,ry,rz)
    log(.62,.5,(-.28,.25,-.62),14,-8,0); log(.5,1.15,(.30,-.10,-.35),64,12,24)
def amber():
    m=glassy((.98,.58,.12),1.5,.03); ball(.86,(-.12,.05,-.08),m,(1,.85,.92),.42,1.3,6,3); ball(.34,(.78,-.35,-.5),m,(1,.9,.8),.4,1.6,5,8)
    for i in range(7): ball(.03+.02*R.random(),(-.12+R.uniform(-.4,.4),R.uniform(-.2,.2),R.uniform(-.4,.35)),M((1,.9,.6),0,Transmission_Weight=1,IOR=1.0),sub=2)
def gourmand():
    # vanilla: pods and blossom
    pod=noisebump(M((.20,.11,.07),.35),9,.6,(.30,.17,.10),(6,1,1))
    for k,(dx,b) in enumerate(((-.16,.25),(.10,-.2),(.32,.18))): tube([(-.95+dx,-.35,-.62),(-.4+dx+b*.6,-.30-.03*k,-.1),(.25+dx,-.28,.5),(.62+dx*.6,-.25,1.0)],.066,pod,[.55,1.05,1,.4])
    m=M((1,.96,.84),.5,Subsurface_Weight=.25)
    root=bpy.data.objects.new('r',None); bpy.context.collection.objects.link(root)
    for i in range(6):
        p=petal(.74 if i%2 else .66,.23,.35,.12,m); p.rotation_mode='ZXY'; p.rotation_euler=(math.radians(18),0,2*math.pi*i/6); p.parent=root
    o=ball(.15,(0,0,.14),M((.98,.80,.38),.5),(1,1,1.2)); o.parent=root; root.location=(.02,-.62,-.12); rot(root,48,0,8)
def musk():
    m=M((.93,.90,.93),.95,Subsurface_Weight=.6,Sheen_Weight=.6)
    for x,y,z,r in((-.5,0,-.25,.5),(.48,.05,-.22,.52),(0,-.15,-.3,.55),(-.12,.1,.22,.52),(.36,.1,.2,.36),(-.86,0,-.42,.28),(.9,0,-.42,.28)): ball(r,(x,y,z),noisebump(M((.93,.90,.93),.95,Subsurface_Weight=.4,Sheen_Weight=.5),5,.35),(1,1,.95),.10,2.2,5,int(x*10))
def leather():
    # a rolled hide with stitching
    m=noisebump(M((.45,.25,.14),.42),26,.35,(.52,.30,.17),dist=.03); p=[];n=60
    for i in range(n+1): a=2*math.pi*2.15*i/n; r=.70-.42*i/n; p.append((r*math.cos(a),r*math.sin(a)))
    p=[(1.15,-.70),(.6,-.72),(.2,-.71)]+[(q[0]*1,q[1]) for q in [(.70*math.cos(math.radians(-90-t)),.70*math.sin(math.radians(-90-t))) for t in range(0,90,6)]]+[((.70-.44*(t/560))*math.cos(math.radians(-180-t)),(.70-.44*(t/560))*math.sin(math.radians(-180-t))) for t in range(0,560,10)]
    me=bpy.data.meshes.new('h');bm=bmesh.new();A=[bm.verts.new((x,-.75,z)) for x,z in p];C=[bm.verts.new((x,.75,z)) for x,z in p]
    for i in range(len(p)-1): bm.faces.new((A[i],A[i+1],C[i+1],C[i]))
    bm.to_mesh(me);o=bpy.data.objects.new('h',me);bpy.context.collection.objects.link(o);B.smooth(o,80);s=o.modifiers.new('s','SOLIDIFY');s.thickness=.075;b=o.modifiers.new('b','BEVEL');b.width=.015;b.segments=2;setm(o,m); rot(o,0,0,24)
    root=bpy.data.objects.new('r',None);bpy.context.collection.objects.link(root);rot(root,0,0,24);t=M((.95,.84,.62),.6)
    for i in range(11):
        c=tube([(1.06,-.66+i*.128,-.655),(1.06,-.66+i*.128+.07,-.655)],.014,t); c.parent=root
if __name__=='__main__':
    sm=int(sys.argv[1]); out=sys.argv[2]; os.makedirs(out,exist_ok=True)
    for n in (sys.argv[3:] or 'citrus floral fruity spicy aromatic green marine fresh woody amber gourmand musk leather'.split()):
        t=time.time(); go(sm)
        if n in('amber','fresh'):
            sc=bpy.context.scene; sc.cycles.film_transparent_glass=False; q=sc.world.node_tree.nodes['Map Range']; q.inputs[4].default_value=1.0; q.inputs[3].default_value=.25; q.inputs[1].default_value=-.8; q.inputs[2].default_value=.6
        globals()[n](); bpy.context.scene.render.filepath=f'{out}/{n}.png'; bpy.ops.render.render(write_still=True); print('DONE',n,round(time.time()-t,1),flush=True)
