# The mirror moves after the street has tipped. Run on real/street.blend: -- outdir width samples noise frames shot   (shot: b arches and turning crossing, c the street curls over, d the ring, e back home)
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); SRC=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'tip.py')).read(); exec(SRC[SRC.index('import sys,os,math'):SRC.index('c=cam((0,0,1)')]); import body as BD
SHOT=A[5]; N={'b':108,'c':132,'d':108,'e':60}[SHOT]; T=lambda f:(f-1)/FPS; R=math.radians; TT=[T(f) for f in range(0,N+2)]; I4=Matrix.Identity(4); Tr=Matrix.Translation; Ro=lambda d,a:Matrix.Rotation(R(d),4,a)
def ss(x): x=min(max(x,0),1); return x*x*x*(x*(6*x-15)+10)
def tick(t,p=.5,on=.62): n=math.floor(t/p); return n+ss((t/p-n)/on) if t>0 else 0      # clockwork: move, stop, move
# ---- movement helpers
def animate(o,fn):
    M=[fn(t) for t in TT]; o.rotation_mode='QUATERNION'; o.parent=None; o.matrix_world=M[1]; V=np.empty((len(M),10)); p=None
    for i,m in enumerate(M):
        l,q,s=m.decompose()
        if p and p.dot(q)<0: q.negate()
        p=q; V[i]=(*l,*q,*s)
    o.location=V[1,:3]; o.rotation_quaternion=V[1,3:7]; o.scale=V[1,7:]
    if np.ptp(V,axis=0).max()<1e-5: return
    ad=o.animation_data_create(); ad.action=ad.action or D.actions.new(o.name)
    for path,a,n in(('location',0,3),('rotation_quaternion',3,4),('scale',7,3)):
        for j in range(n):
            if path=='scale' and np.ptp(V[:,a+j])<1e-6: continue
            fc=ad.action.fcurve_ensure_for_datablock(o,path,index=j); k=fc.keyframe_points; k.add(len(M)); co=np.empty(len(M)*2,'f'); co[::2]=range(len(M)); co[1::2]=V[:,a+j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(M),'i')); fc.update()
def new(me,name,fn): o=D.objects.new(name,me); C.objects.link(o); animate(o,fn); return o
def boxmesh(name,L,mats):      # L: (x0,x1,y0,y1,z0,z1,material number)
    V=[];F=[];K=[]
    for x0,x1,y0,y1,z0,z1,k in L: b=len(V); V+=[(x,y,z) for z in(z0,z1) for x,y in((x0,y0),(x1,y0),(x1,y1),(x0,y1))]; F+=[tuple(b+i for i in f) for f in((3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7))]; K+=[k]*6
    me=D.meshes.new(name); me.from_pydata(V,[],F); [me.materials.append(m) for m in mats]; lay=me.uv_layers.new(name='UVMap').data; me.polygons.foreach_set('material_index',K)
    for p in me.polygons:
        ax=max(range(3),key=lambda i:abs(p.normal[i]))
        for li in p.loop_indices: c=me.vertices[me.loops[li].vertex_index].co; lay[li].uv=((c.x,c.y) if ax==2 else (c.y,c.z) if ax==0 else (c.x,c.z))
    return me
GM=[D.materials[k] for k in('wet road','paving','kerb stone','white paint','yellow paint')]; BRICK=D.materials['tower stone']
W=dict(alder=23.0,sclater=12.5,smith=9.8,cinema=20.6,doulton=12.6,skriv=15.9,stank=16.5); H=dict(alder=14.4,sclater=10.4,smith=14,cinema=12.5,doulton=29.7,skriv=16.4,stank=11.7)
def ground(y0,y1):
    n=round(y0/2); L=[(-7,7,y0,y1,-1,0,0)]
    for s in(-1,1): L+=[(min(s*7.32,s*13),max(s*7.32,s*13),y0,y1,-1,.15,1),(s*7.16-.16,s*7.16+.16,y0+.008,y1-.008,-1,.165,2)]+[(s*6.72-.05+d,s*6.72+.05+d,y0,y1,-.01,.003,4) for d in(-.11,.11)]
    if n%3==0: L.append((-.06,.06,y0,y1,-.01,.003,3))
    return L
back={}
def slab(k,s,d):      # what stands behind a scanned front, so it is never paper thin
    if (k,s,d) not in back: back[k,s,d]=boxmesh('slab '+k,[(-W[k]*s/2+.2,W[k]*s/2-.2,.9,.9+d,.1,H[k]*s-1.2,0)],[BRICK])
    return back[k,s,d]
# ---- take the street apart into pieces that each remember their place along it
street=[]; rest={}
for o in list(C.objects):
    if o in BODY or o.type!='MESH': continue
    if o.name.startswith('wall '): k=o.name.split()[1].split('.')[0]; street.append((k,o.matrix_world.to_scale().x,1 if o.matrix_world.translation.x>0 else -1,o.matrix_world.translation.y))
    if SHOT=='e': rest[o]=o.matrix_world.copy(); continue
    if o.name.startswith(('car','traffic','prop')): rest[o]=o.matrix_world.copy(); continue
    D.objects.remove(o)
if SHOT!='e': [o.select_set(False) for o in C.objects]
def drop(o): rest.pop(o,None); D.objects.remove(o)
for s in(-1,1):       # carry both rows on further down the street
    y=max(y+W[k]*z/2 for k,z,d,y in street if d==s); i=0; seq=['skriv','alder','stank','doulton','skriv','cinema','smith','sclater'][::s]
    while y<240: k=seq[i%8]; z=1.12 if k!='sclater' else 1.4; street.append((k,z,s,y+W[k]*z/2+.03)); y+=W[k]*z+.05; i+=1
wallrest=lambda k,z,s,y: Tr((s*11,y,0))@Ro(-90 if s>0 else 90,'Z')@Matrix.Scale(z,4)
def tower(x,y,rot,n,seed):      # a distant tower made of the same scanned fronts, floor block on floor block
    r=random.Random(seed); z=0
    for i in range(n):
        k=r.choice(['skriv','stank','alder','skriv']); s=20/W[k]
        for a in range(4): M=Tr((x,y,z))@Ro(rot+90*a,'Z')@Tr((0,-10,0))@Matrix.Scale(s,4); new(D.meshes[k],'far',lambda t,M=M:M)
        new(boxmesh('core',[(-9.6,9.6,-9.6,9.6,0,H[k]*s-.6,0)],[BRICK]),'core',lambda t,M=Tr((x,y,z))@Ro(rot,'Z'):M); z+=H[k]*s-.8
people=[]            # (kind, function of time) filled per shot
# ================= camera and world per shot. View: right, forward, up, position
def look(e,to,roll): f=(Vector(to)-Vector(e)).normalized(); u=Vector((0,1,0)) if SHOT=='d' else Vector((0,0,1)); r=f.cross(u).normalized(); u=r.cross(f); q=Quaternion(f,R(roll)); r=q@r; u=q@u; return Matrix(((r.x,f.x,u.x,e[0]),(r.y,f.y,u.y,e[1]),(r.z,f.z,u.z,e[2]),(0,0,0,1)))
def path(K): Q=[k[0] for k in K]; a=curve(Q,[k[1] for k in K]); b=curve(Q,[k[2] for k in K]); c=curve(Q,[k[3] for k in K]); return lambda t:(Vector(a(t)),Vector(b(t)),float(c(t)))
expo=lambda t:.25; focus=lambda t:14.; hitlist=()
if SHOT=='b':
    P0=path([(-.1,(1,21,3.2),(0,62,6),82),(.8,(.6,33,5.2),(-2,64,15),104),(1.6,(-.6,44,8.5),(3,76,25),150),(2.5,(-.4,56,11),(1,69,1),196),(3.3,(.6,67,11),(0,88,1),214),(4.0,(.4,82,9),(0,124,9),190),(4.7,(0,104,8),(0,170,12),176)]); view=lambda t:look(*P0(t)); hitlist=(.3,.8,1.3,1.8,2.3,2.8,3.3,3.8)
    CY,CR=70.,10.75
    for y in range(-6,236,2):
        if not(CY-CR-2<y<CY+CR): new(boxmesh('g',ground(y,y+2),GM),'ground',lambda t:I4)
    L=[]; [L.extend(ground(y,y+2)) for y in range(int(CY-14),int(CY+14),2) if CY-CR-2<y<CY+CR]; L=[(a,b,c-CY,d-CY,e,f,g) for a,b,c,d,e,f,g in L]; base=boxmesh('crossing',L,GM)
    bpy.ops.mesh.primitive_cylinder_add(vertices=160,radius=CR,depth=6,location=(0,0,0)); cut=bpy.context.object; cut.data.materials.append(GM[2]); parts=[]
    for nm,op in(('INTERSECT','INTERSECT'),('DIFFERENCE','DIFFERENCE')):
        o=D.objects.new('disc '+nm,base.copy()); C.objects.link(o); m=o.modifiers.new('b','BOOLEAN'); m.operation=op; m.object=cut; m.solver='EXACT'; m.use_self=True; cut.scale=(1,1,1) if op=='INTERSECT' else (1.004,1.004,1); bpy.context.view_layer.update(); me=D.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); D.objects.remove(o); parts.append(me); print('@ crossing piece',nm,len(me.polygons))
    D.objects.remove(cut); disc=lambda t:Tr((0,CY,1.15*ss((t-.5)/.7)))@Ro(47*tick(t-.7,.62,.75),'Z'); new(parts[0],'crossing',disc); new(parts[1],'crossing rim',lambda t:Tr((0,CY,0)))
    for k,z,s,y in street:
        if not -4<y<225: continue
        h=H[k]*z-.5; rr=random.Random(int(y*10)+s); g=rr.uniform(.85,1.12); t0=.05+max(0,y-26)/62+rr.random()*.12; W0=Tr((0,-y,0))@wallrest(k,z,s,y); push=rr.choice((0,1.5,.8)) if CY-22<y<CY+22 or y>30 else 0
        def G(n,t,y=y,s=s,h=h,g=g,t0=t0,push=push):
            M=Tr((-s*push*(tick(t-t0,.9,.5)%2 if t>t0 else 0) if n==0 else 0,y,0))
            for i in range(1,n+1): e=ss((t-t0-.42*(i-1))/.62); a=ss((t-t0-.42*(i-1)-.30)/.85); M=M@Tr((0,(-1)**i*s*2.4*(tick(t-t0-.5*i,.5)%4 if t>t0+.5*i else 0)*.5,h*e))@Tr((s*11,0,0))@Ro(-s*(9 if i==1 else 12)*g*a,'Y')@Tr((-s*11+s*.35*(1-e),0,0))
            return M
        for n in range(3 if h<22 else 2):
            new(D.meshes[k],'front',lambda t,n=n,G=G,W0=W0:G(n,t)@W0); new(slab(k,z,9 if n==0 else 1.6),'behind',lambda t,n=n,G=G,W0=W0,z=z:G(n,t)@W0@Matrix.Scale(1/z,4))
    ncar=0
    for o in list(rest):
        M=rest[o]; y=M.translation.y; x=M.translation.x
        if abs(y-CY)<CR+3 and not(o.name.startswith('prop')) and ncar<6:
            a0=ncar*60; ncar+=1; rot0=M.to_3x3().to_4x4(); hd=math.degrees(math.atan2(rot0[1][0],rot0[0][0])); sk='skoda' in o.data.name
            animate(o,lambda t,a0=a0,sk=sk:disc(t)@Ro(a0+58*t,'Z')@Tr((4.7,0,.01))@Ro(90+(180 if sk else 0),'Z'))
        elif abs(y-CY)<CR+3 or y<-6: drop(o)
        else: animate(o,lambda t,M=M:M)
    for i in range(24): rr=random.Random(i); s=rr.choice((-1,1)); x=s*rr.uniform(7.8,9.3); y=rr.uniform(30,130); people.append(('run',lambda t,x=x,y=y,s=s,d=rr.choice((-1,1)),v=rr.uniform(3,5):extras.facing((x,y+d*v*t,.15),(0,d,0),(0,0,1)))) if abs(y-CY)>27 else people.append(('run',lambda t,a=rr.random()*360,r=rr.uniform(6,9.4):disc(t)@extras.facing((r*math.cos(a),r*math.sin(a),.15 if abs(r*math.cos(a))>7.3 else 0),(-math.sin(a),math.cos(a),0),(0,0,1))))
    TH=[(-.1,80),(1,70),(2.4,88),(3.4,72),(4.7,84)]; expo=lambda t:.35+.85*ss((t-1)/1.6)
if SHOT=='c':
    Y=np.arange(-70,262,1.); Y0=36.; RAD=47.; TAB={}; ARC={}
    def table(t):
        k=round(t*FPS)
        if k in TAB: return TAB[k]
        e=np.clip((t*78+34-(236-Y))/70,0,1); e=e*e*(3-2*e); on=np.clip((Y-Y0)/14,0,1); cv=e*on*on*(3-2*on)/RAD; ph=np.cumsum(cv); tw=np.cumsum(cv)*R(16); gap=1+0*Y
        for g,w in((88,5.),(137,7.),(184,6.)): gap=gap+w*ss((t-1.3)/1.8)*(np.abs(Y-g)<.6)
        a=(-1/1)*0+ph; z=np.cumsum(np.sin(a)*gap); y=np.cumsum(np.cos(a)*gap); y+=Y0-np.interp(Y0,Y,y); TAB[k]=(ph,tw,y,z); ARC[k]=np.cumsum(gap)-np.interp(Y0,Y,np.cumsum(gap))+Y0; return TAB[k]
    def AA(y,t,lat=0): ph,tw,yy,zz=table(t); p,w,cy,cz=(float(np.interp(y,Y,v)) for v in(ph,tw,yy,zz)); return Tr((0,cy,cz))@Matrix.Rotation(p,4,'X')@Matrix.Rotation(w,4,'Y')
    P0=path([(-.1,(0,-18,7),(0,30,9),176),(.7,(.5,-3,9),(0,44,15),205),(1.5,(-1.5,16,10.5),(1,60,13),290),(2.4,(1.5,42,12),(-1,84,8),360),(3.3,(-1.5,68,11),(2,112,7),410),(4.2,(1.5,94,12),(0,140,6),455),(5.0,(0,117,12),(0,164,7),505),(5.7,(0,138,13),(0,186,6),540)])
    def view(t):
        e,to,ro=P0(t); table(t); arc=ARC[round(t*FPS)]; e=Vector((e.x,float(np.interp(e.y,arc,Y)),e.z)); to=Vector((to.x,float(np.interp(to.y,arc,Y)),to.z)); Me=AA(e.y,t); e_=Me@Vector((e.x,0,e.z)); f=(AA(to.y,t)@Vector((to.x,0,to.z))-e_).normalized(); u=Me.to_3x3()@Vector((0,0,1)); r=f.cross(u).normalized(); u=r.cross(f); q=Quaternion(f,R(ro)); r=q@r; u=q@u; return Matrix(((r.x,f.x,u.x,e_.x),(r.y,f.y,u.y,e_.y),(r.z,f.z,u.z,e_.z),(0,0,0,1)))
    for y in range(-60,250,2):
        rr=random.Random(y); out=(rr.choice((0,)*9+(1.2,2.6)) if y>60 else 0); side=rr.uniform(-1,1); t0=1.2+rr.random()*2
        new(boxmesh('g',ground(y,y+2),GM),'ground',lambda t,y=y,out=out,t0=t0,side=side:AA(y+1,t)@Tr((side*out*.5*ss((t-t0)/1.2),0,-out*ss((t-t0)/1.2)))@Tr((0,-y-1,0)))
    for k,z,s,y in street:
        if y<-50 or y>246: continue
        rr=random.Random(int(y*10)+s); mv=rr.choice((-2.5,2.0,5.0,0)); up=rr.choice((0,3.5,0,5)); t0=.7+rr.random()*2.2; W0=Tr((0,-y,0))@wallrest(k,z,s,y)
        f=lambda t,y=y,s=s,mv=mv,up=up,t0=t0,p=rr.uniform(.55,.8):AA(y,t)@Tr((s*mv*ss((t-t0)/1.1)+s*.7,0,up*(tick(t-t0,p)/3 if t<t0+3*p else 1) if t>t0 else 0))
        new(D.meshes[k],'front',lambda t,f=f,W0=W0:f(t)@W0); new(slab(k,z,9),'behind',lambda t,f=f,W0=W0,z=z:f(t)@W0@Matrix.Scale(1/z,4))
    src=[(o,rest[o]) for o in rest if o.name.startswith(('car','traffic'))]; seen=[]
    for o in list(rest):
        M=rest[o]; y=M.translation.y; v=0
        if o.name.startswith('traffic'): v=9*(1 if M.translation.x>0 else -1)
        animate(o,lambda t,M=M,y=y,v=v:AA(y+v*t,t)@Tr((0,-y,0))@M)
        if o.name.startswith(('car','traffic','prop street')) and y<100: q=D.objects.new(o.name.split('.')[0],o.data); C.objects.link(q); animate(q,lambda t,M=M,y=y,v=v:AA(y+118+v*t,t)@Tr((0,-y,0))@M)
    for i in range(26): rr=random.Random(i+50); x=rr.choice((-1,1))*rr.uniform(7.7,9.6); y=rr.uniform(30,190); people.append(('run',lambda t,x=x,y=y,d=rr.choice((-1,1)),v=rr.uniform(2.5,4.5):AA(y+d*v*t,t)@extras.facing((x,0,.15),(0,d,0),(0,0,1))))
    for i in range(5):      # others thrown along with you
        rr=random.Random(i+7); ax=Vector((rr.uniform(-1,1),rr.uniform(-1,1),rr.uniform(-1,1))).normalized(); people.append(('fall',lambda t,i=i,ax=ax,w=rr.uniform(50,110),x=rr.uniform(3,6)*(-1)**i,h=rr.uniform(-4,5),d=9+4.5*i:AA(P0(t)[0].y+d+2*math.sin(t+i),t)@Tr((x,0,P0(t)[0].z+h))@Matrix.Rotation(R(w*t+i*70),4,ax)))
    for i,(x,y,n) in enumerate(((-52,30,6),(50,62,7),(-60,95,8),(62,130,6),(-48,170,7),(55,205,8))): tower(x,y,i*17,n,i)
    TH=[(-.1,82),(1.5,74),(3,90),(4.2,76),(5.7,86)]; expo=lambda t:.35+.45*ss((t-1.2)/2); focus=lambda t:20.; hitlist=(1.3,2.4,3.6,4.6)
if SHOT=='d':
    BOT=-128; zz=curve([-.1,.6,1.4,2.3,3.1,3.62,3.8,4.1,4.4,4.7],[34,20,-6,-44,-82,-101,-102.5,-92,-52,24])
    def view(t): e=Vector((2.2*math.sin(t*1.3),2.0*math.cos(t*1.1),float(zz(t)))); return look(e,e+Vector((.30*math.sin(t*1.7+.6)*(1-.6*ss((t-2.4)/1.1)),.34*math.cos(t*1.25)*(1-.6*ss((t-2.4)/1.1)),-1)),40+34*t+18*math.sin(t*1.2))
    for i,z in enumerate(range(BOT+2,40,16)):
        rr=random.Random(i+4); d=(-1)**i; seq=[]; tot=0; peri=2*math.pi*24
        while tot<peri-9: k=rr.choice([q for q in('alder','sclater','smith','cinema','skriv','stank') if not seq or q!=seq[-1][0]]); s=15.4/H[k]; seq.append((k,s)); tot+=W[k]*s
        a=rr.random()*360; per=rr.choice((.5,.6,.75)); step=rr.uniform(16,26); r0=rr.uniform(-1.2,1.6)
        for j,(k,s) in enumerate(seq):
            w=W[k]*s/tot*360; mid=a+w/2; a+=w; inn=rr.choice((0,0,2.6,-1.5)); tj=rr.random()*2.5
            f=lambda t,mid=mid,z=z,d=d,per=per,step=step,r0=r0,inn=inn,tj=tj,p=i*.09:Ro(mid+d*step*tick(t+p,per),'Z')@Tr((0,26+r0-3.5*ss((t-.5)/3)-inn*ss((t-tj)/.7),z))
            new(D.meshes[k],'front',lambda t,f=f,s=s:f(t)@Matrix.Scale(s,4)); new(slab(k,s,2.5),'behind',f)
    turn_=lambda t:Tr((0,0,BOT))@Ro(-22*tick(t,.75),'Z'); L=[]; [L.extend([(max(min(a,30),-30),max(min(b,30),-30),c,e,g,h,m) for a,b,c,e,g,h,m in ground(y,y+2)]) for y in range(-30,30,2)]; new(boxmesh('floor',L+[(s*13 if s>0 else -34,34 if s>0 else -13,-32,32,-1,.15,1) for s in(-1,1)],GM),'floor',turn_)
    n=0
    for o in list(rest):
        M=rest[o]
        if o.name.startswith(('car','traffic')) and n<9: q=n; n+=1; sk='skoda' in o.data.name; animate(o,lambda t,q=q,sk=sk:turn_(t)@Ro(q*40+38*t,'Z')@Tr((5+3.4*(q%3),0,.16*(q%3==2)))@Ro(90+(180 if sk else 0),'Z'))
        else: drop(o)
    for i in range(9): rr=random.Random(i+21); ax=Vector((rr.uniform(-1,1),rr.uniform(-1,1),rr.uniform(-1,1))).normalized(); people.append(('fall',lambda t,a=i*77.,r=rr.uniform(5,11),ax=ax,w=rr.uniform(60,130),dz=-9-i*5.5,v=rr.uniform(-2,2):Tr((r*math.cos(R(a+12*t)),r*math.sin(R(a+12*t)),max(BOT+1.2,float(zz(min(t,3.62)))+dz-v*t-max(0,t-3.62)*20)))@Matrix.Rotation(R(w*t+a),4,ax)))
    TH=[(-.1,84),(1.5,95),(3,78),(3.7,70),(4.1,118),(4.7,124)]; expo=lambda t:.35+.95*ss((t-.6)/2.2)-.7*ss((t-3.9)/.6); focus=lambda t:26.; hitlist=(1.5,2.25,3.0,3.68)
if SHOT=='e':
    P0=path([(-.1,(-1,.1,1.38),(-.8,2.6,.2),-14),(.35,(-1,0,1.50),(-.95,1.8,.35),6),(.9,(-1.02,-.05,1.58),(-1,1.3,.72),-2),(1.4,(-1,-.05,1.62),(-.9,3.2,1.2),1),(1.85,(-1,0,1.63),(-.2,20,3.4),0),(2.6,(-1,.02,1.63),(.5,26,5.0),2)]); view=lambda t:look(*P0(t))
    for o in list(rest):
        M=rest[o]; x,y=M.translation.x,M.translation.y
        if o.name.startswith('person'): drop(o); continue
        if o.name.startswith('traffic'): animate(o,lambda t,M=M,v=6*(1 if x>0 else -1):Tr((0,v*(t-2) if v<0 or 1 else 0,0))@M)
        if o.name.startswith('wall') and 14<y<130: r_=random.Random(int(y*7)); animate(o,lambda t,M=M,h=r_.choice((2.8,1.6,2.2)),dl=.0035*(y-14)+(0 if x>0 else .06):Tr((0,0,h*ss((t-1.98-dl)/.3)))@M)      # one last click
    for i in range(16): rr=random.Random(i+90); x=rr.choice((-1,1))*rr.uniform(8.1,9.8); y=rr.uniform(9,60); people.append(('run',lambda t,x=x,y=y,d=rr.choice((-1,1)),v=1.6:extras.facing((x,y+d*v*t,.15),(0,d,0),(0,0,1))))
    TH=[(-.1,-32),(.35,-30),(.9,-26),(1.4,-14),(1.85,3),(2.6,6)]; focus=curve([0,.4,1.2,1.7,2.6],[1.2,.55,.55,8,20])
# ================= your body, posed in view space and carried by the camera
HANDS={'b':([-.1,.4,.9,1.4,2.0,2.5,3.0,3.5,4.0,4.7],[(.31,.50,-.16),(.24,.58,.02),(.36,.42,-.10),(.20,.60,-.04),(.38,.46,.04),(.16,.56,-.20),(.26,.60,-.02),(.40,.40,-.14),(.22,.58,.0),(.30,.52,-.12)],[(-.32,.48,-.02),(-.40,.42,-.16),(-.20,.60,-.08),(-.34,.46,.05),(-.22,.58,-.18),(-.30,.56,.0),(-.42,.40,-.10),(-.18,.60,-.06),(-.36,.46,.04),(-.26,.56,-.12)]),
 'c':([-.1,.5,1.1,1.7,2.4,3.0,3.7,4.4,5.0,5.7],[(.28,.54,-.10),(.38,.42,.02),(.20,.58,-.16),(.34,.50,.0),(.24,.60,-.05),(.42,.38,-.12),(.18,.58,.02),(.34,.48,-.18),(.22,.60,-.02),(.30,.54,-.10)],[(-.24,.58,.0),(-.32,.48,-.16),(-.42,.40,.02),(-.18,.60,-.06),(-.36,.46,-.14),(-.22,.60,.02),(-.38,.44,-.06),(-.20,.58,-.14),(-.36,.48,.03),(-.24,.56,-.08)]),
 'd':([-.1,.5,1.1,1.7,2.4,3.0,3.5,3.8,4.1,4.7],[(.36,.44,-.06),(.24,.58,-.02),(.40,.42,.05),(.22,.60,-.12),(.36,.48,.0),(.20,.60,-.06),(.13,.60,-.03),(.15,.50,-.08),(.24,.66,-.02),(.20,.68,.02)],[(-.26,.56,-.12),(-.40,.42,.03),(-.22,.60,-.05),(-.38,.44,-.12),(-.20,.60,.02),(-.34,.50,-.08),(-.14,.59,-.05),(-.16,.48,-.05),(-.20,.67,-.05),(-.25,.67,.01)]),
 'e':([-.1,.35,.8,1.2,1.6,2.0,2.6],[(.22,.36,-.36),(.14,.40,-.16),(.13,.42,-.10),(.14,.41,-.13),(.20,.34,-.32),(.27,.18,-.50),(.28,.12,-.52)],[(-.24,.34,-.34),(-.15,.39,-.18),(-.13,.42,-.12),(-.15,.40,-.15),(-.21,.32,-.34),(-.27,.17,-.50),(-.28,.12,-.52)])}[SHOT]
hr,hl=curve(HANDS[0],HANDS[1]),curve(HANDS[0],HANDS[2]); th_=curve([a for a,_ in TH],[b for _,b in TH]); rig=next(o for o in BODY if o.type=='ARMATURE'); rig.animation_data_clear(); P=BD.Pose(rig); B=rig.pose.bones; hid=[(x,x.show_viewport) for o in BODY if o.type=='MESH' for x in o.modifiers]; [setattr(x,'show_viewport',False) for x,_ in hid]; hide=[o for o in C.objects if o not in BODY]; P.reset(); E0=Vector((0,B['head'].head.y-.11,B['head'].head.z+.085)); LOC=[]; prev={}
vl=bpy.context.view_layer; 
act=D.actions.new('you'); rig.animation_data_create().action=act; ROT={b.name:[] for b in B}
for f,t in enumerate(TT):
    P.reset(); th=R(float(th_(t))); U=Vector((0,math.sin(th),math.cos(th))); F=Vector((0,math.cos(th),-math.sin(th))); q=Quaternion((0,1,0),R(7*math.sin(t*2.1))); U=q@U; F=q@F; X=(-F).cross(U); M=Matrix(((X.x,-F.x,U.x,0),(X.y,-F.y,U.y,0),(X.z,-F.z,U.z,0),(0,0,0,1))); M.translation=-(M.to_3x3()@E0)+Vector((0,.17 if SHOT!='e' else 0,0)); LOC.append(M.copy()); M3=M.inverted().to_3x3(); Mi=M.inverted(); sh_=.006*(3 if SHOT=='e' and t<1.7 else 1)
    for s,x in(('l',1),('r',-1)):
        a=t*5.5+(0 if s=='l' else math.pi); k=0 if SHOT=='e' else 1; P.aim('thigh_'+s,(x*(.08+.14*k),(.25-.35*math.sin(a))*k,-1)); P.aim('calf_'+s,(x*.05,.05+k*(.35+.35*math.cos(a)),-1))
    for s,x,h in(('r',-1,hr),('l',1,hl)):
        o=Vector(h(t))+Vector((math.sin(t*41+x),math.sin(t*37+2*x),math.sin(t*47+3*x)))*sh_*.5; T_=Mi@o; A_=B['upperarm_'+s]; L_=B['lowerarm_'+s]; a=A_.length; b=L_.length; hd=(M3@(Vector((o[0]*-.35,1,.15)) if SHOT!='e' else Vector((-x*-.25,.85,.35)) if t<1.5 else Vector((0,.5,-.8)))).normalized(); sh=A_.head.copy(); v=T_-hd*.09-sh; d=min(v.length,(a+b)*.985); u=v.normalized(); ca=(a*a+d*d-b*b)/(2*a*d); pole=Vector((x*.75,.35,-.55)); pole=(pole-u*pole.dot(u)).normalized(); el=sh+u*a*ca+pole*a*math.sqrt(max(0,1-ca*ca)); P.aim('upperarm_'+s,el-sh); P.aim('lowerarm_'+s,(sh+u*d)-L_.head)
        want=(M3@(Vector((-x*-.2,.5,-1)) if SHOT!='e' or t>1.5 else Vector((x*-.15,-.5,1)))).normalized(); sg=1 if s=='r' else -1
        for part in(.5,1):
            P.aim('hand_'+s,hd); lat=(B['index_01_'+s].head-B['pinky_01_'+s].head).normalized(); pn=lat.cross(hd)*sg; pn=(pn-hd*pn.dot(hd)).normalized(); wn=(want-hd*want.dot(hd)).normalized(); an=math.atan2(pn.cross(wn).dot(hd),pn.dot(wn)); an=max(-1.9,min(1.9,an)); P.turn('lowerarm_'+s,Quaternion((B['lowerarm_'+s].tail-B['lowerarm_'+s].head).normalized(),an*.5)) if part<1 else P.turn('hand_'+s,Quaternion(hd,an))
        P.curl(s,12+9*math.sin(t*3.1+x*1.3)+3*math.sin(t*23+x)+(8 if SHOT=='e' else 0))
    for b in B:
        q=b.rotation_quaternion.copy()
        if ROT[b.name] and ROT[b.name][-1].dot(q)<0: q.negate()
        ROT[b.name].append(q)
for b in B:
    V=np.array([tuple(q) for q in ROT[b.name]])
    if np.ptp(V,axis=0).max()<1e-6: continue
    for j in range(4): fc=act.fcurve_ensure_for_datablock(rig,f'pose.bones["{b.name}"].rotation_quaternion',index=j); k=fc.keyframe_points; k.add(len(TT)); co=np.empty(len(TT)*2,'f'); co[::2]=range(len(TT)); co[1::2]=V[:,j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(TT),'i')); fc.update()
P.reset(); [setattr(b,'scale',(1,1,1)) for b in B]
[setattr(x,'show_viewport',v) for x,v in hid]
def jolt(t): a=.35 if SHOT!='e' else .22; a+=sum(1.9*math.exp(-(t-h)*7) for h in hitlist if t>=h); n=lambda s:sum(math.sin(t*f+s*p)/k for f,p,k in((7.1,1.3,1),(17.3,2.1,1.7),(31.7,.7,3.2))); return Vector((n(1),n(2.3),n(4.1)))*a
def eyes(t): V=view(t); j=jolt(t); return V@Ro(j.x*.5,'X')@Ro(j.y*.5,'Z')@Ro(j.z*.5,'Y')
VV=[eyes(t) for t in TT]; IDX={round(t*FPS):i for i,t in enumerate(TT)}
animate(rig,lambda t:view(t)@LOC[IDX[round(t*FPS)]])
c=cam((0,0,1),(0,9,1),21); c.data.clip_start=.12; c.data.clip_end=1500; c.data.dof.use_dof=True; c.data.dof.aperture_fstop=2.8; animate(c,lambda t:eyes(t)@Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1))))
for f,t in enumerate(TT): c.data.dof.focus_distance=float(focus(t)); c.data.dof.keyframe_insert('focus_distance',frame=f)
print('@ body and camera ready',flush=True)
exec(SRC[SRC.index('import glob\ncrowd'):SRC.index('F=list(range')]); ppl=[]
for i,(k,fn) in enumerate(people): rr=random.Random(i); n=rr.choice(sorted({a for a,b in crowd.m if b==k})); ppl.append((new(crowd.m[n,k][0],'person '+n,fn),n,k,rr.random(),(1.3 if k=='run' else .7) if SHOT!='e' else .8))
for x in D.materials['wet road'].node_tree.nodes:      # damp road, only a few puddles
    if x.type=='MAP_RANGE' and abs(x.inputs[1].default_value-.572)<1e-3: x.inputs[1].default_value=.64; x.inputs[2].default_value=.665
wn=S.world.node_tree; bg=wn.nodes['Background']; e_=bg.inputs[0].links[0].from_socket; tc=wn.nodes.new('ShaderNodeTexCoord'); sp=wn.nodes.new('ShaderNodeSeparateXYZ'); wn.links.new(tc.outputs['Generated'],sp.inputs[0]); mr=wn.nodes.new('ShaderNodeMapRange'); mr.inputs[1].default_value=-.02; mr.inputs[2].default_value=-.16; wn.links.new(sp.outputs[2],mr.inputs[0]); mx=wn.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'; mx.inputs[7].default_value=(.62,.60,.57,1); wn.links.new(mr.outputs[0],mx.inputs[0]); wn.links.new(e_,mx.inputs[6]); wn.links.new(mx.outputs[2],bg.inputs[0])      # below the horizon: bright mist in place of the photo's ground
def sun(name,frm,power,soft,col):
    l=D.lights.new(name,'SUN'); l.energy=power; l.angle=R(soft); l.color=col; o=D.objects.new(name,l); C.objects.link(o); o.rotation_euler=Vector(frm).to_track_quat('Z','Y').to_euler()
if SHOT=='d': sun('shaft',(.03,.055,1),7.5,.6,(1,.90,.76)); sun('soft',(-.3,-.2,1),1.6,50,(.80,.90,1))
if SHOT in 'bc': sun('soft',(.25,-.75,.85),1.5,60,(.92,.95,1)); sun('under',(-.2,-.5,-.8),.8,80,(1,.95,.88))
print('@ scene',SHOT,len(C.objects),'objects',flush=True)
if A[0]=='check':      # no pictures: how close walls come to your eyes, and whether the view ever jerks
    [setattr(o,'hide_viewport',True) for o in BODY]; dirs=[Vector((x,y,z)).normalized() for x in(-1,0,1) for y in(-1,0,1) for z in(-1,0,1) if (x,y,z)!=(0,0,0)]; near=[]
    for f in range(1,N+1,2):
        S.frame_set(f); dg=bpy.context.evaluated_depsgraph_get(); e=VV[f].translation; h=[(S.ray_cast(dg,e,d,distance=6)) for d in dirs]; m=min(((x[1]-e).length,x[4].name) if x[0] else (9,'') for x in h); near.append((round(m[0],1),f,m[1]))
    print('@ nearest',sorted(near)[:7]); q=[v.to_quaternion() for v in VV]; an=[math.degrees(a.rotation_difference(b).angle) for a,b in zip(q,q[1:])]; an=[min(a,360-a) for a in an]; mv=[(a.translation-b.translation).length for a,b in zip(VV,VV[1:])]; print('@ turn per frame: typical',round(float(np.median(an)),1),'most',sorted(((round(a,1),i+1) for i,a in enumerate(an)),reverse=True)[:4]); print('@ metres per frame: typical',round(float(np.median(mv)),2),'most',sorted(((round(a,2),i+1) for i,a in enumerate(mv)),reverse=True)[:4]); sys.exit()
F=list(range(*map(int,A[4].split(':')))) if ':' in A[4] else [int(x) for x in A[4].split(',')]; out=os.path.join(ROOT,A[0]); os.makedirs(out,exist_ok=True); import time
for f in F:
    p=f'{out}/{f:04d}.png'
    if os.path.exists(p): continue
    S.frame_set(f); t=T(f); S.view_settings.exposure=float(expo(t))
    for o,n,k,ph,fr in ppl: o.data=crowd.m[n,k][int(((t*fr+ph)%1)*extras.PH_N)%extras.PH_N]
    a=time.time(); shoot(p); print('@',f,round(time.time()-a,1),'s',flush=True)
