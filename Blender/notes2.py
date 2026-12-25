import bpy, math, sys, random, bmesh, time, os
import notes as N, bottle as B
from notes import M,ball,petal,tube,noisebump,rot,setm,glassy
from mathutils import Vector
def empty(): r=bpy.data.objects.new('r',None); bpy.context.collection.objects.link(r); return r
class grp:
    """Parent everything made inside to one empty."""
    def __init__(s,loc=(0,0,0),r=(0,0,0),k=1): s.a=(loc,r,k)
    def __enter__(s): s.b=set(bpy.data.objects); return s
    def __exit__(s,*_):
        e=empty()
        for o in list(bpy.data.objects):
            if o not in s.b and o is not e and o.parent is None: o.parent=e
        e.location=s.a[0]; rot(e,*s.a[1]); e.scale=(s.a[2],)*3; s.e=e
R=random.Random(7)
def clear():
    g=B.mat('g',Base_Color=(1,1,1,1),Roughness=0,IOR=1.35,Transmission_Weight=1);n=g.node_tree.nodes;l=g.node_tree.links;lp=n.new('ShaderNodeLightPath');tr=n.new('ShaderNodeBsdfTransparent');mx=n.new('ShaderNodeMixShader');ad=n.new('ShaderNodeMath');ad.operation='MAXIMUM'
    l.new(lp.outputs['Is Shadow Ray'],ad.inputs[0]);l.new(lp.outputs['Is Diffuse Ray'],ad.inputs[1]);l.new(ad.outputs[0],mx.inputs[0]);l.new(n['Principled BSDF'].outputs[0],mx.inputs[1]);l.new(tr.outputs[0],mx.inputs[2]);l.new(mx.outputs[0],n['Material Output'].inputs[0]);return g
SKIN=lambda c,**k: M(c,.4,Subsurface_Weight=.25,**k)
LEAF=(.22,.50,.20)
def leaf(L,W,c=LEAF,loc=(0,0,0),r=(0,0,0),cup=.25,curl=-.12,vein=True,rough=.35):
    with grp(loc,r):
        petal(L,W,cup,curl,M(c,rough),18)
        if vein: tube([(0,0,.014),(0,L*.5,.014+curl*.25*L),(0,L*.95,.014+curl*.9*L)],.012,M(tuple(min(1,x*1.35+.08) for x in c),.4))
def stemlet(a,b,r=.022,c=(.32,.48,.2)): tube([a,((a[0]+b[0])/2+.04,(a[1]+b[1])/2,(a[2]+b[2])/2),b],r,M(c,.5))
# ---------- citrus
def citrusf(rind,flesh,flesh2,whole=(1,1,1),tip=0,bump=.25,pith=(1,.95,.82)):
    rm=noisebump(M(rind,.36),36,bump,dist=.02)
    with grp((-.24,-.25,-.12),(38,-14,0),.80):
        o=ball(1,(0,0,0),rm,sub=6); bm=bmesh.new(); bm.from_mesh(o.data); bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,0),plane_no=(0,0,1),clear_outer=True); bm.to_mesh(o.data); bm.free()
        setm(B.lathe('p',[(0,-.02),(.985,-.02),(.99,0),(.97,.02),(0,.02)]),M(pith,.6))
        fm=noisebump(M(flesh,.18,Transmission_Weight=.3),16,.5,flesh2,dist=.04)
        for i in range(10):
            a0=2*math.pi*i/10+.035;a1=2*math.pi*(i+1)/10-.035;am=(a0+a1)/2
            p=[(.09*math.cos(am),.09*math.sin(am))]+[(.88*math.cos(a0+(a1-a0)*t/8),.88*math.sin(a0+(a1-a0)*t/8)) for t in range(9)]
            e=B.extrude('s',p,.10,.035,0,4);e.rotation_euler=(math.pi/2,0,0);e.location=(0,0,.03);B.smooth(e,60);setm(e,fm)
    with grp((.62,.55,.12),(0,20 if tip else 0,20)):
        o=ball(.56,(0,0,0),rm,whole,sub=6)
        if tip: ball(.14,(0,0,.56*whole[2]),rm,(1,1,1.1))
        else: ball(.05,(0,0,.55*whole[2]),M((.35,.45,.18),.6),(1,1,.5))
bergamot=lambda: citrusf((.74,.78,.18),(.86,.90,.45),(.94,.95,.62),(1,1,1.08))
grapefruit=lambda: citrusf((.98,.66,.30),(.93,.30,.28),(.98,.50,.42))
lemon=lambda: citrusf((.98,.83,.14),(.97,.90,.42),(1,.96,.68),(.86,.86,1.12),1)
lime=lambda: citrusf((.36,.62,.12),(.66,.82,.32),(.80,.92,.52),(.94,.94,1.06),1)
yuzu=lambda: citrusf((.96,.72,.10),(.97,.84,.40),(1,.93,.62),(1.05,1.05,.86),0,.9)
# ---------- flowers
def bloom(layers,cc=(.98,.80,.35),cn=20,cr=.04,cz=.12,loc=(0,0,0),r=(0,0,0),k=1,cup=.35):
    with grp(loc,r,k):
        for i,(n,L,W,curl,tilt,col) in enumerate(layers):
            m=M(col,.48,Subsurface_Weight=.3)
            for j in range(n):
                p=petal(L,W,cup,curl,m); p.rotation_mode='ZXY'; p.rotation_euler=(math.radians(tilt+R.uniform(-3,3)),0,2*math.pi*(j+i*.5)/n)
        y=M(cc,.5)
        for i in range(cn): a=i*2.4;q=cr*.8*math.sqrt(i); ball(cr,(q*math.cos(a),q*math.sin(a),cz),y,sub=2)
def rosef(c1,c2,c3):
    with grp((0,0,-.25),(10,0,0),1.1):
        T=[(5,.92,.50,-.12,18,c1),(5,.86,.48,-.02,36,c1),(5,.76,.44,.10,52,c2),(4,.64,.40,.22,66,c2),(4,.50,.32,.30,76,c3),(3,.38,.24,.35,83,c3)]
        bloom(T,cn=0,cup=.75)
        for a in(0,120,240): leaf(.62,.17,loc=(0,0,-.06),r=(-4,0,a+30))
rose=lambda: rosef((.78,.10,.18),(.70,.07,.15),(.55,.04,.11))
turkishrose=lambda: rosef((.97,.62,.70),(.95,.50,.61),(.90,.38,.52))
def peony():
    bloom([(8,1.05,.42,.02,12,(.98,.72,.80)),(8,.95,.38,.12,28,(.97,.64,.74)),(9,.82,.32,.2,44,(.96,.56,.68)),(9,.66,.26,.3,58,(.95,.50,.63)),(8,.50,.2,.35,70,(.93,.45,.58)),(6,.36,.15,.3,80,(.92,.42,.55))],cn=0,cup=.6)
def carnation():
    for i,(n,L,t) in enumerate([(9,1.0,12),(9,.92,28),(8,.80,44),(7,.64,60),(6,.46,76)]):
        for j in range(n):
            me=bpy.data.meshes.new('p');bm=bmesh.new();g=[]
            for a in range(11):
                v=a/10;row=[]
                for b in range(15):
                    u=b/7-1;w=.05+.40*v**1.1; row.append(bm.verts.new((u*w,v*L*(1-.14*u*u*v+.025*math.cos(b*2.1)*v),.055*v*v*math.sin(b*1.25+j)+.12*u*u*v)))
                g.append(row)
            for x,y in zip(g,g[1:]):
                for b in range(14): bm.faces.new((x[b],x[b+1],y[b+1],y[b]))
            bm.to_mesh(me);o=bpy.data.objects.new('p',me);bpy.context.collection.objects.link(o);B.smooth(o,80);s=o.modifiers.new('s','SOLIDIFY');s.thickness=.012
            setm(o,M((.88-.04*i,.16,.24),.5,Subsurface_Weight=.2));o.rotation_mode='ZXY';o.rotation_euler=(math.radians(t),0,2*math.pi*(j+i*.5)/n)
def iris():
    v=(.42,.30,.78);v2=(.58,.46,.90)
    with grp((0,0,-.05),(8,0,18),1.05):
        for a in(0,120,240):
            p=petal(1.05,.40,.25,-.45,M(v,.45,Subsurface_Weight=.25));p.rotation_mode='ZXY';p.rotation_euler=(math.radians(14),0,math.radians(a))
            t=tube([(0,.10,.08),(0,.35,.15),(0,.62,.10)],.05,M((.98,.80,.25),.7),[.5,1,.4]);t.rotation_euler=(0,0,math.radians(a))
            p=petal(.98,.36,-.5,.12,M(v2,.45,Subsurface_Weight=.25));p.rotation_mode='ZXY';p.rotation_euler=(math.radians(72),0,math.radians(a+60))
def star5(c,cc,n=5,L=.62,W=.19,loc=(0,0,0),r=(0,0,0),k=1,tilt=12,cn=8,curl=-.05):
    bloom([(n,L,W,curl,tilt,c)],cc,cn,.035,.08,loc,r,k,.3)
def jasmine():
    leaf(.85,.24,loc=(-.1,.2,-.35),r=(6,0,65));leaf(.85,.24,loc=(.1,.2,-.35),r=(6,0,-60));leaf(.75,.22,loc=(0,-.1,-.45),r=(2,0,180))
    for l,r,k in(((-.42,-.2,.02),(24,-10,10),.92),((.44,-.15,.05),(26,14,40),.92),((.02,.10,.42),(22,0,0),.95)): star5((1,.98,.95),(.97,.90,.62),6,.62,.16,l,r,k,8,5)
def orangeblossom():
    leaf(1.1,.33,loc=(0,.2,-.3),r=(8,0,62));leaf(1.1,.33,loc=(0,.2,-.3),r=(8,0,-62))
    star5((1,.985,.95),(.98,.78,.22),5,.80,.25,(0,-.1,.05),(24,0,0),1,20,22,.05); ball(.17,(.80,-.35,.10),SKIN((1,.98,.92)),(1,1,1.35));ball(.14,(-.78,-.4,0),SKIN((1,.98,.92)),(1,1,1.35))
def neroli():
    for l,r,k in(((-.38,-.1,.1),(28,-16,0),.95),((.42,0,.28),(28,18,30),.85)): star5((1,.985,.95),(.98,.78,.22),5,.78,.24,l,r,k,18,20,.05)
    leaf(.9,.27,loc=(.1,.1,-.4),r=(4,0,-75));leaf(.9,.27,loc=(-.1,-.2,-.45),r=(0,0,150))
def magnolia():
    bloom([(6,1.10,.42,.22,22,(.99,.93,.94)),(5,.95,.38,.3,46,(1,.96,.95)),(3,.72,.30,.3,66,(1,.97,.96))],(.80,.66,.32),24,.05,.18,cup=.55)
def geranium():
    for i in range(11):
        a=i*2.4;q=.27*math.sqrt(i); h=.45-.55*q*q; star5((.95,.42,.60),(.75,.2,.38),5,.34,.13,(q*math.cos(a),q*math.sin(a),h),(20+q*20*math.sin(-a),q*45*math.cos(a),i*40),1,8,3)
    leaf(.9,.42,loc=(.1,0,-.35),r=(-5,0,-110));leaf(.9,.42,loc=(-.1,0,-.35),r=(-5,0,110));leaf(.8,.4,loc=(0,-.2,-.4),r=(-8,0,180))
def trumpet(c,c2,loc,r,k=1,L=.8,n=6):
    with grp(loc,r,k):
        o=B.lathe('t',[(.035,0),(.06,L*.4),(.11,L*.75),(.20,L)]);B.smooth(o,80);s=o.modifiers.new('s','SOLIDIFY');s.thickness=.015;setm(o,SKIN(c2))
        for j in range(n):
            p=petal(.40,.16,.3,-.12,SKIN(c));p.location=(.15*math.cos(math.pi/2+2*math.pi*j/n),.15*math.sin(math.pi/2+2*math.pi*j/n),L*.96);p.rotation_mode='ZXY';p.rotation_euler=(math.radians(28),0,2*math.pi*j/n)
        for j in range(3): tube([(0,0,L*.5),(.03*j-.03,.02,L+.16)],.012,M((.95,.80,.3),.5))
def freesia():
    tube([(-.95,.2,-.75),(-.3,.1,-.1),(.4,0,.12),(1.0,-.1,.05)],.03,M((.35,.52,.22),.5))
    C=[(.99,.80,.30),(.98,.72,.35),(.97,.64,.42)]
    for i,(x,z,k) in enumerate(((-.35,-.08,1.0),(.05,.05,.92),(.42,.12,.80))): trumpet(C[i],C[i],(x,0,z),(18,-14+i*16,i*25),k)
    for i,x in enumerate((.70,.86,.99)): ball(.10-.018*i,(x,-.05,.20-.02*i),SKIN((.80,.80,.35)),(1,1,1.9)).rotation_euler=(0,.35,0)
def honeysuckle():
    for i,(a,c) in enumerate(((-62,(1,.90,.62)),(-22,(.99,.80,.42)),(20,(1,.92,.68)),(60,(.98,.76,.38)))): trumpet(c,c,(0,-.05*i,-.62),(16,a,0),1.0,1.05,5)
    leaf(.8,.28,loc=(0,-.1,-.62),r=(0,0,120));leaf(.8,.28,loc=(0,-.1,-.62),r=(0,0,-120))
def lilyvalley():
    for a,l in((-1,-.12),(1,.12)): leaf(1.7,.36,(.24,.52,.24),(l,.35,-.95),(66,0,-20*a),.45,-.1)
    P=[(0,-.2,-.95),(.02,-.25,.0),(.12,-.3,.75),(.50,-.35,.98)];tube(P,.026,M((.40,.60,.28),.5));w=SKIN((1,.99,.95))
    for i in range(7):
        t=i/6;x=.02+.50*t**2.2;z=-.05+1.02*t**.75;s=(-1 if i%2 else 1) if i<6 else 1;k=1-.06*i
        with grp((x+s*.24*k,-.32,z-.16),(0,0,0),k):
            o=B.lathe('b',[(0,.16),(.07,.15),(.125,.08),(.13,0),(.105,-.05),(.15,-.10)]);B.smooth(o,80);q=o.modifiers.new('s','SOLIDIFY');q.thickness=.014;setm(o,w)
        tube([(x,-.28,z),(x+s*.13,-.32,z+.06),(x+s*.24*k,-.32,z)],.012,M((.40,.60,.28),.5))
def tuberose():
    tube([(0,.1,-1.05),(0,.05,0),(0,0,.95)],.045,M((.40,.55,.26),.5))
    for i in range(9):
        a=i*2.4;z=-.62+.155*i;k=.92-.05*i; star5((1,.97,.93),(.96,.88,.6),6,.42,.13,(.30*math.cos(a)*k,.30*math.sin(a)*k-.1,z),(35+18*math.sin(-a),30*math.cos(a),0),k,14,3)
    for i in range(5): a=i*1.26;ball(.075,(.08*math.cos(a),.08*math.sin(a),.92),SKIN((.93,.94,.80)),(1,1,1.7))
def violet():
    v=(.42,.22,.72)
    with grp((0,0,.05),(48,0,0),1.05):
        for a,L,W in((0,.72,.30),(65,.78,.31),(-65,.78,.31),(140,.78,.33),(-140,.78,.33)): p=petal(L,W,.15,-.03,M(v if abs(a)<100 else (.50,.30,.80),.5,Subsurface_Weight=.2));p.rotation_mode='ZXY';p.rotation_euler=(math.radians(8),0,math.radians(a+180))
        ball(.10,(0,0,.08),M((.99,.80,.2),.5),(1,1,.8))
        for a in(-26,0,26): tube([(0,-.08,.06),(math.sin(math.radians(a))*.35,-.38,.07)],.009,M((.20,.08,.40),.6))
    leaf(.85,.42,loc=(.1,.3,-.5),r=(0,0,-85));leaf(.85,.42,loc=(-.1,.3,-.5),r=(0,0,85))
def ylang():
    c=(.95,.86,.28)
    for i in range(6): 
        a=60*i+10;p=petal(1.25,.17,.3,-.34 if i%2 else -.22,M(c if i%2 else (.90,.84,.34),.5,Subsurface_Weight=.25),24);p.rotation_mode='ZXY';p.rotation_euler=(math.radians(16 if i%2 else 30),0,math.radians(a))
    ball(.13,(0,0,.08),M((.62,.70,.25),.5))
def saffron():
    v=(.60,.42,.82)
    with grp((0,0,-.42),(0,0,0),.86):
        for i in range(6): p=petal(1.15,.34,.5,.14,M(v if i%2 else (.68,.52,.88),.45,Subsurface_Weight=.25));p.rotation_mode='ZXY';p.rotation_euler=(math.radians(52 if i%2 else 40),0,math.radians(60*i))
        for i,a in enumerate((20,140,260)): x,y=math.cos(math.radians(a)),math.sin(math.radians(a)); tube([(0,0,.1),(.12*x,.12*y,.7),(.42*x,.42*y-.05,1.12)],.035,M((.86,.16,.06),.45),[.5,.8,1.4])
        for a in(80,200,320): x,y=math.cos(math.radians(a)),math.sin(math.radians(a)); tube([(0,0,.1),(.12*x,.12*y,.72)],.035,M((.98,.76,.15),.5))
# ---------- herbs & leaves
def sprig(n,L,W,c,up=28,step=.19,z0=-.75,stem=(.42,.50,.30),taper=.05,cup=.25,tilt=(0,8,0),rough=.45,spin=90,curl=-.1,vein=True):
    with grp((0,0,0),tilt):
        tube([(0,0,-1.15),(.03,0,0),(0,0,z0+step*n+.1)],.028,M(stem,.6),[1,.9,.4])
        for i in range(n):
            k=1-taper*i
            for s in(0,180): leaf(L*k,W*k,c,(0,0,z0+step*i),(up+i*2,0,i*spin+s+25),cup,curl,vein,rough)
mint=lambda: sprig(6,.72,.30,(.20,.55,.28),20,.23,taper=.10)
rosemary=lambda: [sprig(17,.42,.035,(.30,.45,.32),42,.095,-.8,(.45,.36,.26),.02,.1,t,.6,75,0,False) for t in((0,-16,0),(0,14,0))]
sage=lambda: sprig(4,.88,.26,(.52,.62,.50),30,.30,taper=.13,rough=.8)
thyme=lambda: [sprig(11,.20,.075,(.36,.52,.32),25,.15,-.8,(.50,.36,.28),.03,.1,t,.6,90,0,False) for t in((0,-26,0),(0,0,0),(0,24,0))]
def artemisia():
    c=(.58,.68,.60)
    for t in(-20,18):
        with grp((0,0,0),(0,t,0)):
            tube([(0,0,-1.1),(0,0,.95)],.024,M(c,.7))
            for i in range(9):
                for s in(0,180):
                    with grp((0,0,-.75+.19*i),(32,0,i*85+s),1-.055*i):
                        for q,L in((0,.55),(-38,.40),(38,.40),(-70,.26),(70,.26)): leaf(L,.045,c,(0,.12 if q else 0,0),(0,0,q),.1,-.05,False,.8)
def clarysage():
    sprig(3,.62,.24,(.45,.58,.42),18,.22,-.95,taper=.05,rough=.8)
    for i in range(8):
        for s in range(3): a=i*.9+s*2.09;k=1-.07*i; x,y=.20*k*math.cos(a),.20*k*math.sin(a); p=petal(.34*k,.15*k,.6,.2,SKIN((.80,.58,.82) if s%2 else (.88,.70,.88)));p.location=(x*.4,y*.4,-.22+.155*i);p.rotation_mode='ZXY';p.rotation_euler=(math.radians(30),0,a-math.pi/2)
def petitgrain(): sprig(4,.92,.30,(.24,.54,.18),24,.36,-.8,(.42,.34,.2),.08,rough=.22); [ball(.12,(x,-.25,z),noisebump(M((.45,.66,.16),.4),30,.3)) for x,z in((.18,-.35),(-.16,.0),(.12,.35))]
def patchouli(): sprig(4,.92,.40,(.36,.42,.22),18,.33,-.75,(.42,.28,.22),.10,rough=.7)
def bigleaf(c,L=2.0,W=.62,hue=.2):
    with grp((-.55,-.55,-.35),(24,0,-42)):
        m=noisebump(M(c,.5),5,.3,tuple(x*(1+hue) for x in c)); petal(L,W,.18,-.10,m,30); v=M(tuple(min(1,x*1.4+.06) for x in c),.5); z=lambda t:.02-.10*t*t*L
        tube([(0,-.25,.02),(0,L*.5,z(.5)),(0,L*.97,z(.97))],.024,v,[1.3,1,.3])
        for i in range(1,8):
            t=i/8.5;w=W*math.sin(math.pi*min(1,t*.93+.04))**.7*.82
            for s in(-1,1): tube([(0,L*t,z(t)+.004),(s*w*.55,L*(t+.05),z(t)+.05*w),(s*w,L*(t+.11),z(t)+.15*w)],.009,v)
tobaccoleaf=lambda: bigleaf((.56,.36,.16))
def tobacco():
    for i,a in enumerate((-34,-12,10,32)):
        with grp((0,.06*i,-.95),(74,0,0)):
            m=noisebump(M(((.44,.26,.12),(.52,.32,.15),(.40,.23,.10),(.55,.35,.17))[i],.55),6,.5); p=petal(1.95,.36,.5,.05,m,26);p.rotation_euler=(0,0,math.radians(-a))
    o=B.lathe('b',[(.0,-.10),(.17,-.10),(.18,0),(.17,.10),(0,.10)]);o.location=(0,-.05,-.72);setm(o,noisebump(M((.80,.68,.46),.8),20,.6,stretch=(1,1,6)))
def violetleaf():
    for l,r,k in(((-.35,.1,-.35),(18,0,38),1.0),((.35,-.1,-.35),(18,0,-34),1.05),((0,.2,.05),(30,0,2),.95)):
        with grp(l,r,k):
            me=bpy.data.meshes.new('h');bm=bmesh.new();g=[]
            for i in range(25):
                a=2*math.pi*i/24;h=.62*(1-math.sin(a))*(.62+.0*math.sin(a))+.18; x=.55*math.sin(a)**3*1.15;y=.44*(1.15*math.cos(a)-.38*math.cos(2*a)-.13*math.cos(3*a)); g.append((x,-y))
            c=bm.verts.new((0,.12,.0));V=[bm.verts.new((x,y,.16*(x*x+y*y))) for x,y in g[:-1]]
            for i in range(24): bm.faces.new((c,V[i],V[(i+1)%24]))
            bmesh.ops.subdivide_edges(bm,edges=bm.edges[:],cuts=2,use_grid_fill=True);bm.to_mesh(me);o=bpy.data.objects.new('h',me);bpy.context.collection.objects.link(o);B.smooth(o,80);s=o.modifiers.new('s','SOLIDIFY');s.thickness=.02;setm(o,M((.20,.48,.22),.35)); bmesh.ops
            for q in(-50,-25,0,25,50): tube([(0,-.30,.04),(math.sin(math.radians(q))*.42,-.30+math.cos(math.radians(q))*.62,.10)],.010,M((.42,.66,.36),.4))
            o.rotation_euler=(0,0,math.pi)
def bamboo():
    g=M((.42,.66,.26),.3);d=M((.30,.50,.18),.4)
    for x,y,h,r in((-.38,.15,2.0,.17),(.02,-.05,2.25,.20),(.42,.1,1.75,.16)):
        n=4;s=h/n
        for i in range(n): o=B.lathe('b',B.rc(r,0,s-.03,.05));B.smooth(o,60);o.location=(x,y,-1.1+i*s);setm(o,g);o=B.lathe('b',B.rc(r*1.06,0,.045,.015));o.location=(x,y,-1.1+i*s-.03);setm(o,d)
    for l,r in(((.55,-.05,.15),(25,0,-60)),((.55,-.05,.15),(35,0,-100)),((-.5,0,-.1),(25,0,65)),((-.5,0,-.1),(40,0,100))): leaf(.72,.11,(.30,.60,.22),l,r)
def oakmoss():
    ball(.75,(0,0,-.25),noisebump(M((.42,.50,.30),.95),8,1,(.56,.62,.40)),(1.1,.9,.6),.4,2.4)
    m=[M(c,.9) for c in((.56,.64,.42),(.66,.72,.50),(.46,.55,.34))]
    for i in range(70):
        a=i*2.4;q=.09*math.sqrt(i);b=Vector((q*math.cos(a)*1.05,q*math.sin(a)*.85,.12-.45*q*q)); d=Vector((b.x*.5+R.uniform(-.1,.1),b.y*.4+R.uniform(-.1,.1),.30+R.uniform(0,.15)))
        tube([tuple(b),tuple(b+d*.6),tuple(b+d+Vector((R.uniform(-.1,.1),0,0)))],.028,m[i%3],[1.2,1,.7]); e=b+d*.7; tube([tuple(e),tuple(e+Vector((R.uniform(-.16,.16),R.uniform(-.1,.1),.14)))],.02,m[i%3])
# ---------- woods
def logs(bark,bark2,cut,cut2,big=.62):
    def log(r,h,loc,rx,ry,rz):
        with grp(loc,(rx,ry,rz)):
            o=B.lathe('l',B.rc(r,0,h,.03));B.smooth(o,60);setm(o,noisebump(M(bark,.8),7,1,bark2,(1,1,.25),.12))
            w=M(cut,.5);n=w.node_tree.nodes;l=w.node_tree.links;wv=n.new('ShaderNodeTexWave');wv.wave_type='RINGS';wv.rings_direction='Z';wv.inputs['Scale'].default_value=2.7/r;wv.inputs['Distortion'].default_value=2.2;tc=n.new('ShaderNodeTexCoord');l.new(tc.outputs['Object'],wv.inputs[0]);rr=n.new('ShaderNodeValToRGB')
            for e,c in zip(rr.color_ramp.elements,(cut2,cut)): e.color=M(c).node_tree.nodes['Principled BSDF'].inputs[0].default_value
            l.new(wv.outputs[0],rr.inputs[0]);l.new(rr.outputs[0],n['Principled BSDF'].inputs[0]);f=B.lathe('f',B.rc(r*.94,h-.01,h+.012,.008));setm(f,w)
    log(big,.42,(-.34,.25,-.62),14,-8,0);log(.45,1.05,(.22,-.10,-.35),64,12,24)
cedar=lambda: logs((.45,.24,.16),(.58,.34,.24),(.86,.52,.36),(.68,.34,.22))
guaiac=lambda: logs((.30,.27,.18),(.40,.37,.25),(.55,.52,.32),(.34,.33,.20))
birch=lambda: logs((.90,.88,.84),(.20,.18,.17),(.93,.82,.64),(.82,.68,.48))
def sticks(c,c2,n=7,chips=False):
    m=noisebump(M(c,.55),4,.5,c2,(12,1.2,12),.05)
    P=[(-.42,-.62),(-.14,-.62),(.14,-.62),(.42,-.62),(-.28,-.36),(0,-.36),(.28,-.36)][:n]
    with grp((0,0,.28),(0,0,34)):
        for i,(x,z) in enumerate(P): o=B.extrude('s',B.rrect(.25,.23,.03,3),1.75+R.uniform(-.2,.2),.012,z-.1,2);o.location=(x,R.uniform(-.08,.08),0);B.smooth(o,40);setm(o,m)
        o=tube([(-.62,-.1,-.75),(-.62,-.1,-.45),(-.35,-.1,-.12),(.35,-.1,-.12),(.62,-.1,-.45),(.62,-.1,-.75)],.035,M((.85,.75,.55),.8))
sandalwood=lambda: sticks((.88,.70,.50),(.80,.58,.38))
def oud():
    for i,(x,y,z,k,r) in enumerate(((-.45,.1,-.4,1,(10,20,30)),(.45,.0,-.42,.95,(-8,-14,-40)),(0,-.35,-.45,.85,(6,4,80)),(-.05,.1,.05,.95,(14,-22,10)),(.35,.15,.30,.6,(30,30,60)))):
        o=ball(.62*k,(x,y,z),noisebump(M((.16,.09,.06),.32),5,1,(.46,.28,.16),(1,5,1.2),.12),(1.15,.55,.42),.55,1.8,5,i+2);rot(o,*r)
def cypress():
    for x,y,k in((-.42,.2,.85),(.40,.25,.75),(0,-.1,1)):
        with grp((x,y,-1.0),(0,0,0),k):
            t=B.lathe('t',B.rc(.07,0,.25,.01));setm(t,M((.38,.25,.16),.8)); g=M((.16,.36,.22),.8);g2=M((.24,.46,.28),.8)
            for i in range(190): u=i/190;a=i*2.4;r=.36*math.sin(math.pi*min(1,.10+u*.93))**.75*(1-u*.45);ball(.10*(1-.45*u),(r*math.cos(a),r*math.sin(a),.22+1.75*u),g if i%3 else g2,(1,1,1.7),sub=2)
def cone(c,c2,n,rz,rr,s,loc=(0,0,0),r=(0,0,0),k=1,tipc=None):
    with grp(loc,r,k):
        m=M(c,.65);m2=M(c2,.6)
        for i in range(n):
            u=(i+.5)/n;a=i*2.39996;q=rr*math.sin(math.pi*(.08+.88*u))**.7*(1-.25*u);z=-rz+2*rz*u
            o=ball(s*(1-.35*u),(q*math.cos(a),q*math.sin(a),z),m if i%2 else m2,(1,.62,.42),sub=3);o.rotation_mode='ZYX';o.rotation_euler=(0,math.radians(-38+40*u),a)
def pine():
    for i in range(34): a=-1.2+2.4*i/33; tube([(-.1,.35,-.1),(-.1+1.15*math.sin(a),.35+R.uniform(-.15,.15),-.1+1.15*math.cos(a))],.014,M((.20,.44,.24),.5))
    cone((.44,.27,.15),(.56,.36,.20),90,.72,.46,.21,(0,-.2,-.25),(12,10,0),1.05)
def vetiver():
    m=[M(c,.8) for c in((.72,.56,.36),(.62,.46,.28),(.80,.65,.44))]
    for i in range(80):
        a=i*2.4;q=.022*math.sqrt(i);x,y=q*math.cos(a),q*math.sin(a);s=3.2+R.uniform(-.8,.8);L=1.3+R.uniform(-.2,.2)
        tube([(x,y,.35),(x*s*.9+R.uniform(-.08,.08),y*s,-.1),(x*s*1.5+R.uniform(-.2,.2),y*s,-.5),(x*s*1.4+R.uniform(-.25,.25),y*s,.35-L)],.014,m[i%3],[1,1,.8,.3])
    for i in range(26): a=i*2.4;q=.03*math.sqrt(i); tube([(q*math.cos(a),q*math.sin(a),.32),(q*2*math.cos(a),q*2*math.sin(a),.7),(q*4.5*math.cos(a),q*4*math.sin(a),1.12)],.022,M((.45,.62,.30),.5),[1.2,1,.2])
    o=B.lathe('b',[(0,-.07),(.20,-.07),(.22,0),(.20,.07),(0,.07)]);o.location=(0,0,.32);setm(o,noisebump(M((.85,.74,.52),.8),20,.6))
def papyrus():
    for x,y,h,t in((-.45,.15,.45,-10),(.05,-.05,.85,2),(.50,.1,.30,12)):
        with grp((x*.4,y,-1.1),(0,t,0)):
            H=h+1.1;tube([(0,0,0),(0,0,H)],.035,M((.42,.60,.28),.5))
            for i in range(60): a=i*2.4;e=math.radians(8+72*(i/60)**.7);d=(math.cos(a)*math.sin(e),math.sin(a)*math.sin(e),math.cos(e)); tube([(0,0,H),(d[0]*.3,d[1]*.3,H+d[2]*.34),(d[0]*.62,d[1]*.62,H+d[2]*.48)],.010,M((.50,.70,.32) if i%2 else (.60,.76,.40),.5))
# ---------- resins & stones
def lumps(mt,L):
    for i,(x,y,z,r,s) in enumerate(L): ball(r,(x,y,z),mt(i) if callable(mt) else mt,(1,.9,.88),.45,1.5,5,s)
PILE=[(-.52,.05,-.35,.50,3),(.50,.05,-.38,.48,9),(0,-.40,-.42,.42,14),(-.02,.08,.22,.46,21),(.86,-.35,-.62,.22,5),(-.80,-.42,-.62,.20,8)]
benzoin=lambda: lumps(lambda i: noisebump(M((.66,.40,.24),.45),3,.5,(.92,.80,.62)),PILE)
olibanum=lambda: lumps(lambda i: M((.97,.90,.66),.28,Transmission_Weight=.45,Subsurface_Weight=.4),PILE)
myrrh=lambda: lumps(lambda i: M((.62,.24,.10),.25,Transmission_Weight=.35,Subsurface_Weight=.2),PILE)
def labdanum():
    m=M((.13,.06,.035),.08,Coat_Weight=1); ball(.80,(0,0,-.2),m,(1.05,.95,.66),.35,1.4,6,4); ball(.30,(.80,-.4,-.55),m,(1,.9,.7),.3,1.4,5,6)
    star5((1,.97,.95),(.98,.78,.2),5,.46,.22,(-.05,-.30,.38),(26,0,15),1.1,10,18,-.03)
def ambergris(): m=lambda: noisebump(M((.72,.70,.67),.85),3.2,.9,(.40,.38,.37)); ball(.88,(-.1,.1,-.05),m(),(1.05,.85,.80),.38,1.2,6,11); ball(.30,(.80,-.35,-.52),m(),(1,.9,.8),.4,1.5,5,2)
def seasalt():
    m=M((.93,.96,.98),.12,Transmission_Weight=.55,Subsurface_Weight=.3)
    for x,y,z,k,r in((-.40,.0,-.35,.78,(0,0,18)),(.48,.05,-.42,.66,(0,0,-25)),(.02,-.45,-.52,.46,(0,0,40)),(.0,.1,.28,.62,(16,24,30)),(.85,-.45,-.62,.24,(0,0,10)),(-.88,-.35,-.62,.26,(0,0,55)),(-.45,-.1,.22,.26,(20,10,0))):
        bpy.ops.mesh.primitive_cube_add(size=k,location=(x,y,z));o=bpy.context.object;rot(o,*r);b=o.modifiers.new('b','BEVEL');b.width=.03;b.segments=3;setm(o,m)
def molecule(c1,c2,seed):
    q=random.Random(seed);m1=M(c1,.12,Coat_Weight=1);m2=M(c2,.12,Coat_Weight=1);w=M((.95,.95,.96),.15,Coat_Weight=1);s=M((.75,.75,.78),.3)
    with grp((0,0,0),(58,8,q.uniform(-20,20)),.92):
        P=[(.52*math.cos(math.pi*i/3),.52*math.sin(math.pi*i/3)-.05,0) for i in range(6)]
        def bond(a,b): tube([a,b],.05,s)
        for i in range(6): ball(.19,P[i],m2 if i==seed%6 else m1,sub=4);bond(P[i],P[(i+1)%6])
        for i in range(6):
            if i%2==seed%2 or i==3: a=math.pi*i/3; e=(1.02*math.cos(a),1.02*math.sin(a)-.05,q.uniform(-.2,.2)); ball(.15 if i%2 else .18,e,w if i%2 else m2,sub=4); bond(P[i],e)
calone=lambda: molecule((.25,.62,.86),(.90,.30,.25),1)
isoesuper=lambda: molecule((.55,.48,.80),(.92,.72,.30),2)
cashmeran=lambda: molecule((.76,.52,.58),(.95,.85,.75),3)
ambroxan=lambda: molecule((.94,.62,.22),(.98,.88,.62),4)
def aldehydes():
    for x,y,z,r in((-.30,.1,.0,.62),(.52,.0,-.25,.42),(.28,-.1,.60,.32),(-.72,-.3,-.62,.24),(.02,-.4,-.68,.20),(.86,-.1,.32,.17),(-.62,0,.80,.15)): ball(r,(x,y,z),M((.86,.94,1),0,Transmission_Weight=1,IOR=1.12,Coat_Weight=1),sub=5)
# ---------- fruit
def applef(c,c2):
    m=noisebump(M(c,.22,Coat_Weight=.6),2.2,.02,c2,(1,1,.5)); p=[(0,-.66),(.18,-.72),(.36,-.70),(.58,-.50),(.76,-.12),(.80,.18),(.70,.44),(.46,.58),(.24,.56),(.10,.44),(0,.36)]
    o=B.lathe('a',p);B.smooth(o,80);s=o.modifiers.new('s','SUBSURF');s.levels=s.render_levels=2;setm(o,m);tube([(0,0,.36),(.03,0,.65),(.12,0,.92)],.035,M((.36,.24,.14),.7),[.8,.9,1.3]);leaf(.62,.20,loc=(.06,0,.70),r=(10,0,-70))
apple=lambda: applef((.72,.06,.09),(.90,.42,.18));greenapple=lambda: applef((.50,.72,.18),(.68,.82,.34))
def peach():
    o=ball(.92,(0,0,-.1),noisebump(M((.98,.62,.38),.75,Sheen_Weight=.5,Subsurface_Weight=.2),1.3,.02,(.92,.32,.26)),sub=6)
    for v in o.data.vertices:
        a=math.atan2(v.co.x,-v.co.y);v.co*=1-.10*math.exp(-(a/.16)**2)*max(0,1-abs(v.co.z)/1.1);  v.co.z-= .16*math.exp(-((v.co.x**2+v.co.y**2)/.03)) if v.co.z>0 else 0
    tube([(0,0,.62),(.03,0,.92)],.04,M((.40,.28,.16),.7));leaf(.95,.22,loc=(.02,0,.80),r=(6,0,-62));leaf(.85,.20,loc=(0,0,.80),r=(10,0,58))
def pear():
    o=B.lathe('p',[(0,-.98),(.30,-.98),(.60,-.80),(.72,-.46),(.62,-.10),(.40,.22),(.30,.50),(.24,.72),(.12,.82),(0,.82)]);B.smooth(o,80);s=o.modifiers.new('s','SUBSURF');s.levels=s.render_levels=2;setm(o,noisebump(M((.76,.78,.26),.35),9,.08,(.86,.80,.34)));rot(o,0,7,0);tube([(.10,0,.80),(.14,0,1.0),(.24,0,1.18)],.032,M((.36,.24,.14),.7));leaf(.6,.2,loc=(.14,0,.95),r=(5,0,-75))
def plum():
    for x,y,z,r in((-.38,0,-.2,.62),(.50,-.1,-.32,.54)): ball(r,(x,y,z),noisebump(M((.30,.10,.34),.35,Subsurface_Weight=.1),2,.03,(.46,.24,.50)),(1,1,1.08))
    stemlet((-.38,0,.42),(.0,.05,.95));leaf(.75,.22,loc=(-.02,0,.90),r=(8,0,-70))
def fig():
    prof=[(0,-.62),(.30,-.60),(.56,-.38),(.62,-.10),(.46,.18),(.24,.42),(.12,.66),(.08,.80),(0,.80)]; sk=lambda: noisebump(M((.30,.14,.34),.45),3,.15,(.42,.28,.42),(4,4,.6))
    o=B.lathe('f',prof);B.smooth(o,80);o.location=(-.42,.15,-.1);rot(o,0,-10,0);setm(o,sk())
    with grp((.50,-.30,-.28),(-62,0,-14),.95):
        o=B.lathe('f',prof);bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,0),plane_no=(0,-1,0),clear_outer=True);bm.to_mesh(o.data);bm.free();B.smooth(o,80);setm(o,sk())
        q=[(x,z) for x,z in prof]; out=[(x,z) for x,z in q]+[(-x,z) for x,z in reversed(q[1:-1])]; e=B.extrude('c',out,.03,0,0);setm(e,M((.96,.88,.76),.5)); i=[(x*.80,z*.80-.03) for x,z in out]; e=B.extrude('c',i,.06,.01,0,2);setm(e,noisebump(M((.80,.24,.28),.3),20,.8,(.95,.60,.45),dist=.03))
        for k in range(60): a=R.uniform(0,6.28);t=math.sqrt(R.random());ball(.018,(.36*t*math.cos(a),-.035,-.18+.34*t*math.sin(a)),M((.98,.85,.60),.4),sub=1)
def lychee():
    def l(x,y,z,r):
        m=noisebump(M((.80,.20,.24),.55),9,1,(.62,.12,.18),dist=.05);ball(r,(x,y,z),m,sub=5)
        for i in range(130): u=1-2*(i+.5)/130;a=i*2.4;s=math.sqrt(1-u*u);ball(r*.085,(x+r*s*math.cos(a),y+r*s*math.sin(a),z+r*u),M((.86,.26,.28),.5),sub=1)
    l(-.42,.1,-.15,.56);ball(.50,(.48,-.15,-.30),M((.97,.95,.92),.12,Subsurface_Weight=.5,Transmission_Weight=.25));o=B.lathe('s',[(.02,-.52),(.30,-.44),(.49,-.20),(.53,.0)]);o.location=(.48,-.15,-.30);q=o.modifiers.new('s','SOLIDIFY');q.thickness=.04;setm(o,noisebump(M((.82,.22,.25),.5),12,1));stemlet((-.42,.1,.38),(-.1,.1,.92));leaf(.8,.2,loc=(-.12,.1,.88),r=(8,0,-68))
def melon():
    with grp((0,.1,.35),(0,0,-18),1):
        n=44
        def arc(r0,r1,w,mat,b=.02):
            p=[(r1*math.cos(math.pi+math.pi*i/n),r1*math.sin(math.pi+math.pi*i/n)) for i in range(n+1)]+[(r0*math.cos(2*math.pi-math.pi*i/n),r0*math.sin(2*math.pi-math.pi*i/n)) for i in range(n+1)]
            o=B.extrude('m',p,w,b,0,3);B.smooth(o,40);setm(o,mat);return o
        arc(1.0,1.08,.62,noisebump(M((.74,.78,.52),.7),24,.8,(.56,.64,.36)));arc(.94,1.0,.60,M((.72,.84,.50),.5));arc(.42,.94,.58,noisebump(M((.98,.62,.34),.3,Subsurface_Weight=.3),8,.1,(1,.72,.44)))
        for i in range(9): a=math.pi*1.12+math.pi*.76*i/8;ball(.055,(.40*math.cos(a),-.12+.12*(i%3),.40*math.sin(a)),M((.97,.90,.70),.4),(1,.6,1.6))
def coconut():
    with grp((-.12,-.1,-.15),(34,-12,0)):
        o=B.lathe('c',[(0,-.86),(.40,-.76),(.74,-.42),(.88,0),(.84,.02),(.80,.0)]);B.smooth(o,80);setm(o,noisebump(M((.36,.22,.13),.95),9,1,(.52,.35,.22),(1,1,.2),.12));o=B.lathe('c',[(.82,.015),(.66,.02),(.60,-.10),(.46,-.42),(.0,-.56)]);B.smooth(o,50);setm(o,M((.88,.86,.82),.85))
    with grp((.72,.55,.32)): ball(.52,(0,0,0),noisebump(M((.36,.22,.13),.95),9,1,(.54,.37,.23),(1,1,.2),.12)); [ball(.055,(x,-.42,z),M((.14,.08,.05),.8)) for x,z in((-.12,.28),(.12,.28),(0,.10))]
def pineapple():
    ball(.60,(0,0,-.35),M((.80,.50,.12),.6),(1,1,1.25))
    for i in range(110):
        u=1-2*(i+.5)/110;a=i*2.39996;s=math.sqrt(1-u*u); o=ball(.115,(.60*s*math.cos(a),.60*s*math.sin(a),-.35+.75*u),M((.93,.66,.16) if i%2 else (.88,.58,.13),.4),(1,1,.62),sub=3);o.rotation_mode='ZYX';o.rotation_euler=(0,math.acos(u),a); q=.70; ball(.022,(q*s*math.cos(a),q*s*math.sin(a),-.35+.85*u),M((.40,.28,.10),.7),sub=1)
    for i in range(26): t=i/26;leaf(.75-.1*t,.085,(.26,.50,.26),(0,0,.36),(26+58*t,0,i*137.5),.6,-.12 if t<.5 else 0,False)
def blackcurrant():
    m=M((.09,.04,.12),.12,Coat_Weight=1,Subsurface_Weight=.05);tube([(.15,.1,1.05),(.05,.05,.5),(0,0,-.8)],.024,M((.45,.58,.28),.5))
    for i in range(17): a=i*2.4;z=.55-.09*i;q=.36*(1-.030*i);x,y=q*math.cos(a),q*math.sin(a);ball(.20-.003*i,(x,y,z),m);ball(.04,(x*1.12,y*1.12-.02,z-.18),M((.45,.34,.22),.8),sub=2)
    leaf(.85,.42,loc=(.12,.1,.85),r=(4,0,-75))
def redberries():
    def rasp(x,y,z,k,c):
        with grp((x,y,z),(14,0,x*20),k):
            m=M(c,.18,Subsurface_Weight=.3,Transmission_Weight=.1)
            for i in range(64): u=i/64;a=i*2.39996;q=.50*math.sin(math.pi*(.16+.80*u))**.6*(1-.42*u);ball(.125,(q*math.cos(a),q*math.sin(a),.42-1.05*u),m,sub=3)
            for a in range(5): p=petal(.36,.10,.2,.05,M((.36,.56,.24),.5));p.location=(0,0,.45);p.rotation_mode='ZXY';p.rotation_euler=(math.radians(14),0,a*1.257)
    rasp(-.40,.05,-.02,1.05,(.80,.10,.18));rasp(.52,-.1,-.12,.92,(.86,.14,.22)); [ball(.17,(x,-.65,-.72),M((.86,.10,.08),.1,Transmission_Weight=.3,Coat_Weight=1)) for x in(-.12,.24)]
# ---------- seeds, spices, food
SP=[(-.52,.05,-.45),(0,.15,-.47),(.52,.05,-.45),(-.28,-.38,-.47),(.28,-.38,-.47),(-.26,.02,-.08),(.26,.0,-.08),(0,-.12,.28)]
def seeds(f,k=1):
    for i,p in enumerate(SP): 
        with grp(p,(R.uniform(-25,25),R.uniform(-25,25),R.uniform(0,360)),k): f(i)
blackpepper=lambda: seeds(lambda i: ball(.29,(0,0,0),noisebump(M((.13,.10,.09),.6),6,1,(.26,.21,.18),dist=.16),sub=5,disp=.12,f=5))
pinkpepper=lambda: seeds(lambda i: ball(.29,(0,0,0),noisebump(M((.88,.30,.36),.4),6,.5,(.96,.50,.50),dist=.06),sub=5,disp=.05,f=5))
def sichuan():
    def f(i):
        o=ball(.31,(0,0,0),noisebump(M((.60,.18,.12),.7),10,1,(.42,.10,.08),dist=.08),sub=5);bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,.12),plane_no=(0,-.3,1),clear_outer=True);bm.to_mesh(o.data);bm.free();q=o.modifiers.new('s','SOLIDIFY');q.thickness=.05;q.offset=-1
        ball(.20,(0,0,.06),M((.05,.04,.05),.08,Coat_Weight=1))
    for i,p in enumerate(SP):
        with grp(p,(R.uniform(10,34),R.uniform(-22,22),R.uniform(-25,25))): f(i)
def nut(L,W,T,m,n=7,point=1.6):
    pr=[(W*math.sin(math.pi*t)**.8*(1-.35*t),L*(2*t-1)) for t in [i/24 for i in range(25)]]
    for (x,y,z,a,b) in((-.42,.1,-.42,80,25),(.42,.1,-.42,78,-30),(0,-.35,-.45,82,75),(-.12,.05,-.05,70,-18),(.25,-.05,.0,60,40),(0,0,.35,58,8))[:n]:
        o=B.lathe('n',pr);B.smooth(o,80);o.scale=(1,T,1);o.location=(x,y,z);o.rotation_mode='XZY';rot(o,a,0,b);setm(o,m())
almond=lambda: nut(.62,.42,.62,lambda: noisebump(M((.62,.36,.18),.6),5,.5,(.74,.48,.27),(5,5,.6)),5)
tonka=lambda: nut(.72,.26,.8,lambda: noisebump(M((.12,.08,.07),.5),7,1,(.26,.18,.14),(3,3,.7),.14),5)
cumin=lambda: nut(.80,.20,.8,lambda: noisebump(M((.62,.48,.28),.7),4,1,(.44,.32,.17),(9,9,.4),.10),4)
def cardamom():
    for (x,y,z,a,b) in((-.40,.1,-.42,80,25),(.42,.1,-.42,78,-30),(0,-.35,-.42,84,80),(-.10,.05,.0,66,-20),(.25,-.05,.28,50,30)):
        me=[(.30*math.sin(math.pi*t)**.75,.66*(2*t-1)) for t in [i/24 for i in range(25)]]; o=B.lathe('c',me);
        for v in o.data.vertices: q=math.atan2(v.co.y,v.co.x);k=1-.10*abs(math.sin(q*1.5))-.03*abs(math.sin(q*9));v.co.x*=k;v.co.y*=k
        B.smooth(o,80);o.location=(x,y,z);o.rotation_mode='XZY';rot(o,a,0,b);setm(o,noisebump(M((.60,.72,.38),.6),4,.4,(.72,.80,.50),(8,8,.4)))
def coffee():
    for (x,y,z,a,b) in((-.50,.1,-.38,20,25),(.50,.1,-.38,18,-30),(0,-.42,-.45,24,80),(-.05,.12,.10,34,-18),(.62,-.45,-.60,20,60)):
        with grp((x,y,z),(a,0,b),1 if z>-.5 else .7):
            o=ball(.46,(0,0,0),noisebump(M((.27,.14,.08),.28),4,.15,(.36,.20,.11)),(.76,1.05,.58),sub=6)
            for v in o.data.vertices:
                if v.co.z>0: v.co.z-=.13*math.exp(-((v.co.x-.05*math.sin(v.co.y*6))/.05)**2)
            tube([(.05*math.sin(t*6),t,.17) for t in(-.36,-.18,0,.18,.36)],.035,M((.13,.06,.04),.6))
def clove():
    m=noisebump(M((.38,.20,.12),.7),8,.6,(.50,.29,.17),dist=.04);h=noisebump(M((.56,.33,.19),.7),8,.4,(.64,.40,.24),dist=.03)
    for (x,y,z,t,k) in((-.50,.10,-.05,-24,.95),(.52,.05,-.08,26,.95),(.0,-.15,.05,3,1.12)):
        with grp((x,y,z),(-8,t,0),k):
            o=B.lathe('c',[(0,-.95),(.06,-.94),(.09,-.6),(.12,-.1),(.17,.16),(.18,.26),(0,.28)]);B.smooth(o,60);setm(o,m);ball(.20,(0,0,.42),h,sub=4)
            for q in range(4):
                a=q*1.571+.6;tube([(.12*math.cos(a),.12*math.sin(a),.22),(.24*math.cos(a),.24*math.sin(a),.34),(.33*math.cos(a),.33*math.sin(a),.52)],.055,m,[1.3,1.1,.35])
def cinnamon():
    m=noisebump(M((.60,.32,.16),.7),3,.8,(.72,.42,.22),(9,9,.5),.06)
    for x,z,a in((-.30,-.35,0),(.30,-.38,2),(0,.10,1)):
        p=[];n=70
        for i in range(n+1): t=i/n;q=2*math.pi*1.7*t+a;r=.30-.13*t;p.append((r*math.cos(q),r*math.sin(q)))
        me=bpy.data.meshes.new('q');bm=bmesh.new();A=[bm.verts.new((u,v,-1.0)) for u,v in p];C=[bm.verts.new((u,v,1.0)) for u,v in p]
        for i in range(n): bm.faces.new((A[i],A[i+1],C[i+1],C[i]))
        bm.to_mesh(me);o=bpy.data.objects.new('q',me);bpy.context.collection.objects.link(o);B.smooth(o,80);s=o.modifiers.new('s','SOLIDIFY');s.thickness=.04;setm(o,m);o.location=(x*.9,0,z);o.rotation_mode='XYZ';rot(o,78,0,38)
def nutmeg():
    ball(.60,(-.40,.2,-.12),noisebump(M((.52,.36,.22),.8),4,1,(.66,.48,.32),(3,3,1),.12),(1,1,1.15))
    with grp((.45,-.30,-.32),(48,0,0),.95):
        o=ball(.60,(0,0,0),noisebump(M((.52,.36,.22),.8),4,1,(.66,.48,.32)),sub=6);bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=(0,0,0),plane_no=(0,0,1),clear_outer=True);bm.to_mesh(o.data);bm.free();setm(B.lathe('d',[(0,-.01),(.585,-.01),(.585,.01),(0,.012)]),noisebump(M((.42,.24,.13),.5),3.2,.1,(.90,.76,.56),(1.6,1.6,1.6)))
def rootf(c,c2,rings):
    m=noisebump(M(c,.7),6,.7,c2,dist=.05)
    for x,z,r,s in((-.62,-.18,.34,(1.35,.9,.9)),(-.12,-.10,.42,(1.25,.9,.95)),(.46,-.20,.36,(1.4,.9,.9)),(.92,-.05,.24,(1.2,.9,.9)),(-.02,.42,.27,(.85,.85,1.35)),(.52,.28,.22,(.85,.85,1.3)),(-.70,.22,.22,(.85,.85,1.25)),(-1.02,-.28,.20,(1.2,.9,.9)),(.10,-.52,.24,(.9,.9,1.1))):
        ball(r,(x,0,z),m,s,.12,2.2,5,int(x*9+20))
        if rings:
            t=B.lathe('r',[(r*.90,-.012),(r*.93,0),(r*.90,.012)]);t.location=(x,0,z+r*.12);t.scale=(s[0],s[1],1);setm(t,M(tuple(q*.8 for q in c),.8))
ginger=lambda: rootf((.84,.68,.44),(.72,.55,.33),True);orris=lambda: rootf((.80,.72,.60),(.62,.50,.38),False)
def choc(x,y,z,k=1,r=(0,0,0),c=(.27,.14,.08)):
    with grp((x,y,z),r,k):
        m=M(c,.26,Coat_Weight=.3);o=B.extrude('b',B.rrect(.80,.16,.03,3),.80,.02,0,3);B.smooth(o,40);setm(o,m);o=B.extrude('b',[(-.34,.15),(.34,.15),(.27,.27),(-.27,.27)],.62,.05,0,4);B.smooth(o,40);setm(o,m)
def cacao():
    choc(-.32,.25,-.60,1.15,(0,0,18));choc(.30,-.12,-.42,1.15,(8,-14,-22));choc(-.05,.15,-.05,1.0,(12,10,40))
    pr=[(.17*math.sin(math.pi*t)**.7,.30*(2*t-1)) for t in [i/16 for i in range(17)]]
    for x,y in((-.85,-.45),(.95,-.55)): o=B.lathe('n',pr);B.smooth(o,80);o.location=(x,y,-.58);rot(o,84,0,30);setm(o,noisebump(M((.42,.22,.14),.6),6,.6))
def caramel():
    m=M((.76,.40,.12),.16,Subsurface_Weight=.3,Coat_Weight=.7)
    for x,y,z,k,r in((-.42,.1,-.42,.74,(0,0,16)),(.44,.05,-.42,.74,(0,0,-20)),(.02,.0,.26,.70,(0,0,34))): bpy.ops.mesh.primitive_cube_add(size=k,location=(x,y,z));o=bpy.context.object;rot(o,*r);b=o.modifiers.new('b','BEVEL');b.width=.10;b.segments=6;B.smooth(o,80);setm(o,m)
    s=M((.88,.52,.16),.05,Transmission_Weight=.3,Coat_Weight=1);ball(.40,(.02,0,.60),s,(1,1,.22));tube([(-.2,-.32,.60),(-.24,-.42,.4),(-.24,-.42,.05)],.07,s,[1,.9,1.2]);tube([(.15,-.36,.60),(.18,-.44,.45),(.18,-.44,.28)],.06,s,[1,.9,1.3])
def praline():
    ball(.72,(0,0,-.1),M((.33,.17,.09),.22,Coat_Weight=.5),(1,1,.86),sub=6);s=M((.93,.82,.64),.35)
    for k in range(4): x=-.42+.28*k;tube([(x-.1,-.60+.12*abs(x),.06),(x,-.38,.36),(x+.06,0,.55-.5*x*x),(x+.12,.4,.36)],.035,s)
    ball(.20,(0,-.02,.58),noisebump(M((.74,.48,.24),.6),6,.5),(1,1,1.1));o=B.lathe('w',[(.45,-.72),(.72,-.66),(.86,-.38)],72,ribs=1);o.data.vertices.update()
    for v in o.data.vertices: a=math.atan2(v.co.y,v.co.x);v.co.x*=1+.04*math.cos(a*24);v.co.y*=1+.04*math.cos(a*24)
    q=o.modifiers.new('s','SOLIDIFY');q.thickness=.015;setm(o,M((.88,.72,.42),.35,Metallic=.8))
def honey():
    g=M((.98,.66,.14),.06,Transmission_Weight=.5,Coat_Weight=1,Subsurface_Weight=.2);w=M((.96,.72,.28),.45,Subsurface_Weight=.2)
    with grp((0,.05,.1),(62,0,0),1):
        r=.27
        for a in range(-2,3):
            for b in range(-2,3):
                if abs(a+b)>2: continue
                x=r*1.732*(a+b/2);y=r*1.5*b
                if x<-1.0 or (a==2 and b==0): continue
                h=[(r*math.cos(math.pi/6+math.pi*i/3),r*math.sin(math.pi/6+math.pi*i/3)) for i in range(6)];hi=[(p*.80,q*.80) for p,q in h];me=bpy.data.meshes.new('x');bm=bmesh.new()
                T=[[bm.verts.new((x+p,y+q,z)) for p,q in s] for s,z in((h,.16),(hi,.16),(hi,-.05),(h,-.16))]
                for u,v in((0,1),(1,2),(0,3)):
                    for i in range(6): bm.faces.new((T[u][i],T[u][(i+1)%6],T[v][(i+1)%6],T[v][i]))
                bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);o=bpy.data.objects.new('x',me);bpy.context.collection.objects.link(o);setm(o,w)
                f=B.lathe('f',[(0,-.06),(r*.80,-.06),(r*.80,.07),(r*.5,.10),(0,.115)],n=6);f.location=(x,y,0);f.rotation_euler=(0,0,math.pi/6);B.smooth(f,50);setm(f,g)
    tube([(-.15,-.36,-.42),(-.15,-.42,-.75),(-.15,-.40,-1.1)],.075,g,[1.1,.55,1.25]);tube([(.32,-.36,-.42),(.32,-.42,-.62),(.32,-.40,-.80)],.06,g,[1.1,.6,1.2])
def licorice():
    m=M((.06,.05,.055),.2,Coat_Weight=.5)
    for x,y,z,k,rx,rz in((-.38,.1,-.05,.70,68,-8),(.50,-.2,-.32,.52,60,14)):
        for j in(0,1):
            P=[((.10+.075*t)*math.cos(t*1.0),(.10+.075*t)*math.sin(t*1.0),0) for t in [i*.35 for i in range(36)]];o=tube([(a,b,.09*(1 if j else -1)) for a,b,_ in P],.085,m);o.scale=(k,k,k);o.location=(x,y,z);rot(o,rx,0,rz)
def cup(c,lf):
    w=M((.97,.96,.94),.12,Coat_Weight=1);o=B.lathe('c',[(0,-.52),(.30,-.52),(.32,-.46),(.62,-.14),(.74,.28),(.70,.28),(.58,-.10),(.28,-.40),(0,-.42)]);B.smooth(o,40);setm(o,w)
    o=B.lathe('s',[(0,-.62),(.55,-.60),(1.05,-.48),(1.06,-.45),(.55,-.55),(0,-.56)]);B.smooth(o,60);setm(o,w);o=B.lathe('t',[(0,.13),(.685,.13),(.68,.10),(0,.08)]);setm(o,M(c,.55));tube([(.70,0,.16),(1.02,0,.18),(1.0,0,-.12),(.62,0,-.18)],.05,w)
    leaf(.42,.12,lf,(-.15,-.05,.15),(0,0,-70),.2,0);leaf(.36,.10,lf,(.05,.10,.15),(0,0,-20),.2,0)
blacktea=lambda: cup((.55,.18,.05),(.24,.16,.10));greentea=lambda: cup((.72,.76,.30),(.28,.52,.20))
def cognac():
    g=clear();o=B.lathe('g',[(0,-1.05),(.50,-1.04),(.48,-1.0),(.07,-.94),(.05,-.60),(.30,-.50),(.62,-.18),(.68,.20),(.56,.60),(.44,.92),(.42,.92),(.54,.58),(.655,.20),(.60,-.16),(.28,-.46),(0,-.50)]);B.smooth(o,40);setm(o,g)
    o=B.lathe('l',[(0,-.485),(.27,-.445),(.585,-.155),(.64,.12),(0,.12)]);B.smooth(o,40);setm(o,M((.90,.45,.10),.25,Subsurface_Weight=.2,Emission_Color=(.75,.22,.02,1),Emission_Strength=.35))
def rum():
    g=clear();o=B.lathe('g',[(0,-.85),(.60,-.85),(.63,-.80),(.70,.70),(.66,.70),(.60,-.66),(0,-.68)]);B.smooth(o,40);setm(o,g);o=B.lathe('l',[(0,-.665),(.59,-.645),(.625,.10),(0,.10)]);B.smooth(o,40);setm(o,M((.72,.32,.08),.25,Subsurface_Weight=.2,Emission_Color=(.45,.12,.01,1),Emission_Strength=.35))
    for x,y,z,r in((-.18,-.05,.12,(20,10,20)),(.22,.05,.18,(-12,24,50))): bpy.ops.mesh.primitive_cube_add(size=.42,location=(x,y,z));o=bpy.context.object;rot(o,*r);b=o.modifiers.new('b','BEVEL');b.width=.05;b.segments=4;setm(o,M((.94,.97,1),.08,Transmission_Weight=.5,Subsurface_Weight=.3))
    with grp((.62,-.1,.66),(70,0,20),.36): citrusw=B.lathe('p',[(0,-.10),(1,-.10),(1,.10),(0,.10)]);setm(citrusw,M((.45,.68,.16),.4));setm(B.lathe('p',[(0,-.11),(.90,-.11),(.90,.11),(0,.11)]),noisebump(M((.74,.88,.42),.3),8,.4,(.86,.95,.62)))
def incense():
    b=B.lathe('b',[(0,-.95),(.42,-.95),(.62,-.70),(.66,-.45),(.60,-.45),(.54,-.62),(0,-.66)]);B.smooth(b,40);setm(b,M((.72,.50,.24),.28,Metallic=1));setm(B.lathe('a',[(0,-.60),(.57,-.60),(0,-.52)]),noisebump(M((.80,.78,.75),.95),12,1))
    for x,t in((-.12,-12),(.12,10),(0,-1)): e=(x+1.25*math.sin(math.radians(t)),0,-.6+1.25*math.cos(math.radians(t)));tube([(x,0,-.6),e],.022,M((.45,.22,.14),.8));ball(.032,e,M((1,.35,.08),.4,Emission_Color=(1,.25,.03,1),Emission_Strength=4),sub=2)
    s=M((.90,.90,.93),.9,Alpha=.42,Subsurface_Weight=.2); tube([(.0,0,.70),(.16,0,.86),(-.14,0,1.02),(.12,0,1.2),(-.02,0,1.36)],.05,s,[.3,.8,1.1,1,.2]); tube([(.34,0,.66),(.48,0,.80),(.28,0,.96),(.46,0,1.14)],.04,s,[.3,.9,1,.2])
def civet():
    g=clear();o=B.lathe('j',[(0,-.80),(.62,-.80),(.70,-.70),(.70,.18),(.52,.36),(.52,.50),(.48,.50),(.48,.36),(.64,.15),(.64,-.66),(0,-.72)]);B.smooth(o,40);setm(o,g)
    o=B.lathe('p',[(0,-.705),(.63,-.655),(.63,-.02),(.3,.04),(0,.02)]);B.smooth(o,60);setm(o,M((.70,.42,.18),.45,Subsurface_Weight=.2));o=B.lathe('c',B.rc(.49,.44,.74,.05));B.smooth(o,50);setm(o,noisebump(M((.70,.50,.32),.9),14,.8,(.56,.38,.22)))
ALL='bergamot grapefruit lemon lime yuzu rose turkishrose peony carnation iris jasmine orangeblossom neroli magnolia geranium freesia honeysuckle lilyvalley tuberose violet ylang saffron mint rosemary sage thyme artemisia clarysage petitgrain patchouli tobaccoleaf tobacco violetleaf bamboo oakmoss cedar guaiac birch sandalwood oud cypress pine vetiver papyrus benzoin olibanum myrrh labdanum ambergris seasalt calone isoesuper cashmeran ambroxan aldehydes apple greenapple peach pear plum fig lychee melon coconut pineapple blackcurrant redberries blackpepper pinkpepper sichuan almond tonka cumin cardamom coffee clove cinnamon nutmeg ginger orris cacao caramel praline honey licorice blacktea greentea cognac rum incense civet'.split()
GLASS={'aldehydes','olibanum','seasalt'}
if __name__=='__main__':
    sm=int(sys.argv[1]);out=sys.argv[2];px=int(sys.argv[3]);os.makedirs(out,exist_ok=True)
    for n in (sys.argv[4:] or ALL):
        t=time.time()
        try:
            N.go(sm);s=bpy.context.scene;s.render.resolution_x=s.render.resolution_y=px
            if n in GLASS: s.cycles.film_transparent_glass=False;q=s.world.node_tree.nodes['Map Range'];q.inputs[4].default_value=1.0;q.inputs[3].default_value=.3;q.inputs[1].default_value=-.8;q.inputs[2].default_value=.6
            globals()[n]();s.render.filepath=f'{out}/{n}.png';bpy.ops.render.render(write_still=True);print('DONE',n,round(time.time()-t,1),flush=True)
        except Exception as e: print('FAIL',n,type(e).__name__,e,'line',e.__traceback__.tb_lineno,(e.__traceback__.tb_next.tb_lineno if e.__traceback__.tb_next else ''),flush=True)
