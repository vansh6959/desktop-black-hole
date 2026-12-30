# The avenue, built from scanned parts. Every 3 m bay is a real block of building: wall, window, room behind it, brick sides.
import sys,os,random,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import bpy,bmesh; from mathutils import Vector,Matrix; from base import *
PH=ROOT+'/ph/'; D=bpy.data; rnd=random.Random(5)
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; bpy.ops.preferences.addon_enable(module='cycles')
def tex(a,kind):
    d=PH+a+'/textures/'
    for f in sorted(os.listdir(d)):
        if '_'+kind+'_' in f: i=D.images.load(d+f,check_existing=True); i.colorspace_settings.name='sRGB' if kind=='diff' else 'Non-Color'; return i
def mat(name,a=None,tile=2,tint=(1,1,1),sat=1,val=1,rough=None,metal=0,nor=1,dirt=0.5,wet=0,col=None):
    m=D.materials.new(name); m.use_nodes=True; n=m.node_tree; N=n.nodes.new; L=n.links.new; b=n.nodes['Principled BSDF']; b.inputs['Metallic'].default_value=metal
    if col: b.inputs['Base Color'].default_value=(*col,1); b.inputs['Roughness'].default_value=rough or 0.5; return m
    uv=N('ShaderNodeUVMap'); uv.uv_map='metres'; mp=N('ShaderNodeMapping'); mp.inputs['Scale'].default_value=(1/tile,)*3; L(uv.outputs[0],mp.inputs[0]); oi=N('ShaderNodeObjectInfo')
    def im(k): t=N('ShaderNodeTexImage'); t.image=tex(a,k); L(mp.outputs[0],t.inputs[0]); return t
    h=N('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value=sat; h.inputs['Value'].default_value=val; L(im('diff').outputs[0],h.inputs['Color'])
    mx=N('ShaderNodeMix'); mx.data_type='RGBA'; mx.blend_type='MULTIPLY'; mx.inputs[0].default_value=1; mx.inputs[7].default_value=(*tint,1); L(h.outputs[0],mx.inputs[6])
    # soot and rain streaks, in world space so they never repeat
    g=N('ShaderNodeNewGeometry'); st=N('ShaderNodeMapping'); st.inputs['Scale'].default_value=(0.55,0.55,0.12 if not wet else 0.55); L(g.outputs['Position'],st.inputs[0]); no=N('ShaderNodeTexNoise'); no.inputs['Detail'].default_value=8; no.inputs['Roughness'].default_value=0.62; L(st.outputs[0],no.inputs['Vector']); r=N('ShaderNodeMapRange'); r.inputs[1].default_value=0.35; r.inputs[2].default_value=0.68; r.inputs[3].default_value=1-dirt; r.inputs[4].default_value=1.08; L(no.outputs[0],r.inputs[0])
    m2=N('ShaderNodeVectorMath'); m2.operation='SCALE'; L(mx.outputs[2],m2.inputs[0]); L(r.outputs[0],m2.inputs['Scale']); L(m2.outputs[0],b.inputs['Base Color'])
    ro=im('rough'); 
    if wet:
        p=N('ShaderNodeTexNoise'); p.inputs['Scale'].default_value=0.33; p.inputs['Detail'].default_value=5; L(g.outputs['Position'],p.inputs['Vector']); q=N('ShaderNodeMapRange'); q.inputs[1].default_value=0.50; q.inputs[2].default_value=0.60; L(p.outputs[0],q.inputs[0]); mr=N('ShaderNodeMix'); L(q.outputs[0],mr.inputs[0]); L(ro.outputs[0],mr.inputs[2]); mr.inputs[3].default_value=0.05; L(mr.outputs[0],b.inputs['Roughness'])
        dk=N('ShaderNodeMapRange'); dk.inputs[3].default_value=1; dk.inputs[4].default_value=0.45; L(q.outputs[0],dk.inputs[0]); m3=N('ShaderNodeVectorMath'); m3.operation='SCALE'; L(m2.outputs[0],m3.inputs[0]); L(dk.outputs[0],m3.inputs['Scale']); L(m3.outputs[0],b.inputs['Base Color'])
    else: L(ro.outputs[0],b.inputs['Roughness'])
    nm=N('ShaderNodeNormalMap'); nm.uv_map='metres'; nm.inputs[0].default_value=nor
    if wet: iv=N('ShaderNodeMapRange'); iv.inputs[3].default_value=nor; iv.inputs[4].default_value=0.05; L(q.outputs[0],iv.inputs[0]); L(iv.outputs[0],nm.inputs[0])
    L(im('nor').outputs[0],nm.inputs[1]); L(nm.outputs[0],b.inputs['Normal']); return m
def load(a,names=None):
    with D.libraries.load(PH+a+'/'+a+'.blend') as (f,t): t.objects=[o for o in f.objects if not names or o in names]
    return {o.name:o for o in t.objects if o and o.type=='MESH'}
kit=load('modular_urban_apartments_facade')
for o in kit.values(): o.matrix_world=o.matrix_basis.copy()
KM={m.name:m for m in D.materials}
# windows: real glass over a room; the frames take each building's paint
glass=D.materials.new('pane'); glass.use_nodes=True; n=glass.node_tree; b=n.nodes['Principled BSDF']; b.inputs['Roughness'].default_value=0.02; b.inputs['Base Color'].default_value=(0.012,0.016,0.018,1); tr=n.nodes.new('ShaderNodeBsdfTransparent'); tr.inputs[0].default_value=(0.75,0.8,0.78,1); mx=n.nodes.new('ShaderNodeMixShader'); fr=n.nodes.new('ShaderNodeFresnel'); fr.inputs[0].default_value=1.75; n.links.new(fr.outputs[0],mx.inputs[0]); n.links.new(tr.outputs[0],mx.inputs[1]); n.links.new(b.outputs[0],mx.inputs[2]); n.links.new(mx.outputs[0],n.nodes['Material Output'].inputs[0])
room=D.materials.new('room'); room.use_nodes=True; n=room.node_tree; b=n.nodes['Principled BSDF']; oi=n.nodes.new('ShaderNodeObjectInfo'); cr=n.nodes.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].color=(0.30,0.22,0.15,1); cr.color_ramp.elements[1].color=(0.35,0.37,0.36,1); e=cr.color_ramp.elements.new(0.5); e.color=(0.52,0.47,0.38,1); n.links.new(oi.outputs['Random'],cr.inputs[0]); n.links.new(cr.outputs[0],b.inputs['Base Color'])
lit=D.materials.new('ceiling lamp'); lit.use_nodes=True; n=lit.node_tree; em=n.nodes.new('ShaderNodeEmission'); em.inputs[0].default_value=(1,0.62,0.30,1); oi=n.nodes.new('ShaderNodeObjectInfo'); gt=n.nodes.new('ShaderNodeMath'); gt.operation='GREATER_THAN'; gt.inputs[1].default_value=0.66; ml=n.nodes.new('ShaderNodeMath'); ml.operation='MULTIPLY'; ml.inputs[1].default_value=16; n.links.new(oi.outputs['Random'],gt.inputs[0]); n.links.new(gt.outputs[0],ml.inputs[0]); n.links.new(ml.outputs[0],em.inputs[1]); n.links.new(em.outputs[0],n.nodes['Material Output'].inputs[0])
cloth=mat('curtain',col=(0.62,0.58,0.50),rough=0.9)
stone=lambda k,t,v: mat('trim '+k,'concrete_wall_008',2.2,t,0.6,v*2.1,dirt=0.35)
STY=[('red','large_red_bricks',1.4,(1,0.92,0.88),0.95,0.85,(0.95,0.88,0.76),1.25),('brown','brick_wall_006',2.2,(0.92,0.80,0.70),0.9,0.8,(0.62,0.50,0.40),1.0),('cream','brick_wall_006',2.2,(1.25,1.18,1.02),0.45,1.25,(1.0,0.94,0.84),1.35),('grey','concrete_wall_008',3.0,(1.0,0.96,0.9),0.5,1.9,(0.8,0.8,0.8),1.0),('dark','large_red_bricks',1.4,(0.62,0.50,0.46),0.7,0.62,(0.42,0.38,0.35),0.8)]
STY=[(k,mat('wall '+k,a,ti,tt,s,v),stone(k,tc,tv)) for k,a,ti,tt,s,v,tc,tv in STY]
def uvs(me):
    u=(me.uv_layers.get('metres') or me.uv_layers.new(name='metres')).data
    for p in me.polygons:
        a=max(range(3),key=lambda i:abs(p.normal[i]))
        for l in p.loop_indices: c=me.vertices[me.loops[l].vertex_index].co; u[l].uv=(c.y,c.z) if a==0 else (c.x,c.z) if a==1 else (c.x,c.y)
def cell(parts,style,origin,w=3,h=3,curtain=None,hasroom=True,depth=3.2):
    """one bay: scanned parts moved to the origin, plus the block behind them"""
    k,wall,trim=style; bm=bmesh.new(); mats=[wall,trim,glass,room,lit,cloth]; idx={m:i for i,m in enumerate(mats)}
    for nme in parts:
        o=kit[nme]; me=o.data.copy(); me.transform(Matrix.Translation(-Vector(origin))@o.matrix_world); iswall=nme.startswith('wall')
        for p in me.polygons:
            m=me.materials[p.material_index]; nm=m.name if m else ''
            if 'glass' in nm: q=2
            elif iswall: q=0 if (abs(p.center.y)<0.012 and p.normal.y<-0.9) else 1
            elif 'objects' in nm: 
                if m not in idx: idx[m]=len(mats); mats.append(m)
                q=idx[m]
            else: q=1
            p.material_index=q
        bm.from_mesh(me); D.meshes.remove(me)
    def quad(v,m): f=bm.faces.new([bm.verts.new(c) for c in v]); f.material_index=m
    d=depth; quad([(0,0,0),(0,d,0),(0,d,h),(0,0,h)][::-1],0); quad([(w,0,0),(w,d,0),(w,d,h),(w,0,h)],0); quad([(0,0,h),(0,d,h),(w,d,h),(w,0,h)][::-1],1); quad([(0,0,0),(0,d,0),(w,d,0),(w,0,0)],1); quad([(0,d,0),(w,d,0),(w,d,h),(0,d,h)][::-1],0)
    if hasroom:
        for x,e in ((0,-0.03),(w,0.03)):
            for y0,y1,z0,z1 in ((0.25,d,0,0.26),(0.25,d,h-0.22,h),(0.25,0.55,0.26,h-0.22),(d-0.3,d,0.26,h-0.22),(d*.5,d*.5+.16,0.26,h-0.22)): v=[(x+e,y0,z0),(x+e,y1,z0),(x+e,y1,z1),(x+e,y0,z1)]; quad(v if x else v[::-1],1); quad([(x,y0,z1),(x+e,y0,z1),(x+e,y1,z1),(x,y1,z1)],1); quad([(x,y0,z0),(x+e,y0,z0),(x+e,y1,z0),(x,y1,z0)],1)
        a,z0,z1,y0,y1=0.12,0.12,h-0.14,0.02,d-0.1; quad([(a,y0,z0),(a,y1,z0),(a,y1,z1),(a,y0,z1)],3); quad([(w-a,y0,z0),(w-a,y1,z0),(w-a,y1,z1),(w-a,y0,z1)],3); quad([(a,y1,z0),(w-a,y1,z0),(w-a,y1,z1),(a,y1,z1)],3); quad([(a,y0,z0),(a,y1,z0),(w-a,y1,z0),(w-a,y0,z0)],3); quad([(a,y0,z1),(a,y1,z1),(w-a,y1,z1),(w-a,y0,z1)],3); quad([(1.2,1.4,z1-.05),(1.8,1.4,z1-.05),(1.8,2.0,z1-.05),(1.2,2.0,z1-.05)],4)
        if curtain:
            for x0,x1 in curtain:
                N=26; top=[bm.verts.new((x0+(x1-x0)*i/N,0.36+0.045*math.sin(i*1.9)+0.02*math.sin(i*0.7),2.7)) for i in range(N+1)]; bot=[bm.verts.new((v.co.x,v.co.y*1.05,0.15)) for v in top]
                for i in range(N): f=bm.faces.new((top[i],top[i+1],bot[i+1],bot[i])); f.material_index=5; f.smooth=True
    me=D.meshes.new('cell'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in mats]; uvs(me); return me
C={}
for st in STY:
    k=st[0]; T={}
    for v in ('centered_large_01','centered_large_02','centered_double_01','centered_double_02','centered_small_01','centered_small_02','centered_large_03','centered_double_03','centered_small_03'):
        w=kit['wall_window_'+v]; o=w.matrix_world.translation; bb=[w.matrix_world@Vector(c) for c in w.bound_box]; org=(min(c.x for c in bb),0,min(c.z for c in bb))
        for j,cu in enumerate((None,[(0.4,0.95),(2.05,2.6)],[(0.4,1.5)])): T[v,j]=cell(['wall_window_'+v,'window_'+v],st,org,curtain=cu)
    for v in ('door_centered_large_01','door_centered_small_01'):
        w=kit['wall_'+v]; bb=[w.matrix_world@Vector(c) for c in w.bound_box]; T[v]=cell(['wall_'+v,v],st,(min(c.x for c in bb),0,0))
    T['blank']=cell(['wall_standard_standard_01'],st,(-3,0,0),hasroom=False)
    for v in ('centered_small_02','centered_double_02','centered_large_02'):      # thinner bays for the fixed walls
        w=kit['wall_window_'+v]; bb=[w.matrix_world@Vector(c) for c in w.bound_box]
        for j,cu in enumerate((None,[(0.4,0.95),(2.05,2.6)],[(0.4,1.5)])): T['thin',v,j]=cell(['wall_window_'+v,'window_'+v],st,(min(c.x for c in bb),0,min(c.z for c in bb)),curtain=cu,depth=2.15)
    for nme,h in (('crown_standard_standard_01',0.75),('base_standard_01',0.75),('cornice_standard_standard_01',0.2)): bb=[kit[nme].matrix_world@Vector(c) for c in kit[nme].bound_box]; T[nme.split('_')[0]]=cell([nme],st,(-3,0,min(c.z for c in bb)),h=h,hasroom=False,depth=3.2 if nme[0]=='c' and nme[1]=='r' else 0.3)
    C[k]=T
cells=[]     # (object, building, column, floor, side)
city=D.collections.new('city'); S.collection.children.link(city)
def put(me,M,tag=None,col=city): o=D.objects.new(me.name,me); col.objects.link(o); o.matrix_world=M; (cells.append((o,)+tag) if tag else None); return o
HALF=10.5
def building(b,side,y0,cols,floors,k):
    T=C[k]; r=random.Random(b*17+3); up=r.choice(('centered_large','centered_double','centered_small')); alt=r.choice((None,'centered_small','centered_double')); R=Matrix.Rotation(math.radians(-90 if side>0 else 90),4,'Z'); door=r.randrange(cols)
    for c in range(cols):
        # along the wall, left to right as seen from the street
        yy=y0+(cols-c)*3 if side>0 else y0+c*3
        for f in range(floors):
            if f==0: me=T['door_centered_large_01' if r.random()<0.4 else 'door_centered_small_01'] if c==door else T['centered_large_01',r.randrange(3)]
            else: v=(alt if alt and c in(0,cols-1) else up)+('_01' if f==1 else '_03' if f==floors-1 else '_02'); me=T[v,r.randrange(3)]
            put(me,Matrix.Translation((side*HALF,yy,0.6+f*3))@R,(b,c,f,side))
        put(T['base'],Matrix.Translation((side*(HALF-0.02),yy,-0.1))@R,(b,c,-1,side)); put(T['cornice'],Matrix.Translation((side*(HALF-0.03),yy,3.55))@R,(b,c,1,side)); put(T['crown'],Matrix.Translation((side*HALF,yy,0.6+floors*3))@R,(b,c,floors,side))
tar=mat('tar','asphalt_02',3,(0.42,0.41,0.40),0.3,0.42,dirt=.65); steel=mat('roof steel','concrete_wall_008',2,(0.55,0.58,0.6),0.3,1.0)
def box(x,y,z,m): bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(x,y,z),verts=bm.verts); me=D.meshes.new('box'); bm.to_mesh(me); bm.free(); me.materials.append(m); uvs(me); return me
def shape(L):
    # L: (kind,(x,y,z of the middle),(sizes),material)
    bm=bmesh.new(); ms=[]
    for kind,c,s,m in L:
        if m not in ms: ms.append(m)
        n0=len(bm.faces)
        if kind=='box': v=bmesh.ops.create_cube(bm,size=1)['verts']; bmesh.ops.scale(bm,vec=s,verts=v)
        else: v=bmesh.ops.create_cone(bm,cap_ends=True,segments=20,radius1=s[0],radius2=s[1],depth=s[2])['verts']
        bmesh.ops.translate(bm,vec=c,verts=v); bm.faces.ensure_lookup_table()
        for f in bm.faces[n0:]: f.material_index=ms.index(m); f.smooth=kind!='box' and abs(f.normal.z)<.9
    me=D.meshes.new('roof'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in ms]; uvs(me); return me
cop=mat('coping','concrete_wall_008',2,(.75,.72,.68),.4,1.3); wood=mat('tank wood','brick_wall_006',5,(.42,.27,.17),.7,.7); galv=mat('galvanised','concrete_wall_008',1.2,(.72,.76,.8),.15,1.5,metal=.6); hole=mat('dark',col=(.01,.01,.012),rough=.6); pane=mat('sky pane',col=(.05,.08,.1),rough=.05)
PAR=shape([('box',(0,0,0),(.3,3,.9),cop),('box',(0,0,.48),(.42,3,.08),steel)]); PARX=shape([('box',(0,0,0),(14.4,.3,.9),cop),('box',(0,0,.48),(14.4,.42,.08),steel)])
TANK=shape([('box',(x,y,1.5),(.18,.18,3),steel) for x in(-1.1,1.1) for y in(-1.1,1.1)]+[('box',(0,0,2.95),(2.9,2.9,.16),steel),('box',(0,1.1,1.4),(2.2,.1,.1),steel),('box',(0,-1.1,1.4),(2.2,.1,.1),steel),('cyl',(0,0,4.8),(1.6,1.5,3.5),wood),('cyl',(0,0,7.1),(1.75,.08,1.1),steel)]+[('cyl',(0,0,3.4+i*.65),(1.63,1.62,.07),steel) for i in range(5)])
AC=[shape([('box',(0,0,.75),(2.6,1.5,1.2),galv),('box',(0,0,.08),(2.8,1.7,.16),steel)]+[('cyl',(x,0,1.4),(.52,.52,.12),steel) for x in(-.62,.62)]+[('cyl',(x,0,1.44),(.45,.45,.1),hole) for x in(-.62,.62)]+[('box',(0,-.76,.35+i*.13),(2.3,.03,.05),steel) for i in range(6)]),shape([('box',(0,0,1.0),(1.7,1.7,1.7),galv),('cyl',(0,0,2.0),(.7,.6,.35),steel),('cyl',(0,0,2.13),(.55,.55,.12),hole),('box',(1.9,0,.7),(2.4,.6,.6),galv),('box',(0,.87,1),(1.3,.04,1.1),hole)])]
VENT=shape([('cyl',(0,0,.5),(.16,.16,1),galv),('cyl',(0,0,1.1),(.34,.1,.28),galv),('cyl',(.7,.2,.3),(.09,.09,.6),steel)]); SKY=shape([('box',(0,0,.2),(2.6,1.5,.4),cop),('box',(0,0,.42),(2.4,1.3,.06),pane),('box',(0,0,.46),(.07,1.4,.05),steel),('box',(.6,0,.46),(.07,1.4,.05),steel),('box',(-.6,0,.46),(.07,1.4,.05),steel)]); PIPE=shape([('box',(0,0,.25),(4.6,.22,.22),galv)]+[('box',(x,0,.1),(.12,.4,.2),steel) for x in(-1.8,0,1.8)])
def bulk(b,side,y0,cols,floors,k):
    st=[s for s in STY if s[0]==k][0]; bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); w,d,h=3,14.3,floors*3+0.55; bmesh.ops.scale(bm,vec=(d,w,h),verts=bm.verts); me=D.meshes.new('bulk'); bm.to_mesh(me); bm.free(); me.materials.append(st[1]); me.materials.append(tar); [setattr(p,'material_index',int(p.normal.z>0.9)) for p in me.polygons]; uvs(me)
    for c in range(cols): o=put(me,Matrix.Translation((side*(HALF+3.3+d/2),y0+c*3+1.5+(.7 if c==0 else -.7 if c==cols-1 else 0),h/2))); o['bulk']=b; o['s']=side; o['ay']=y0+c*3+1.5
    # both ends get windows, since the avenue rolls over and shows them; tar and clutter on the roof
    ew=('centered_small_02','centered_double_02','centered_large_02')[b%3]
    for end in (0,1):
        for c in range(5):
            for f in range(0,floors): 
                x=HALF+3.3+c*3; M=Matrix.Translation((x if side>0 else -x-3,y0+0.02,0.6+f*3)) if end==0 else Matrix.Translation((x+3 if side>0 else -x,y0+cols*3-0.02,0.6+f*3))@Matrix.Rotation(math.pi,4,'Z')
                q=put(C[k]['thin',ew,(c*2+f+b)%3],M); q['ay']=y0+(cols*3-1.5 if end else 1.5); q['bulk']=b; q['s']=side
    # windows underneath too: the avenue rolls right over and shows its underside
    for c in range(cols):
        for x in range(5): q=put(C[k]['thin',ew,(c+x*2)%3],Matrix.Translation(((HALF+3.2+x*3) if side>0 else -(HALF+6.2+x*3),y0+c*3+3,-0.05))@Matrix.Rotation(math.radians(90),4,'X')); q['ay']=y0+c*3+1.5; q['bulk']=b; q['s']=side
    # a second wall of windows behind the moving bays, so nothing bare shows when they slide away
    for c in range(cols):
        for f in range(0,floors): q=put(C[k]['thin',ew,(c+f*2)%3],Matrix.Translation((side*(HALF+3.25),y0+(cols-c if side>0 else c)*3,0.6+f*3))@Matrix.Rotation(math.radians(-90*side),4,'Z')); q['ay']=y0+(cols-1-c if side>0 else c)*3+1.5; q['bulk']=b; q['s']=side
    for c in range(cols):
        for f in range(0,floors): q=put(C[k]['thin','centered_small_02',(c*2+f)%3],Matrix.Translation((side*(HALF+3.3+d+0.7),y0+c*3+(0 if side>0 else 3),0.6+f*3))@Matrix.Rotation(math.radians(90*side),4,'Z')); q['ay']=y0+c*3+1.5; q['bulk']=b; q['s']=side
    r2=random.Random(b)
    ex=lambda me,x,y,z=0,a=0: [q.__setitem__(n,v) for q in [put(me,Matrix.Translation((side*(HALF+x),y0+y,floors*3+0.55+z))@Matrix.Rotation(a,4,'Z'))] for n,v in (('bulk',b),('s',side))]
    W=cols*3
    for x0 in (3.4,17.9): [ex(PAR,x0,c*3+1.5,.45) for c in range(cols)]
    for y in (.15,W-.15): ex(PARX,10.6,y,.45)
    if b%2: ex(TANK,6.5+r2.random()*8,3+r2.random()*(W-6))
    for n in range(7): ex(r2.choice(AC),5+r2.random()*11,1.6+r2.random()*(W-3.2),0,r2.randrange(4)*math.pi/2)
    for n in range(6): ex(r2.choice((VENT,VENT,SKY,PIPE)),4.6+r2.random()*12,1.4+r2.random()*(W-2.8),0,r2.randrange(2)*math.pi/2)
    for n in range(2):
        w2,d2,h2=r2.choice(((2.6,3.4,2.4),(1.4,1.4,1.1),(2.0,1.0,1.5),(3.2,2.2,2.8))); me=box(w2,d2,h2,r2.choice((st[1],steel,tar))); q=put(me,Matrix.Translation((side*(HALF+4+w2+r2.random()*10),y0+2+r2.random()*(cols*3-5),h+h2/2))); q['bulk']=b; q['s']=side
b=0
for side in (-1,1):
    y=-24
    while y<290: cols=rnd.choice((4,5,6,7)); fl=rnd.choice((5,6,6,7,8,10)) if y<120 else rnd.choice((6,7,8,9)); k=STY[(b*2+(side>0)+b//3)%5][0]; building(b,side,y,cols,fl,k); bulk(b,side,y,cols,fl,k); y+=cols*3; b+=1
# street: slabs of road and pavement, thick enough to show their edges
road=mat('road','asphalt_02',4,(0.62,0.64,0.68),0.4,0.62,dirt=0.35,wet=1); pave=mat('pavement','concrete_pavement',3,(1,0.98,0.94),0.6,0.95,dirt=0.4,wet=1); under=mat('under','concrete_wall_008',2.5,(0.6,0.52,0.44),0.8,0.7)
paint=mat('road paint',col=(0.62,0.60,0.54),rough=0.55); kerb=mat('kerb','concrete_wall_008',2,(0.8,0.8,0.8),0.4,0.9)
ground=[]
def slab(x0,x1,y0,y1,z,top,t=1.2):
    bm=bmesh.new(); r=bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(x1-x0,y1-y0,t),verts=bm.verts); bmesh.ops.translate(bm,vec=(0,0,-t/2),verts=bm.verts)
    me=D.meshes.new('slab'); bm.to_mesh(me); bm.free(); me.materials.append(top); me.materials.append(under); me.materials.append(kerb)
    for p in me.polygons: p.material_index=0 if p.normal.z>0.9 else 1
    uvs(me)
    for l in me.uv_layers['metres'].data: l.uv=(l.uv[0]+(x0+x1)/2,l.uv[1]+(y0+y1)/2)
    o=put(me,Matrix.Translation(((x0+x1)/2,(y0+y1)/2,z))); ground.append(o); return o
for j in range(-10,98):
    y=j*3
    for i in range(4): slab(-6+i*3,-3+i*3,y,y+3,0,road)
    for s in (-1,1): slab(*sorted((s*6.18,s*HALF)),y,y+3,0.16,pave); k=slab(*sorted((s*6,s*6.18)),y,y+3,0.165,kerb)
def strip(x,y,w,l): me=D.meshes.new('paint'); me.from_pydata([(-w/2,-l/2,0),(w/2,-l/2,0),(w/2,l/2,0),(-w/2,l/2,0)],[],[(0,1,2,3)]); me.materials.append(paint); ground.append(put(me,Matrix.Translation((x,y,0.006))))
for j in range(-3,22): strip(0,j*9+1.5,0.12,2.6)
# things that stand in a street
def root(M): e=D.objects.new('root',None); city.objects.link(e); e.matrix_world=M; e['root']=1; return e
def under_root(M,L):
    e=root(M); out=[]
    for me,m in L: o=D.objects.new(me.name,me); city.objects.link(o); o.parent=e; o.matrix_local=m; out.append(o)
    return out
def prop(objs,M,s=1): return under_root(M,[(o.data,Matrix.Scale(s,4)@o.matrix_basis) for o in objs])
def have(a): return os.path.exists(PH+a+'/'+a+'.blend')
P={a:list(load(a).values()) for a in ('fire_hydrant','street_lamp_01','metal_trash_can','trashbag','covered_car','utility_box_01','water_manhole_cover','tree_small_02','modular_fire_escape') if have(a)}
with D.libraries.load(ROOT+'/car/files/bmw27/bmw27_gpu.blend') as (f,t): t.objects=[o for o in f.objects if not any(x in o for x in ('Light','Floor','Roundel','Camera','Rig','Cube'))]
car=[o for o in t.objects if o]; tmp=D.collections.new('carsrc'); S.collection.children.link(tmp); [tmp.objects.link(o) for o in car]; bpy.context.view_layer.update()
dg=bpy.context.evaluated_depsgraph_get(); verts=[]; parts=[]
for i in dg.object_instances:
    o=i.object
    if o.type=='MESH' and (o.original in car or (i.parent and i.parent.original in car)) and not any(x in o.name for x in ('Roundel','plate')): me=D.meshes.new_from_object(o); parts.append((me,i.matrix_world.copy()))

seen=set(); keep=[]
for me,M in parts:
    c=M@(sum((Vector(v.co) for v in me.vertices),Vector())/max(1,len(me.vertices))); key=(len(me.vertices),round(c.x,2),round(c.y,2),round(c.z,2))
    if -2.7<c.x<3.8 and abs(c.y)<1.45 and -0.2<c.z<2.1 and key not in seen: seen.add(key); keep.append((me,M))
parts=keep; print('@ car parts',len(parts),sorted((round(c[1],1),round(c[2],1)) for c in seen)[:12]); paints=[('taxi',(0.80,0.42,0.02)),('black',(0.012,0.013,0.016)),('silver',(0.42,0.44,0.46)),('white',(0.72,0.72,0.70)),('blue',(0.02,0.05,0.13)),('red',(0.22,0.012,0.012))]; CARS=[]
for nme,c in paints:
    m=D.materials.new('paint '+nme); m.use_nodes=True; q=m.node_tree.nodes['Principled BSDF']; q.inputs['Base Color'].default_value=(*c,1); q.inputs['Roughness'].default_value=0.32; q.inputs['Metallic'].default_value=0.35 if nme in('silver','blue') else 0; q.inputs['Coat Weight'].default_value=1; q.inputs['Coat Roughness'].default_value=0.03; L=[]
    for me,M in parts:
        if any(x and x.name.startswith('CarShell') for x in me.materials): me=me.copy(); [me.materials.__setitem__(i,m) for i,x in enumerate(me.materials) if x and x.name.startswith('CarShell')]
        L.append((me,M))
    CARS.append(L)
[D.objects.remove(o) for o in car]
def parked(L,x,y,flip): 
    M=Matrix.Translation((x,y,0.0))@Matrix.Rotation(math.radians(90 if flip else -90),4,'Z'); s=Matrix.Scale(0.76,4)@Matrix.Translation((-0.55,0,0.02)); return under_root(M,[(me,s@m) for me,m in L])
props=[]
for s in (-1,1):
    y=-20+3*s
    while y<130:
        y+=rnd.uniform(5.2,7.5)
        if rnd.random()<0.80: 
            if rnd.random()<0.1 and 'covered_car' in P: props.append(prop(P['covered_car'],Matrix.Translation((s*4.9,y,0))))
            else: props.append(parked(rnd.choice(CARS),s*4.9,y,s>0))
props.append(parked(CARS[0],1.6,46,True)); props.append(parked(CARS[1],-1.5,33,False))
def one(a,x,y,rot=0,s=1,z=0.16): a in P and props.append(prop(P[a],Matrix.Translation((x,y,z))@Matrix.Rotation(rot,4,'Z'),s))
for j in range(-1,8):
    for s in (-1,1): one('street_lamp_01',s*6.7,j*21+(9 if s>0 else 0),0 if s>0 else math.pi,1.25)
for j in range(0,14): s=1 if j%2 else -1; 74<j*10.5+4<97 or one('tree_small_02',s*7.0,j*10.5+4,rnd.random()*6,rnd.uniform(1.0,1.3))
for x,y,a in ((7.0,12,'fire_hydrant'),(-7.1,39,'fire_hydrant'),(-9.4,9,'metal_trash_can'),(-9.3,10.1,'metal_trash_can'),(9.4,24,'metal_trash_can'),(9.3,25.3,'trashbag'),(9.0,26,'trashbag'),(-9.2,30,'trashbag'),(9.9,40,'utility_box_01')): one(a,x,y,rnd.random()*6 if 'bag' in a else (-math.pi/2 if x>0 else math.pi/2))
one('water_manhole_cover',1.3,8,0,1,-0.035); one('water_manhole_cover',-1.8,27,1,1,-0.035)
if 'modular_fire_escape' in P:
    F={o.name.replace('modular_fire_escape_',''):o for o in P['modular_fire_escape']}
    for b0 in sorted({c[1] for c in cells}):
        B=[c for c in cells if c[1]==b0]; side=B[0][4]; cols=max(c[2] for c in B)+1; fl=max(c[3] for c in B)
        if b0%2==0 or fl>10: continue
        c0=[c for c in B if c[2]==max(0,cols//2-1) and c[3]==1][0][0].matrix_world
        for f in range(1,fl-1):
            for nme in ('platform_middle','railing_middle','stairs'):
                if nme=='stairs' and f==fl-2: continue
                o=F[nme]; z={'platform_middle':-3.35,'railing_middle':-4.12,'stairs':0.95}[nme]; q=put(o.data,c0@Matrix.Translation((3.0,-0.72,(f-1)*3+z+(0.0 if nme!='stairs' else 0.72)))@o.matrix_basis); cells.append((q,b0,cols//2,f,side))
print('@ objects',len(S.collection.all_objects),'cells',len(cells),'faces of view',sum(len(o.data.polygons) for o in S.collection.all_objects if o.type=='MESH')//1000,'k')
for o,b,c,f,s in cells: o['b'],o['c'],o['f'],o['s']=b,c,f,s
for o in ground: o['g']=1
for i,p in enumerate(props):
    for o in p: o['p']=i
# a trace of haze in the air
bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(400,700,260),verts=bm.verts); me=D.meshes.new('air'); bm.to_mesh(me); bm.free(); a=D.materials.new('air'); a.use_nodes=True; n=a.node_tree; n.nodes.remove(n.nodes['Principled BSDF']); v=n.nodes.new('ShaderNodeVolumeScatter'); v.inputs['Density'].default_value=0.0016; v.inputs['Anisotropy'].default_value=0.55; v.inputs['Color'].default_value=(0.95,0.97,1,1); n.links.new(v.outputs[0],n.nodes['Material Output'].inputs['Volume']); me.materials.append(a); o=put(me,Matrix.Translation((0,150,100))); o.name='air'
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/avenue.blend')
