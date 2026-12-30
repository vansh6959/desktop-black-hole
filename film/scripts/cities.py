# Two whole city districts built from the same scanned parts, for the collision. Towers are stacks of separate floors.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import ROOT
src=open(ROOT+'/scripts/avenue.py').read()
def part(a,b): i=src.index(a); return src[i:src.index(b,i)]
exec(part('import sys','b=0\nfor side in (-1,1)'))
exec(part('road=mat(','ground=[]')); exec(part('def root(M)','def parked('))
rnd=random.Random(11)
# dirt and lamps belong to the thing they are on, so nothing swims when it moves
for m in D.materials:
    if not m.use_nodes: continue
    n=m.node_tree
    for l in list(n.links):
        if l.from_node.type=='NEW_GEOMETRY' and l.from_socket.name=='Position':
            if m.name in('road','pavement'): u=n.nodes.new('ShaderNodeUVMap'); u.uv_map='metres'; n.links.new(u.outputs[0],l.to_socket)
            else: tc=n.nodes.new('ShaderNodeTexCoord'); oi=n.nodes.new('ShaderNodeObjectInfo'); mu=n.nodes.new('ShaderNodeMath'); mu.operation='MULTIPLY'; mu.inputs[1].default_value=300; ad=n.nodes.new('ShaderNodeVectorMath'); n.links.new(oi.outputs['Random'],mu.inputs[0]); n.links.new(tc.outputs['Object'],ad.inputs[0]); n.links.new(mu.outputs[0],ad.inputs[1]); n.links.new(ad.outputs[0],l.to_socket)
for m,thr in ((room,None),(lit,.60)):
    n=m.node_tree
    for l in list(n.links):
        if l.from_node.type=='OBJECT_INFO': to=l.to_socket; a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='rnd'; s=n.nodes.new('ShaderNodeMath'); f=n.nodes.new('ShaderNodeMath'); f.operation='FRACT'; n.links.new(a.outputs['Fac'],s.inputs[0]); n.links.new(l.from_socket,s.inputs[1]); n.links.new(s.outputs[0],f.inputs[0]); n.links.new(f.outputs[0],to)
def fuse(L,name):
    """many (mesh, matrix) -> one mesh; every piece keeps its own random number"""
    bm=bmesh.new(); rl=bm.faces.layers.float.new('rnd'); ms=[]
    for me,M in L:
        c=me.copy(); c.transform(M); mp=[]
        for m in c.materials:
            if m not in ms: ms.append(m)
            mp.append(ms.index(m))
        for p in c.polygons: p.material_index=mp[p.material_index]
        n0=len(bm.faces); bm.from_mesh(c); D.meshes.remove(c); bm.faces.ensure_lookup_table(); q=rnd.random(); rl=bm.faces.layers.float['rnd']
        for f in bm.faces[n0:]: f[rl]=q
    me=D.meshes.new(name); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in ms]; return me
T_=Matrix.Translation; RZ=lambda d:Matrix.Rotation(math.radians(d),4,'Z')
# modern curtain-wall bays: metal fins, spandrel, glass, a lit room behind
def gbay(metal,w=3,h=3,lobby=False):
    bm=bmesh.new(); ms=[metal,glass,room,lit]
    def bx(x0,x1,y0,y1,z0,z1,m): v=bmesh.ops.create_cube(bm,size=1)['verts']; bmesh.ops.scale(bm,vec=(x1-x0,y1-y0,z1-z0),verts=v); bmesh.ops.translate(bm,vec=((x0+x1)/2,(y0+y1)/2,(z0+z1)/2),verts=v); [setattr(f,'material_index',m) for f in {f for a in v for f in a.link_faces}]
    def quad(v,m): f=bm.faces.new([bm.verts.new(c) for c in v]); f.material_index=m
    for x in ((0,) if lobby else (0,1.5)): bx(x-.05,x+.05,-.22,.1,0,h,0)
    bx(0,w,-.04,.14,0,.42 if not lobby else .12,0); bx(0,w,-.09,.1,h-.16,h,0); bx(0,w,0,.08,1.45,1.49,0) if not lobby else None
    quad([(0,.03,.4),(w,.03,.4),(w,.03,h-.16),(0,.03,h-.16)],1); d=2.1; z0,z1=.1,h-.14
    quad([(0,.15,z0),(0,d,z0),(0,d,z1),(0,.15,z1)],2); quad([(w,.15,z0),(w,d,z0),(w,d,z1),(w,.15,z1)],2); quad([(0,d,z0),(w,d,z0),(w,d,z1),(0,d,z1)],2); quad([(0,.15,z0),(0,d,z0),(w,d,z0),(w,.15,z0)],2); quad([(0,.15,z1),(0,d,z1),(w,d,z1),(w,.15,z1)],2)
    for x in (.5,1.9): quad([(x,.8,z1-.04),(x+.6,.8,z1-.04),(x+.6,1.4,z1-.04),(x,1.4,z1-.04)],3)
    me=D.meshes.new('gbay'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in ms]; uvs(me); return me
bronze=mat('bronze',col=(.10,.075,.05),rough=.35,metal=.8); silver=mat('silver fin',col=(.45,.47,.5),rough=.3,metal=.9); inside=mat('inside','concrete_wall_008',3,(.7,.66,.6),.5,1.1)
def ring(bayf,n,pier,name):
    """one storey: n bays a side, square, middle at 0,0; bayf(side,i) gives a bay"""
    W=n*3+3; L=[]
    for s in range(4):
        for i in range(n): L.append((bayf(s,i),RZ(s*90)@T_((-W/2+1.5+i*3,-W/2,0))))
        L.append((pier,RZ(s*90)@T_((-W/2+.75,-W/2+.75,1.5))))
    L.append((box(W-4.2,W-4.2,2.98,inside),T_((0,0,1.5)))); L.append((box(W-.5,W-.5,.16,inside),T_((0,0,.08)))); return fuse(L,name)
FL={}; KINDS=[s[0] for s in STY]+['bronze','silver']
for ki,k in enumerate(KINDS):
    for n in (6,4):
        for v in range(2):
            if k in C:
                st=STY[ki]; w=(('centered_small_02','centered_double_02'),('centered_double_02','centered_large_02'),('centered_large_02','centered_small_02'))[ki%3][v]; pier=box(1.52,1.52,3,st[1]); FL[k,n,v]=ring(lambda s,i:C[k]['thin',w,rnd.randrange(3)],n,pier,f'floor {k}')
            elif v==0: g=gbay(bronze if k=='bronze' else silver); pier=box(1.5,1.5,3,D.materials['bronze'] if k=='bronze' else silver); FL[k,n,0]=FL[k,n,1]=ring(lambda s,i:g,n,pier,f'floor {k}')
    lob=gbay(bronze if ki%2 else silver,lobby=True); FL[k,'shop']=ring(lambda s,i:lob if (i+s)%3 or k not in C else C[k]['thin','centered_large_02',0],6,box(1.55,1.55,3,STY[ki][2] if k in C else inside),f'shops {k}')
    # belt of carved stone, and the cap: cornice, parapet, tar, clutter
    tr=STY[ki][2] if k in C else (bronze if k=='bronze' else silver); FL[k,'belt']={n:fuse([(box(n*3+3.5,n*3+3.5,.22,tr),T_((0,0,0))),(box(n*3+3.25,n*3+3.25,.5,tr),T_((0,0,-.3)))],'belt') for n in (6,4)}
    for n in (6,4):
        W=n*3+3; L=[(box(W-.1,W-.1,.3,tar),T_((0,0,.1)))]
        for s in range(4):
            L.append((box(W+.7,.55,.3,tr),RZ(s*90)@T_((0,-W/2,-.05)))); L.append((box(W+.3,.4,1.0,tr),RZ(s*90)@T_((0,-W/2+.1,.6))))
            L+=[(box(.22,.42,.42,tr),RZ(s*90)@T_((-W/2+.5+i*.98,-W/2-.12,-.4))) for i in range(int(W))]
        for q in range(9 if n==6 else 5): L.append((rnd.choice(AC+[VENT,SKY,PIPE]),T_((rnd.uniform(-W/2+3,W/2-3),rnd.uniform(-W/2+3,W/2-3),.25))@RZ(rnd.randrange(4)*90)))
        L.append((box(4,3.4,2.8,STY[ki][1] if k in C else inside),T_((rnd.uniform(-3,3),rnd.uniform(-3,3),1.6)))); k in C and L.append((TANK,T_((W/2-3.6,W/2-3.8,.2)))); FL[k,'cap',n]=fuse(L,'cap')
print('@ faces per floor',{k:len(m.polygons) for k,m in FL.items() if k[1]==6 and k[2]==0})
# cars and street things as single meshes
def oneobj(L,name):
    ob=[]; 
    for me,M in L: o=D.objects.new('t',me.copy()); S.collection.objects.link(o); o.data.transform(M); ob.append(o)
    with bpy.context.temp_override(active_object=ob[0],object=ob[0],selected_objects=ob,selected_editable_objects=ob): bpy.ops.object.join()
    me=ob[0].data; me.name=name; D.objects.remove(ob[0]); return me
sc=Matrix.Scale(.76,4)@T_((-.55,0,.02)); CM=[oneobj([(me,sc@m) for me,m in L],'car') for L in CARS]
PM={a:oneobj([(o.data,o.matrix_basis.copy()) for o in P[a]],a) for a in ('street_lamp_01','tree_small_02','fire_hydrant','utility_box_01') if a in P}
objs=0
def add(me,M,**kw):
    global objs; o=D.objects.new(me.name,me); city.objects.link(o); o.matrix_world=M; objs+=1
    for a,v in kw.items(): o[a]=v
    return o
def tile(x0,x1,y0,y1,z,m,t=1.4):
    me=box(x1-x0,y1-y0,t,under); me.materials.append(m)
    for p in me.polygons: p.material_index=int(p.normal.z>.9)
    for l in me.uv_layers['metres'].data: l.uv=(l.uv[0]+(x0+x1)/2,l.uv[1]+(y0+y1)/2)
    return me,T_(((x0+x1)/2,(y0+y1)/2,z-t/2))
PIT=44; ROWS=[-198,-154,-110,-66,-22,22,66,110,154,198]; RY=range(-3,11)
dash=box(.14,3,.02,paint); bar=box(.55,4,.02,paint); edge=box(.12,11,.02,paint); far1=None
for ci in (0,1):
    r=random.Random(70+ci); tid=0
    for x in ROWS:
        for j in RY:
            y=j*PIT; k=r.choice(KINDS+['bronze','silver','cream']); n=r.choice((17,21,24,27,30,33,35,35)) if abs(x)>30 else r.choice((22,26,29,32,34,35)); sb=r.choice((0,0,.55,.7,.8)); v=r.randrange(2); cut=int(n*sb) if sb else 99; kw=dict(ci=ci,tid=ci*1000+tid,cx=x,cy=y,n=n); tid+=1
            for f in range(n):
                w=4 if f>=cut else 6; me=FL[k,'shop'] if f==0 else FL[k,w,v if f%9 else 1-v]; add(me,T_((x,y,.16+f*3))@RZ(90*r.randrange(4) if f else 0),kind='floor',f=f,**kw)
                if f in(1,3) or f==cut or (k in C and f%9==0 and f): add(FL[k,'belt'][w if f!=cut else 6],T_((x,y,.16+f*3)),kind='floor',f=f,**kw)
            if cut<99: add(FL[k,'cap',6],T_((x,y,.16+cut*3-.02)),kind='floor',f=cut-1,**kw) if n-cut<3 else None
            add(FL[k,'cap',4 if cut<n else 6],T_((x,y,.16+n*3)),kind='floor',f=n-1,**kw)
            me,M=tile(x-13,x+13,y-13,y+13,.16,pave); add(me,M,kind='g',ci=ci)
            for a in range(4):
                for b in range(4):
                    x0,y0=x-22+a*11,y-22+b*11
                    if abs(x)<30 or not(a in(1,2) and b in(1,2)): me,M=tile(x0,x0+11,y0,y0+11,0,road); add(me,M,kind='g',ci=ci)
    for x in (-88,-44,0,44,88):
        for y in range(RY[0]*PIT-22,RY[-1]*PIT+22,11): add(dash,T_((x,y+3,.01)),kind='g',ci=ci); [add(edge,T_((x+e,y+5.5,.01)),kind='g',ci=ci) for e in(-3.6,3.6)] if abs(x)<50 else None
        for j in RY:
            for s in(-1,1): 
                for q in range(-7,8): add(bar,T_((x+q*1.15,j*PIT+22+s*7,.012)),kind='g',ci=ci) if abs(x)<50 else None
    for x in (-44,0,44):
        for s in(-1,1):
            y=-120.
            while y<330:
                y+=r.uniform(5.4,9)
                if abs((y-22)%PIT-0)<8 or abs((y-22)%PIT-PIT)<8: continue
                if r.random()<.85: add(r.choice(CM),T_((x+s*7.6,y,0))@RZ(90 if s>0 else -90),kind='g',ci=ci)
            y=-120.
            while y<330: y+=r.uniform(11,34); add(r.choice(CM+[CM[0]]*3),T_((x+s*1.9,y,0))@RZ(90 if s>0 else -90),kind='car',ci=ci,v=s*(6+r.random()*4)*1.)
            for j in RY:
                for q,a in ((-9,'street_lamp_01'),(9,'street_lamp_01'),(-4,'tree_small_02'),(3,'tree_small_02')): a in PM and add(PM[a],T_((x+s*9.5,j*PIT+q,.16))@RZ((0 if s>0 else 180) if 'lamp' in a else r.random()*360)@Matrix.Scale(1.25 if 'lamp' in a else r.uniform(1.2,1.7),4),kind='g',ci=ci)
me,M=tile(-1500,1500,-1500,1900,-1.5,road); add(me,M,kind='still',ci=0)
me=D.meshes.new('air'); bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(900,1100,420),verts=bm.verts); bm.to_mesh(me); bm.free()
a=D.materials.new('air'); a.use_nodes=True; n=a.node_tree; n.nodes.remove(n.nodes['Principled BSDF']); v=n.nodes.new('ShaderNodeVolumeScatter'); v.inputs['Density'].default_value=.0019; v.inputs['Anisotropy'].default_value=.6; v.inputs['Color'].default_value=(.95,.97,1,1); n.links.new(v.outputs[0],n.nodes['Material Output'].inputs['Volume']); me.materials.append(a); add(me,T_((0,200,190)),kind='still',ci=0)
for o in list(D.objects):
    if o.name not in city.objects and o.type!='CAMERA': D.objects.remove(o)
print('@ objects',objs,'faces on screen M',sum(len(o.data.polygons) for o in city.objects)//10**6,'unique k',sum(len(m.polygons) for m in {o.data for o in city.objects})//1000)
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/cities.blend')
