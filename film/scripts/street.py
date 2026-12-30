# The real street: scanned buildings, real cars, wet road, lined up with the sky photo so it runs on into a real street. Saves real/street.blend. Street runs along +Y, road x -7..7, walls at x -11 and 11.
import sys,os,math,random; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; import numpy as np; from mathutils import Matrix,Vector; D=bpy.data
bpy.ops.wm.open_mainfile(filepath=ROOT+'/real/kit_slim.blend'); S=bpy.context.scene; C=S.collection; rnd=random.Random(3); import extras
for k in('alder','sclater','smith','cinema','doulton','skriv','stank'):
    for m in D.meshes[k].materials:
        n=m.node_tree; i=[x for x in n.nodes if x.type=='TEX_IMAGE']; h=next((x for x in n.nodes if x.type=='HUE_SAT'),None)
        if h: h.inputs['Saturation'].default_value=1.04; h.inputs['Value'].default_value=1.3
        if not i or not i[0].image:      # the scan's window panes came without a photo: real dark glass with a hint of curtain
            n.nodes.clear(); o=n.nodes.new('ShaderNodeOutputMaterial'); p=n.nodes.new('ShaderNodeBsdfPrincipled'); n.links.new(p.outputs[0],o.inputs[0]); p.inputs['Roughness'].default_value=.05; q=n.nodes.new('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=.9; g=n.nodes.new('ShaderNodeNewGeometry'); n.links.new(g.outputs['Position'],q.inputs['Vector']); r=n.nodes.new('ShaderNodeValToRGB'); r.color_ramp.elements[0].position=.45; r.color_ramp.elements[0].color=(.012,.014,.016,1); r.color_ramp.elements[1].position=.62; r.color_ramp.elements[1].color=(.16,.145,.12,1); n.links.new(q.outputs[0],r.inputs[0]); n.links.new(r.outputs[0],p.inputs['Base Color'])
W=S.world=D.worlds.new('sky'); W.use_nodes=True; n=W.node_tree; bg=n.nodes['Background']; e=n.nodes.new('ShaderNodeTexEnvironment'); e.image=D.images.load(ROOT+'/real/sky/sky4k.hdr'); m=n.nodes.new('ShaderNodeMapping'); tc=n.nodes.new('ShaderNodeTexCoord'); m.inputs['Rotation'].default_value[2]=math.radians(-135); n.links.new(tc.outputs['Generated'],m.inputs[0]); n.links.new(m.outputs[0],e.inputs[0]); n.links.new(e.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=1
def put(me,M,name=None): o=D.objects.new(name or me.name,me); C.objects.link(o); o.matrix_world=M; return o
wide=dict(alder=23.0,sclater=12.5,smith=9.8,cinema=20.6,doulton=12.6,skriv=15.9,stank=16.5)
def row(side,L,y):
    for k in L:
        s=1; k,s=(k if isinstance(k,tuple) else (k,1)); w=wide[k]*s; put(D.meshes[k],Matrix.Translation((side*11,y+w/2,0))@Matrix.Rotation(math.radians(-90 if side>0 else 90),4,'Z')@Matrix.Scale(s,4),f'wall {k}'); y+=w+.05
    return y
row(-1,['stank',('skriv',1.12),'alder','doulton',('skriv',1.2),'cinema',('stank',1.35),'alder',('skriv',1.15),'doulton',('stank',1.3),'alder'],-34)
row(1,['skriv','smith',('stank',1.3),'sclater',('skriv',1.18),'alder','doulton',('stank',1.4),('skriv',1.1),'cinema','smith','alder',('skriv',1.2)],-30)
# ---- shared photo material
PH=ROOT+'/ph/'
def tex(a,k):
    d=PH+a+'/textures/'; f=next(f for f in sorted(os.listdir(d)) if '_'+k+'_' in f); i=D.images.load(d+f,check_existing=True); i.colorspace_settings.name='sRGB' if k=='diff' else 'Non-Color'; return i
def ground(name,a,tile,val,wet,bump=1,wall=False):
    m=D.materials.new(name); m.use_nodes=True; n=m.node_tree; N=n.nodes.new; L=n.links.new; p=n.nodes['Principled BSDF']; g=N('ShaderNodeNewGeometry'); mp=N('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1/tile,)*3; oc=N('ShaderNodeTexCoord'); L(oc.outputs['UV' if wall else 'Object'],mp.inputs[0])
    def im(k): t=N('ShaderNodeTexImage'); t.image=tex(a,k); L(mp.outputs[0],t.inputs[0]); return t
    def noise(sc,det,lo,hi,a0,a1,stretch=(1,1,1)): q=N('ShaderNodeMapping'); q.inputs['Scale'].default_value=stretch; L(oc.outputs['Object'],q.inputs[0]); t=N('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=sc; t.inputs['Detail'].default_value=det; t.inputs['Roughness'].default_value=.62; L(q.outputs[0],t.inputs['Vector']); r=N('ShaderNodeMapRange'); [setattr(r.inputs[i+1],'default_value',x) for i,x in enumerate((lo,hi,a0,a1))]; L(t.outputs[0],r.inputs[0]); return r.outputs[0]
    def mul(c,f): x=N('ShaderNodeVectorMath'); x.operation='SCALE'; L(c,x.inputs[0]); L(f,x.inputs['Scale']) if not isinstance(f,(int,float)) else setattr(x.inputs['Scale'],'default_value',f); return x.outputs[0]
    c=mul(im('diff').outputs[0],val); c=mul(c,noise(.23,6,.35,.7,.72,1.15)); c=mul(c,noise(.9,9,.4,.62,.8,1.08,(1,.12,1)))   # stains, then tyre-worn streaks along the street
    v=N('ShaderNodeTexVoronoi'); v.feature='DISTANCE_TO_EDGE'; v.inputs['Scale'].default_value=.42; wq=N('ShaderNodeTexNoise'); wq.inputs['Scale'].default_value=1.7; wq.inputs['Detail'].default_value=9; L(oc.outputs['Object'],wq.inputs['Vector']); ad=N('ShaderNodeMix'); ad.data_type='RGBA'; ad.inputs[0].default_value=.42; L(oc.outputs['Object'],ad.inputs[6]); L(wq.outputs[1],ad.inputs[7]); L(ad.outputs[2],v.inputs['Vector']); cr=N('ShaderNodeMapRange'); cr.inputs[1].default_value=0; cr.inputs[2].default_value=.006; cr.inputs[3].default_value=.35; cr.inputs[4].default_value=1; L(v.outputs[0],cr.inputs[0]); c=mul(c,cr.outputs[0])
    if wet: q=noise(.3,7,.53,.60,0,1,(1.4,.55,1)); inv=N('ShaderNodeMapRange'); inv.inputs[3].default_value=1; inv.inputs[4].default_value=.45; L(q,inv.inputs[0]); c=mul(c,inv.outputs[0]); mr=N('ShaderNodeMix'); L(q,mr.inputs[0]); L(im('rough').outputs[0],mr.inputs[2]); mr.inputs[3].default_value=.045; L(mr.outputs[0],p.inputs['Roughness'])
    else: L(im('rough').outputs[0],p.inputs['Roughness'])
    L(c,p.inputs['Base Color']); nm=N('ShaderNodeNormalMap'); L(im('nor').outputs[0],nm.inputs[1]); nm.inputs[0].default_value=bump
    if wet: iv=N('ShaderNodeMapRange'); iv.inputs[3].default_value=bump; iv.inputs[4].default_value=.06; L(q,iv.inputs[0]); L(iv.outputs[0],nm.inputs[0])
    L(nm.outputs[0],p.inputs['Normal']); return m
def plain(name,col,rough,metal=0): m=D.materials.new(name); m.use_nodes=True; p=m.node_tree.nodes['Principled BSDF']; p.inputs['Base Color'].default_value=(*col,1); p.inputs['Roughness'].default_value=rough; p.inputs['Metallic'].default_value=metal; return m
def boxes(name,L,mat,uv=1):
    V=[];F=[];U=[]
    for x0,x1,y0,y1,z0,z1 in L: b=len(V); V+=[(x,y,z) for z in(z0,z1) for x,y in((x0,y0),(x1,y0),(x1,y1),(x0,y1))]; F+=[tuple(b+i for i in f) for f in((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7))]
    me=D.meshes.new(name); me.from_pydata(V,[],F); me.materials.append(mat); lay=me.uv_layers.new(name='UVMap').data
    for p in me.polygons:
        ax=max(range(3),key=lambda i:abs(p.normal[i])); 
        for li in p.loop_indices: c=me.vertices[me.loops[li].vertex_index].co; lay[li].uv=((c.x,c.y) if ax==2 else (c.y,c.z) if ax==0 else (c.x,c.z))
    return put(me,Matrix())
boxes('road',[(-7,7,-60,330,-1,0)],ground('wet road','asphalt_02',2.2,.62,True,1.1)); boxes('pavement',[(s*7.32 if s>0 else -30,30 if s>0 else -7.32,-60,330,-1,.15) for s in(-1,1)],ground('paving','concrete_pavement',2.6,.62,False))
boxes('kerb',[(s*7.16-.16,s*7.16+.16,y*1.0,y+.985,-1,.165) for s in(-1,1) for y in range(-40,220)],ground('kerb stone','concrete_wall_008',1.7,.8,False))
def paint(name,col):    # worn paint: the road shows through
    m=D.materials.new(name); m.use_nodes=True; n=m.node_tree; N=n.nodes.new; p=n.nodes['Principled BSDF']; p.inputs['Base Color'].default_value=(*col,1); p.inputs['Roughness'].default_value=.55; t=N('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=9; t.inputs['Detail'].default_value=10; t.inputs['Roughness'].default_value=.75; oc=N('ShaderNodeTexCoord'); n.links.new(oc.outputs['Object'],t.inputs['Vector']); r=N('ShaderNodeMapRange'); r.inputs[1].default_value=.40; r.inputs[2].default_value=.53; n.links.new(t.outputs[0],r.inputs[0]); n.links.new(r.outputs[0],p.inputs['Alpha']); return m
boxes('white lines',[(-.06,.06,y,y+2.2,-.01,.003) for y in range(-40,260,6)]+[(-6.6+i*1.02,-6.1+i*1.02,17,20.2,-.01,.003) for i in range(13)],paint('white paint',(.62,.62,.58)))
boxes('yellow lines',[(s*6.72-.05+d,s*6.72+.05+d,a,b,-.01,.003) for s in(-1,1) for d in(-.11,.11) for a,b in((-60,16),(21,330))],paint('yellow paint',(.62,.40,.05)))
boxes('behind',[(13.3 if s>0 else -24,24 if s>0 else -13.3,-60,175,0,10.2) for s in(-1,1)],ground('old brick','large_red_bricks',2.4,.55,False,1,True))
# ---- far towers: photo walls, big, hazy
def tower(f,name,mx,my):
    m=D.materials.new(name); m.use_nodes=True; n=m.node_tree; p=n.nodes['Principled BSDF']; u=n.nodes.new('ShaderNodeTexCoord'); q=n.nodes.new('ShaderNodeMapping'); q.inputs['Scale'].default_value=(1/mx,1/my,1); n.links.new(u.outputs['UV'],q.inputs[0]); d=ROOT+f'/real/{f[0]}/'
    for k,s in(('Color','Base Color'),('Roughness','Roughness'),('Metalness','Metallic')): t=n.nodes.new('ShaderNodeTexImage'); t.image=D.images.load(d+f'{f[1]}_2K-JPG_{k}.jpg'); t.image.colorspace_settings.name='sRGB' if k=='Color' else 'Non-Color'; n.links.new(q.outputs[0],t.inputs[0]); n.links.new(t.outputs[0],p.inputs[s])
    return m
TW=[tower(('f18','Facade018A'),'tower stone',22,22),tower(('f21','Facade021A'),'tower glass',20,20)]
for i in range(2): boxes('towers %d'%i,[(x-w/2,x+w/2,y,y+w*1.1,0,h) for x,y,w,h in [(s*rnd.uniform(40,120),rnd.uniform(70,420),rnd.uniform(18,34),rnd.uniform(48,150)) for s in(-1,1) for _ in range(11)]],TW[i])
# ---- cars
def paintcopy(me,slot,name,col,metal=.4):
    c=me.copy(); c.name=me.name+' '+name; i=next(i for i,m in enumerate(c.materials) if m.name==slot); c.materials[i]=carpaint(name,col,metal); return c
def carpaint(name,col,metal):      # paint under clear coat, with road dirt
    m=plain('car '+name,col,.42,metal); n=m.node_tree; p=n.nodes['Principled BSDF']; p.inputs['Coat Weight'].default_value=1; t=n.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=2.2; t.inputs['Detail'].default_value=10; oc=n.nodes.new('ShaderNodeTexCoord'); n.links.new(oc.outputs['Object'],t.inputs['Vector']); r=n.nodes.new('ShaderNodeMapRange'); r.inputs[1].default_value=.4; r.inputs[2].default_value=.72; r.inputs[3].default_value=.04; r.inputs[4].default_value=.38; n.links.new(t.outputs[0],r.inputs[0]); n.links.new(r.outputs[0],p.inputs['Coat Roughness']); return m
ms=[('merc','carpaint',0),('skoda','primary',180)]; pal=[('black',(.012,.013,.015)),('silver',(.36,.37,.38)),('blue',(.02,.045,.10)),('wine',(.11,.012,.016)),('white',(.55,.55,.53))]; CARS=[(paintcopy(D.meshes[a],s,f'{a} {n}',c),r) for a,s,r in ms for n,c in pal[:(3 if a=='merc' else 5)]]
def car(i,x,y,head,z=0): me,r=CARS[i%len(CARS)]; return put(me,Matrix.Translation((x,y,z))@Matrix.Rotation(math.radians(head+r),4,'Z'),'car')
y=-20; k=0
for s in(-1,1):
    y=-22+3*s
    while y<120:
        if not 14<y<24 and not(s>0 and 2<y<8): car(k*3+(s>0),s*5.75,y,90 if s>0 else -90)
        y+=rnd.choice([5.4,5.7,6.1,11]); k+=1
for i,(x,y,h) in enumerate([(2.6,12.5,90),(-2.7,26,-90),(2.7,33,90),(-2.6,44,-90),(2.6,52,90),(-2.6,63,-90),(2.7,74,90)]): o=car(i*2+1,x,y,h); o.name='traffic %d'%i
# ---- street things
def load(a):
    with D.libraries.load(PH+a+'/'+a+'.blend') as (f,t): t.objects=list(f.objects)
    L=[o for o in t.objects if o and o.type=='MESH']; return L
for a,at in(('street_lamp_01',[(s*7.9,y,.15,0 if s<0 else 180) for s in(-1,1) for y in range(-12,150,27)]),('metal_trash_can',[(-8.1,9,.15,0),(8.2,24,.15,40),(-8,41,.15,0)]),('trashbag',[(-8.3,9.8,.15,20),(-8.6,10.5,.15,120),(8.5,24.8,.15,60),(8.3,3.6,.15,10)]),('utility_box_01',[(8.6,14,.15,-90),(-8.6,33,.15,90)]),('water_manhole_cover',[(1.5,5.2,.004,30),(-3,15,.004,0),(1.9,29,.004,80)])):
    L=load(a); print('@',a,[(o.name,[round(v,2) for v in o.dimensions]) for o in L][:4])
    for x,yy,z,r in at:
        for o in L: q=D.objects.new('prop '+a,o.data); C.objects.link(q); q.matrix_world=Matrix.Translation((x,yy,z))@Matrix.Rotation(math.radians(r),4,'Z')@o.matrix_basis
# ---- haze: every surface fades towards the warm air at the end of the street with distance, as seen by the camera only
def haze(m,far=430,col=(.60,.60,.60),st=1.0):
    n=m.node_tree; o=next((x for x in n.nodes if x.type=='OUTPUT_MATERIAL' and x.is_active_output),None)
    if not o or not o.inputs[0].links or n.nodes.get('haze'): return
    s=o.inputs[0].links[0].from_socket; N=n.nodes.new; L=n.links.new; cd=N('ShaderNodeCameraData'); a=N('ShaderNodeMath'); a.operation='DIVIDE'; a.inputs[1].default_value=-far; L(cd.outputs['View Distance'],a.inputs[0]); b=N('ShaderNodeMath'); b.operation='EXPONENT'; L(a.outputs[0],b.inputs[0]); c=N('ShaderNodeMath'); c.operation='SUBTRACT'; c.inputs[0].default_value=1; L(b.outputs[0],c.inputs[1]); lp=N('ShaderNodeLightPath'); d=N('ShaderNodeMath'); d.operation='MULTIPLY'; L(c.outputs[0],d.inputs[0]); L(lp.outputs['Is Camera Ray'],d.inputs[1]); em=N('ShaderNodeEmission'); em.inputs[0].default_value=(*col,1); em.inputs[1].default_value=st; mx=N('ShaderNodeMixShader'); mx.name='haze'; L(d.outputs[0],mx.inputs[0]); L(s,mx.inputs[1]); L(em.outputs[0],mx.inputs[2]); L(mx.outputs[0],o.inputs[0])
crowd=extras.Crowd(); S['people']=1
for i in range(26):
    s=rnd.choice((-1,1)); x=s*rnd.uniform(8.2,10) if i%3 else rnd.uniform(-5,5); yy=rnd.uniform(9,60); f=(rnd.uniform(-.25,.25),rnd.choice((-1,1)),0); o=crowd.add('run',extras.facing((x,yy,.15 if abs(x)>7.2 else 0),f,(0,0,1)),C)
crowd.step(.3); [haze(m) for m in D.materials if m.use_nodes and m.node_tree]
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/street.blend',compress=False)

if 'build' in sys.argv: sys.exit()
S=gpu(48,1280,720,.04); S.cycles.max_bounces=5; S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=.25; os.makedirs(ROOT+'/look/st',exist_ok=True)
for i,(a,b,l) in enumerate([((-1,0,1.62),(-.2,30,2.6),20),((-1.2,3,.75),(1,14,.2),20),((0,14,5),(-9,30,6),24)]): cam(a,b,l); shoot(f'{ROOT}/look/st/{i}.png'); print('@ shot',i,flush=True)
