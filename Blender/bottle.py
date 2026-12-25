import bpy, math, sys, os, time, bmesh
from mathutils import Vector
W,H=432,696
UN=1.0            # canvas height in world units; width .62
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s=bpy.context.scene; r=s.render; r.engine='CYCLES'; r.resolution_x,r.resolution_y=W,H
    r.film_transparent=True; c=s.cycles; c.device='CPU'; c.samples=SAMPLES; c.use_denoising=True; c.film_transparent_glass=True
    c.max_bounces=14; c.transmission_bounces=12; c.glossy_bounces=6; c.transparent_max_bounces=8; c.caustics_reflective=False; c.caustics_refractive=False
    c.use_adaptive_sampling=True; c.adaptive_threshold=.03; r.threads_mode='AUTO'; r.use_persistent_data=True
    s.view_settings.view_transform='Standard'; r.image_settings.file_format='PNG'; r.image_settings.color_mode='RGBA'
    w=bpy.data.worlds.new('w'); s.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.16,.16,.16,1); w.node_tree.nodes['Background'].inputs[1].default_value=1
    n=w.node_tree.nodes;l=w.node_tree.links;tc=n.new('ShaderNodeTexCoord');sp=n.new('ShaderNodeSeparateXYZ');mr=n.new('ShaderNodeMapRange');mr.inputs[1].default_value=-.6;mr.inputs[2].default_value=1;mr.inputs[3].default_value=.0;mr.inputs[4].default_value=.42
    l.new(tc.outputs['Generated'],sp.inputs[0]);l.new(sp.outputs['Z'],mr.inputs[0]);l.new(mr.outputs[0],n['Background'].inputs[0])
    cam=bpy.data.objects.new('cam',bpy.data.cameras.new('cam')); s.collection.objects.link(cam); s.camera=cam
    cam.data.sensor_fit='VERTICAL'; cam.data.lens=85; cam.data.sensor_height=24
    d=UN/2/(12/85); el=math.radians(7); t=Vector((0,0,.5)); cam.location=t+Vector((0,-d*math.cos(el),d*math.sin(el))); cam.rotation_euler=(math.pi/2-el,0,0)
    def panel(loc,rot,sx,sz,e,**vis):
        bpy.ops.mesh.primitive_plane_add(size=1,location=loc,rotation=rot); o=bpy.context.object; o.scale=(sx,sz,1)
        m=bpy.data.materials.new('e'); m.use_nodes=True; n=m.node_tree.nodes; n.clear(); em=n.new('ShaderNodeEmission'); em.inputs[1].default_value=e; L=m.node_tree.links
        tc=n.new('ShaderNodeTexCoord');g=n.new('ShaderNodeTexGradient');g.gradient_type='QUADRATIC_SPHERE';mp=n.new('ShaderNodeMapping');mp.inputs[1].default_value=(-1,-1,0);mp.inputs[3].default_value=(2,2,1)
        L.new(tc.outputs['UV'],mp.inputs[0]);L.new(mp.outputs[0],g.inputs[0]);rp=n.new('ShaderNodeMapRange');rp.inputs[2].default_value=.35;L.new(g.outputs[1],rp.inputs[0]);L.new(rp.outputs[0],em.inputs[0])
        out=n.new('ShaderNodeOutputMaterial'); m.node_tree.links.new(em.outputs[0],out.inputs[0]); o.data.materials.append(m)
        o.visible_camera=False
        for k,v in vis.items(): setattr(o,k,v)
        return o
    for s_ in(-1,1):
        panel((s_*1.25,-.55,.62),(math.pi/2,0,s_*math.radians(62)),.30,1.5,4.2)       # front side strips
        panel((s_*.95,.9,.6),(math.pi/2,0,s_*math.radians(130)),.35,1.5,6)           # rim strips
    for s_ in(-1,1): panel((s_*.235,-2.6,.10),(math.pi/2,0,0),.07,1.0,6,visible_diffuse=False)
    panel((0,-.2,2.0),(0,0,0),1.2,.8,4)
    panel((0,1.2,.5),(math.pi/2,0,0),1.2,1.2,5,visible_transmission=False,visible_glossy=False)
    panel((0,-2.6,.9),(math.pi/2,0,0),1.4,1.0,1.4,visible_glossy=False)
def mat(name,**k):
    m=bpy.data.materials.new(name); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']
    for a,v in k.items(): b.inputs[a.replace('_',' ')].default_value=v
    return m
def rrect(w,h,r,n=10):
    p=[]
    for cx,cz,a0 in((w/2-r,h-r,0),(-w/2+r,h-r,90),(-w/2+r,r,180),(w/2-r,r,270)):
        for i in range(n+1):
            a=math.radians(a0+90*i/n); p.append((cx+r*math.cos(a),cz+r*math.sin(a)))
    return p
def outline(shape,w,h):
    if shape in('column','square'): return rrect(w,h,w*(.10 if shape=='column' else .06))
    if shape=='round': 
        n=72; p=[(w/2*math.cos(2*math.pi*i/n),h/2+h/2*math.sin(2*math.pi*i/n)) for i in range(n)]
        return [(x,max(z,h*.035)) for x,z in p]
    if shape=='faceted':
        c=w*.2; return [(w/2,c),(w/2,h-c),(w/2-c,h),(-w/2+c,h),(-w/2,h-c),(-w/2,c),(-w/2+c,0),(w/2-c,0)]
    if shape=='shoulder':
        p=[]; r=w*.07; n=16
        for i in range(8+1): a=math.radians(270+90*i/8); p.append((w/2-r+r*math.cos(a),r+r*math.sin(a)))
        rx,rz=w*.32,h*.34
        for i in range(n+1): a=math.radians(90*i/n); p.append((w/2-rx+rx*math.cos(a),h-rz+rz*math.sin(a)))
        return p+[(-x,z) for x,z in reversed(p)]
def inset(p,d):
    n=len(p); out=[]
    for i in range(n):
        a,b,c=Vector(p[i-1]),Vector(p[i]),Vector(p[(i+1)%n])
        e1=(b-a); e2=(c-b)
        if e1.length<1e-6: e1=e2
        if e2.length<1e-6: e2=e1
        n1=Vector((-e1.y,e1.x)).normalized(); n2=Vector((-e2.y,e2.x)).normalized(); m=(n1+n2)
        m=m.normalized() if m.length>1e-6 else n1; k=1/max(.5,m.dot(n1)); out.append(tuple(b+m*d*k))
    return out
def cliptop(p,z):
    out=[];n=len(p)
    for i in range(n):
        a,b=p[i],p[(i+1)%n]
        if a[1]<=z: out.append(a)
        if (a[1]<=z)!=(b[1]<=z): t=(z-a[1])/(b[1]-a[1]); out.append((a[0]+(b[0]-a[0])*t,z))
    return out
def extrude(name,p,d,bev,z0,seg=4,flip=False):
    me=bpy.data.meshes.new(name); bm=bmesh.new()
    f=[bm.verts.new((x,-d/2,z+z0)) for x,z in p]; b=[bm.verts.new((x,d/2,z+z0)) for x,z in p]; n=len(p)
    bm.faces.new(f); bm.faces.new(b[::-1])
    for i in range(n): bm.faces.new((f[i],b[i],b[(i+1)%n],f[(i+1)%n]))
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    if bev:
        rim=[e for e in bm.edges if abs(e.verts[0].co.y-e.verts[1].co.y)<1e-6]
        bmesh.ops.bevel(bm,geom=rim,offset=bev,segments=seg,profile=.6,affect='EDGES',clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    if flip: bmesh.ops.reverse_faces(bm,faces=bm.faces)
    bm.to_mesh(me); o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); return o
def lathe(name,prof,n=96,flip=False,ribs=0,rib=0):
    me=bpy.data.meshes.new(name); bm=bmesh.new(); rings=[]
    for r,z in prof:
        rings.append([bm.verts.new((max(r*(1+(rib if ribs and (i*ribs//n*2)%2 else 0)),1e-5)*math.cos(2*math.pi*i/n),max(r,1e-5)*math.sin(2*math.pi*i/n),z)) for i in range(n)])
    for a,b in zip(rings,rings[1:]):
        for i in range(n): bm.faces.new((a[i],a[(i+1)%n],b[(i+1)%n],b[i]))
    bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bmesh.ops.recalc_face_normals(bm,faces=bm.faces)
    if flip: bmesh.ops.reverse_faces(bm,faces=bm.faces)
    bm.to_mesh(me); o=bpy.data.objects.new(name,me); bpy.context.collection.objects.link(o); return o
def smooth(o,ang=35):
    for p in o.data.polygons: p.use_smooth=True
    o.data.set_sharp_from_angle(angle=math.radians(ang))
    if ang<50: m=o.modifiers.new('wn','WEIGHTED_NORMAL'); m.keep_sharp=True; m.weight=100
def rc(r,z0,z1,b,n=6):  # rounded cylinder profile
    p=[(0,z0)]
    for i in range(n+1): a=math.radians(-90+90*i/n); p.append((r-b+b*math.cos(a),z0+b+b*math.sin(a)))
    for i in range(n+1): a=math.radians(90*i/n); p.append((r-b+b*math.cos(a),z1-b+b*math.sin(a)))
    return p+[(0,z1)]
DIM={'column':(.36,.54,.17),'square':(.45,.46,.24),'round':(.47,.50,.17),'faceted':(.43,.52,.19),'tall':(.27,.60,.27),'shoulder':(.40,.55,.20)}
Z0=.075; 
def body(shape):
    w,h,d=DIM[shape]; wall=.022; root=bpy.data.objects.new('root',None); bpy.context.collection.objects.link(root)
    lev={'round':.62,'shoulder':.62}.get(shape,.74)
    if shape=='tall':
        out=lathe('out',rc(w/2,Z0,Z0+h,.02)); inn=lathe('in',rc(w/2-wall,Z0+.05,Z0+h-.03,.016),flip=True); liq=lathe('liq',rc(w/2-wall-.0008,Z0+.0508,Z0+h*lev,.012))
        for o in(out,inn,liq): smooth(o,50)
    else:
        p=outline(shape,w,h); out=extrude('out',p,d,.007 if shape=='faceted' else .014,Z0,2 if shape=='faceted' else 5)
        q=inset(p,wall); base=min(z for _,z in q); q=[(x,max(z,base+.032)) for x,z in q]; inn=extrude('in',q,d-wall*2,.008,Z0,3,flip=True)
        l=cliptop(inset(q,.0008),h*lev); liq=extrude('liq',l,d-wall*2-.0016,.007,Z0,3)
        for o in(out,inn,liq): smooth(o,30)
    g=mat('glass',Base_Color=(1,1,1,1),Roughness=0,IOR=1.47,Transmission_Weight=1); 
    n=g.node_tree.nodes;l=g.node_tree.links;lp=n.new('ShaderNodeLightPath');tr=n.new('ShaderNodeBsdfTransparent');mx=n.new('ShaderNodeMixShader')
    ad=n.new('ShaderNodeMath');ad.operation='MAXIMUM';l.new(lp.outputs['Is Shadow Ray'],ad.inputs[0]);l.new(lp.outputs['Is Diffuse Ray'],ad.inputs[1])
    l.new(ad.outputs[0],mx.inputs[0]);l.new(n['Principled BSDF'].outputs[0],mx.inputs[1]);l.new(tr.outputs[0],mx.inputs[2]);l.new(mx.outputs[0],n['Material Output'].inputs[0])
    out.data.materials.append(g); inn.data.materials.append(g)
    tube=lathe('tube',rc(.0045,Z0+.06,Z0+h+.02,.001)); smooth(tube); tube.data.materials.append(mat('tube',Base_Color=(.8,.8,.8,1),Roughness=.15,Transmission_Weight=.75,IOR=1.2))
    for o in(out,inn,liq,tube): o.parent=root
    return root,liq
def liquid(liq,v):
    m=mat('liq',Base_Color=(v,v,v,1),Roughness=.08,IOR=1.33); m.node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value=.12
    if v>0:
        n=m.node_tree.nodes;l=m.node_tree.links; t=n.new('ShaderNodeBsdfTranslucent'); t.inputs[0].default_value=(1,1,1,1); mx=n.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.45
        l.new(n['Principled BSDF'].outputs[0],mx.inputs[1]); l.new(t.outputs[0],mx.inputs[2])
        tc=n.new('ShaderNodeTexCoord');cr=n.new('ShaderNodeMapping');cr.inputs[1].default_value=(-1.0,0,-.62);cr.inputs[3].default_value=(2,0,1.5);ln=n.new('ShaderNodeVectorMath');ln.operation='LENGTH'
        rp=n.new('ShaderNodeMapRange');rp.interpolation_type='SMOOTHSTEP';rp.inputs[1].default_value=.15;rp.inputs[2].default_value=1.25;rp.inputs[3].default_value=1.0;rp.inputs[4].default_value=.45
        l.new(tc.outputs['Generated'],cr.inputs[0]);l.new(cr.outputs[0],ln.inputs[0]);l.new(ln.outputs['Value'],rp.inputs[0])
        for q in(n['Principled BSDF'].inputs[0],t.inputs[0]): l.new(rp.outputs[0],q)
        l.new(mx.outputs[0],n['Material Output'].inputs[0])
    liq.data.materials.clear(); liq.data.materials.append(m)
def cap(style):
    # origin at the neck's foot (z=0); app places it on the shoulder
    root=bpy.data.objects.new('root',None); bpy.context.collection.objects.link(root); z=.62; obs=[]
    c=lathe('collar',[(0,z-.012),(.052,z-.012),(.054,z-.008),(.054,z+.008),(.050,z+.010),(.050,z+.018),(.054,z+.020),(.054,z+.034),(.050,z+.036),(.046,z+.038),(0,z+.038)]); smooth(c,30); obs.append(c); t=z+.036
    if style=='block':
        o=extrude('c',rrect(.17,.155,.012,5),.125,.008,t,4); smooth(o,30)
    if style=='sphere':
        n=40; o=lathe('c',[(.088*math.cos(math.radians(-90+180*i/n)) if i else 0,t+.082+.088*math.sin(math.radians(-90+180*i/n))) for i in range(n+1)]); smooth(o,80)
    if style=='cylinder':
        prof=[(0,t),(.066,t)]; k=9
        for i in range(k): a=t+.008+i*.0165; prof+=[(.066,a),(.066,a+.012),(.0615,a+.0135),(.0615,a+.015)]
        e=t+.008+k*.0165; prof+=[(.066,e),(.066,e+.02),(.062,e+.025),(0,e+.025)]; o=lathe('c',prof); smooth(o,30)
    if style=='faceted':
        o=lathe('c',[(0,t),(.050,t),(.092,t+.062),(.092,t+.076),(.060,t+.135),(0,t+.150)],n=8); o.rotation_euler[2]=math.pi/8
        bpy.context.view_layer.objects.active=o
        b=o.modifiers.new('b','BEVEL'); b.width=.0025; b.segments=2
    if style=='stone':
        n=40; o=lathe('c',[((.094*abs(math.cos(math.radians(-90+180*i/n)))**.62) if 0<i<n else 0,t+.056+.058*math.copysign(abs(math.sin(math.radians(-90+180*i/n)))**.8,math.sin(math.radians(-90+180*i/n)))) for i in range(n+1)]); smooth(o,80)
    obs.append(o)
    rough={'stone':.10,'sphere':.13,'block':.22,'cylinder':.2,'faceted':.12}[style]
    m=mat('metal',Base_Color=(.72,.72,.72,1),Metallic=1,Roughness=rough)
    for o in obs: o.data.materials.append(m); o.parent=root
    return root
def render(root,ang,path):
    root.rotation_euler[2]=math.radians(ang); bpy.context.scene.render.filepath=path; bpy.ops.render.render(write_still=True)
if __name__=='__main__':
    a=sys.argv; SAMPLES=int(a[1]); out=a[2]; os.makedirs(out,exist_ok=True); angs=[float(x) for x in a[3].split(',')]
    for it in a[4:]:
        kind,name=it.split(':'); t=time.time()
        reset()
        if kind=='body':
            r,l=body(name)
            for v,k in((.95,'w'),(0,'k')):
                liquid(l,v)
                for g in angs: render(r,g,f'{out}/{name}_{k}_{int(g):02d}.png')
        else:
            r=cap(name)
            for g in angs: render(r,g,f'{out}/cap{name}_{int(g):02d}.png')
        print('DONE',it,round(time.time()-t,1),flush=True)
