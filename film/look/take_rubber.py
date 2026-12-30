# One unbroken take. The street rolls up into a closed ring; gravity stays down, so you run, slip and slide to the bottom of it.
# Run on real/street.blend: -- outdir width samples noise frames     (outdir "check" = no pictures, only numbers)
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); HERE=os.path.dirname(os.path.abspath(__file__)); SRC=open(HERE+'/tip.py').read(); exec(SRC[SRC.index('import sys,os,math'):SRC.index('c=cam((0,0,1)')]); import body as BD, bmesh, re as re_; SRCME=open(__file__).read()
FPS=24; S.render.fps=24; R=math.radians; Tr=Matrix.Translation; Ro=lambda d,a:Matrix.Rotation(R(d),4,a)
YC,RAD=50.,52.5; Y0,Y1=YC-math.pi*RAD,YC+math.pi*RAD; BEND=(1.5,6.4)          # bottom of the ring, its radius, when it bends and for how long
def ss(x): x=min(max(x,0),1); return x*x*(3-2*x)
kk=lambda t:ss((t-BEND[0])/BEND[1])/RAD
PU=[]; PV,PW=30.,6.5        # waves running through the road towards you: (when, where, how high); their speed and width
def bendnums(y,t):      # the slow illusions, all zero where you stand and all seamless around the ring
    a=(y-YC)/RAD; e=ss((t-1.6)/3.2); q=ss((abs(y-25)-36)/50); return a,e,8.*e*q*math.sin(4*a-.95*t),R(40)*e*q*math.sin(a)*(.55+.45*math.sin(.8*t)),sum(h*math.exp(-((y-y0-(t0-t)*PV)/PW)**2) for t0,y0,h in PU)
def F(x,y,z,t):
    b,e,snake,tw,hump=bendnums(y,t); s=(x>0)-(x<0)
    if abs(x)>10.2: z=z*(1+.30*e*math.sin(5*b+1.3*t)) if z>0 else z; x-=s*5.2*e*(.5+.5*math.sin(6*b-1.7*t))*(max(z,0)/20)**1.6
    x+=snake; x,z=x*math.cos(tw)-z*math.sin(tw),x*math.sin(tw)+z*math.cos(tw)+hump
    a=(y-YC)*kk(t)+1e-7; d=y-YC; return Vector((x,YC+d*math.sin(a)/a-z*math.sin(a),d*2*math.sin(a/2)**2/a+z*math.cos(a)))
def FM(y,t):
    f=(F(0,y+.6,0,t)-F(0,y-.6,0,t)).normalized(); g=F(1,y,0,t)-F(-1,y,0,t); u=g.cross(f).normalized(); g=f.cross(u); o=F(0,y,0,t); return Matrix(((g.x,f.x,u.x,o.x),(g.y,f.y,u.y,o.y),(g.z,f.z,u.z,o.z),(0,0,0,1)))
# ================= how you move: run, slow down, slip, slide under real gravity, hit the car
DT=1/240; ysim=[0.]; v=3.8; tm=0.; SLIP=4.65; vrun=curve([-1,0,1.8,2.8,3.6,4.3,4.7],[3.8,3.8,4.3,2.7,1.1,.9,1.5]); STOP=YC+1.0; HIT=None; vmax=0
while tm<16:
    if tm<SLIP: v=float(vrun(tm))
    elif HIT is None: a=(YC-ysim[-1])*kk(tm); v+=9.81*(math.sin(a)-.17*math.cos(a))*DT; vmax=max(vmax,v)
    y=ysim[-1]+v*DT; 
    if HIT is None and y>=STOP: HIT=tm; v=0; y=STOP
    ysim.append(y); tm+=DT
END=HIT+4.9; N=int(END*FPS); T=lambda f:(f-1)/FPS; TT=[T(f) for f in range(0,N+2)]
def ypos(t): i=min(max(t,0)/DT,len(ysim)-2); j=int(i); y=ysim[j]+(ysim[j+1]-ysim[j])*(i-j); return (y+t*3.8 if t<0 else y)-(.32*(1-math.exp(-(t-HIT)*7)) if t>HIT else 0)
PU+=[(4.62,ypos(4.62),.75),(7.35,ypos(7.35),.45),(HIT+2.5,STOP,.85)]; print('@ slide: hit at',round(HIT,2),'s, top speed',round(vmax,1),'m/s, film',N,'frames',flush=True)
h=HIT
eyeh=curve([-1,4.55,4.75,4.95,5.12,5.3,h-.1,h+.1,h+.6,h+1.6,h+2.6,h+5],[1.64,1.64,1.42,1.02,.74,.80,.80,.72,.82,1.02,1.12,1.14])
xpos=curve([-1,1.5,3.5,4.8,6.2,7.6,h,h+5],[-.5,-.35,-.1,.1,-.35,.25,0,-.1])
HK=[-1,0,1.1,1.9,2.8,3.7,4.3,4.62,4.95,5.5,6.3,7.2,8.2,h-.25,h+.1,h+.6,h+1.3,h+2.2,h+3.2,h+5]
pit=curve(HK,[-3,-3,0,9,22,38,45,12,-34,-20,-8,-14,-6,-6,-30,-42,-8,38,72,80]); yaw_=curve(HK,[0,0,-7,3,-2,6,0,-9,5,-3,11,-10,5,0,7,3,24,16,5,-3]); rol=curve(HK,[0,0,1,-1,2,-3,2,9,-9,5,-7,6,-4,0,11,4,-3,3,-2,1])
step=[0.]; [step.append(step[-1]+DT*(1.35+.38*float(vrun(min(i*DT,4.7))))) for i in range(int(4.8/DT))]
def stride(t): return step[min(max(int(t/DT),0),len(step)-1)]     # steps taken so far
def slope(t): return math.degrees((YC-ypos(t))*kk(t))
def noise_(t,s): return sum(math.sin(t*f+s*p)/k for f,p,k in((3.1,1.3,1),(7.3,2.1,1.9),(17.7,.7,4.5)))
def view(t):
    y=ypos(t); on=(1-ss((t-4.4)/.35)); amp=on*min(1,float(vrun(min(t,4.7)))/4); p=stride(t)*math.pi; land=abs(math.sin(p)); sl=ss((t-4.9)/.4)*(1-ss((t-h+.05)/.1)); sp=(ypos(t+.02)-ypos(t-.02))/.04
    rough=sl*min(1,sp/9); kick=math.exp(-(t-h)*8)*math.sin((t-h)*31) if t>h else 0
    e=F(float(xpos(t))+amp*.028*math.sin(p),y,0,t)+Vector((0,0,float(eyeh(t))+amp*.055*(land-.6)+rough*.022*noise_(t*5,3)))
    P=float(pit(t))-sl*slope(t)*.55+amp*1.3*(land-.6)+rough*.8*noise_(t*5,1)+noise_(t,5)*.35-9*kick; Yw=float(yaw_(t))+amp*.9*math.sin(p)+noise_(t,8)*.5; Rl=float(rol(t))+amp*1.1*math.sin(p+.5)+rough*1.1*noise_(t*4,2)+6*kick
    return Tr(e)@Ro(-Yw,'Z')@Ro(P,'X')@Ro(Rl,'Y')            # columns: right, forward, up
VV=[view(t) for t in TT]
def animate(o,fn,act=None):
    M=[fn(t) for t in TT]; o.rotation_mode='QUATERNION'; o.parent=None; o.matrix_world=M[1]; V=np.empty((len(M),7)); p=None; o.scale=M[1].to_scale()
    for i,m in enumerate(M):
        l,q,_=m.decompose()
        if p and p.dot(q)<0: q.negate()
        p=q; V[i]=(*l,*q)
    ad=o.animation_data_create(); ad.action=act or D.actions.new(o.name)
    for path,a,n in(('location',0,3),('rotation_quaternion',3,4)):
        for j in range(n): fc=ad.action.fcurve_ensure_for_datablock(o,path,index=j); k=fc.keyframe_points; k.add(len(M)); co=np.empty(len(M)*2,'f'); co[::2]=range(len(M)); co[1::2]=V[:,a+j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(M),'i')); fc.update()
# ================= the bend itself, as one modifier every wall and road shares
G=D.node_groups.new('ring','GeometryNodeTree'); G.interface.new_socket('Geometry',in_out='INPUT',socket_type='NodeSocketGeometry'); G.interface.new_socket('Geometry',in_out='OUTPUT',socket_type='NodeSocketGeometry'); GN=G.nodes.new; GL=G.links.new
def ma(op,*a):
    n=GN('ShaderNodeMath'); n.operation=op
    for i,x in enumerate(a): (setattr(n.inputs[i],'default_value',x) if isinstance(x,(int,float)) else GL(x,n.inputs[i]))
    return n.outputs[0]
def at(name): n=GN('GeometryNodeInputNamedAttribute'); n.data_type='FLOAT'; n.inputs[0].default_value=name; return n.outputs[0]
def sm(x): n=GN('ShaderNodeMapRange'); n.interpolation_type='SMOOTHSTEP'; GL(x,n.inputs[0]); return n.outputs[0]
gi,go=GN('NodeGroupInput'),GN('NodeGroupOutput'); pos=GN('GeometryNodeInputPosition').outputs[0]; st=GN('GeometryNodeStoreNamedAttribute'); st.data_type='FLOAT_VECTOR'; st.inputs['Name'].default_value='rest'; GL(gi.outputs[0],st.inputs[0]); GL(pos,st.inputs['Value'])
xyz=GN('ShaderNodeSeparateXYZ'); GL(pos,xyz.inputs[0]); x,y,z=xyz.outputs; t_=ma('SUBTRACT',GN('GeometryNodeInputSceneTime').outputs[0],1/FPS)
a=ma('DIVIDE',ma('MAXIMUM',ma('SUBTRACT',t_,at('t0')),0.),ma('MAXIMUM',at('per'),.1)); fl=ma('FLOOR',a); tick=ma('ADD',fl,sm(ma('DIVIDE',ma('SUBTRACT',a,fl),.6)))      # clockwork: move, rest, move
x=ma('ADD',x,ma('MULTIPLY',at('out'),ma('PINGPONG',tick,1.))); z=ma('ADD',z,ma('MULTIPLY',at('rise'),ma('DIVIDE',ma('MINIMUM',tick,3.),3.)))
e_=sm(ma('DIVIDE',ma('SUBTRACT',t_,1.6),3.2)); b_=ma('DIVIDE',ma('SUBTRACT',y,YC),RAD); q_=sm(ma('DIVIDE',ma('SUBTRACT',ma('ABSOLUTE',ma('SUBTRACT',y,25.)),36.),50.))
wall=ma('GREATER_THAN',ma('ABSOLUTE',xyz.outputs[0]),10.2); up=ma('MAXIMUM',z,0.); dn=ma('MINIMUM',z,0.); sx=ma('SIGN',xyz.outputs[0]); S1=lambda c,w:ma('SINE',ma('ADD',ma('MULTIPLY',b_,c),ma('MULTIPLY',t_,w)))
z=ma('ADD',dn,ma('MULTIPLY',up,ma('ADD',1.,ma('MULTIPLY',wall,ma('MULTIPLY',e_,ma('MULTIPLY',.30,S1(5.,1.3)))))))      # taller and shorter, like breathing
x=ma('SUBTRACT',x,ma('MULTIPLY',ma('MULTIPLY',ma('MULTIPLY',sx,wall),ma('MULTIPLY',5.2,e_)),ma('MULTIPLY',ma('ADD',.5,ma('MULTIPLY',.5,S1(6.,-1.7))),ma('POWER',ma('DIVIDE',ma('MAXIMUM',z,0.),20.),1.6))))      # leaning in over you
x=ma('ADD',x,ma('MULTIPLY',ma('MULTIPLY',8.,ma('MULTIPLY',e_,q_)),S1(4.,-.95)))      # snaking
tw=ma('MULTIPLY',ma('MULTIPLY',R(40),ma('MULTIPLY',e_,q_)),ma('MULTIPLY',ma('SINE',b_),ma('ADD',.55,ma('MULTIPLY',.45,ma('SINE',ma('MULTIPLY',t_,.8)))))); ct,st_=ma('COSINE',tw),ma('SINE',tw); x,z=ma('SUBTRACT',ma('MULTIPLY',x,ct),ma('MULTIPLY',z,st_)),ma('ADD',ma('MULTIPLY',x,st_),ma('MULTIPLY',z,ct))      # twisting like a ribbon
for t0,y0,h_ in PU: q=ma('DIVIDE',ma('SUBTRACT',ma('SUBTRACT',y,y0),ma('MULTIPLY',ma('SUBTRACT',t0,t_),PV)),PW); z=ma('ADD',z,ma('MULTIPLY',h_,ma('EXPONENT',ma('MULTIPLY',ma('MULTIPLY',q,q),-1.))))      # the wave in the road
k_=ma('DIVIDE',sm(ma('DIVIDE',ma('SUBTRACT',t_,BEND[0]),BEND[1])),RAD); d_=ma('SUBTRACT',y,YC); th_=ma('ADD',ma('MULTIPLY',d_,k_),1e-6); sn,cs=ma('SINE',th_),ma('COSINE',th_); hf=ma('SINE',ma('MULTIPLY',th_,.5))
yy=ma('SUBTRACT',ma('ADD',YC,ma('DIVIDE',ma('MULTIPLY',d_,sn),th_)),ma('MULTIPLY',z,sn)); zz=ma('ADD',ma('DIVIDE',ma('MULTIPLY',d_,ma('MULTIPLY',2.,ma('MULTIPLY',hf,hf))),th_),ma('MULTIPLY',z,cs))
cb=GN('ShaderNodeCombineXYZ'); [GL(s,cb.inputs[i]) for i,s in enumerate((x,yy,zz))]; sp=GN('GeometryNodeSetPosition'); GL(st.outputs[0],sp.inputs['Geometry']); GL(cb.outputs[0],sp.inputs['Position']); GL(sp.outputs[0],go.inputs[0])
def bendy(name,me): o=D.objects.new(name,me); C.objects.link(o); m=o.modifiers.new('ring','NODES'); m.node_group=G; return o
def boxmesh(name,L,mats,dy=1.6):      # (x0,x1,y0,y1,z0,z1,material,(out,rise,t0,per)); long boxes are cut so they can bend
    V=[];Fc=[];K=[];AT=[]
    for x0,x1,ya,yb,z0,z1,m,at_ in L:
        n=max(1,math.ceil((yb-ya)/dy)); Q=[ya+(yb-ya)*i/n for i in range(n+1)]; b=len(V)
        for q in Q: V+=[(x0,q,z0),(x1,q,z0),(x1,q,z1),(x0,q,z1)]; AT+=[at_]*4
        f=[(b,b+1,b+2,b+3),(b+4*n+3,b+4*n+2,b+4*n+1,b+4*n)]
        for i in range(n): c=b+4*i; f+=[(c+j,c+4+j,c+4+(j+1)%4,c+(j+1)%4) for j in range(4)]
        Fc+=f; K+=[m]*len(f)
    me=D.meshes.new(name); me.from_pydata(V,[],Fc); [me.materials.append(m) for m in mats]; me.polygons.foreach_set('material_index',K); lay=me.uv_layers.new(name='UVMap').data; A_=np.array(AT,'f')
    for i,nm in enumerate(('out','rise','t0','per')): me.attributes.new(nm,'FLOAT','POINT').data.foreach_set('value',A_[:,i].copy())
    for p in me.polygons:
        ax=max(range(3),key=lambda i:abs(p.normal[i]))
        for li in p.loop_indices: c=me.vertices[me.loops[li].vertex_index].co; lay[li].uv=((c.x,c.y) if ax==2 else (c.y,c.z) if ax==0 else (c.x,c.z))
    return me
# ================= clear the old street, keep its cars, lamps and materials
W=dict(alder=23.0,sclater=12.5,smith=9.8,cinema=20.6,doulton=12.6,skriv=15.9,stank=16.5); H=dict(alder=14.4,sclater=10.4,smith=14,cinema=12.5,doulton=29.7,skriv=16.4,stank=11.7); KIT={k:next(m for m in D.meshes if m.name==k) for k in W}; [setattr(m,'use_fake_user',True) for m in KIT.values()]
GM=[D.materials[k] for k in('wet road','paving','kerb stone','white paint','yellow paint')]; BRICK=D.materials['old brick']; keep={}
for o in list(C.objects):
    if o in BODY: continue
    if o.type=='MESH' and o.name.startswith(('car','prop')): keep.setdefault(o.name.split('.')[0]+'|'+o.data.name,(o.data,o.matrix_world.copy()))
    D.objects.remove(o)
Z=(0,0,0,1); L=[(-7,7,Y0,Y1,-1,0,0,Z)]
for s in(-1,1): L+=[(min(s*7.32,s*60),max(s*7.32,s*60),Y0,Y1,-1,.15,1,Z)]+[(s*6.72-.05+d,s*6.72+.05+d,Y0,Y1,-.01,.003,4,Z) for d in(-.11,.11)]
yq=Y0
while yq<Y1-.9: L+=[(s*7.16-.16,s*7.16+.16,yq,yq+.985,-1,.165,2,Z) for s in(-1,1)]; yq+=1
L+=[(-.06,.06,q,q+2.2,-.01,.003,3,Z) for q in np.arange(Y0+1,Y1-3,6)]+[(-6.6+i*1.02,-6.1+i*1.02,q,q+3.2,-.01,.004,3,Z) for q in(18,78,150,-50) for i in range(13)]
bendy('ground',boxmesh('ground',L,GM))
LOD={}
SKYL=D.materials.new('skylight'); SKYL.use_nodes=True; b=SKYL.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.02,.02,.02,1); b.inputs['Emission Color'].default_value=(1,.66,.34,1); b.inputs['Emission Strength'].default_value=3.2; VENT=D.materials.new('vent'); VENT.use_nodes=True; b=VENT.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.20,.21,.22,1); b.inputs['Roughness'].default_value=.45; b.inputs['Metallic'].default_value=.6
def lod(k,far):
    if not far: return KIT[k]
    if k not in LOD:
        o=D.objects.new('lod',KIT[k]); C.objects.link(o); m=o.modifiers.new('d','DECIMATE'); n=len(KIT[k].polygons); m.ratio=min(1,14000/n); bpy.context.view_layer.update(); LOD[k]=D.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); D.objects.remove(o); print('@ light copy',k,n,'->',len(LOD[k].polygons),flush=True)
    return LOD[k]
def front(k,z,s,y,row,seed):      # one scanned front, cut into columns and floors that can slide like drawers, each with solid stone behind it
    r=random.Random(seed); w=W[k]*z; X=(11,28,46)[row]; M=Tr((s*X,y,0))@Ro(-90 if s>0 else 90,'Z')@Matrix.Scale(z,4); bm=bmesh.new(); bm.from_mesh(lod(k,row>0 or not -14<y<92)); bm.transform(M); hh=H[k]*z; cy=[y-w/2]; cz=[-9.]
    if row==0:
        while cy[-1]+3.2<y+w/2: cy.append(cy[-1]+r.uniform(1.0,2.4))
        cz+=[q for q in(r.uniform(3.8,5),r.uniform(8,10),r.uniform(15,18)) if q<hh-2.5]
    cy.append(y+w/2); cz.append(hh-.9)
    for no,cc in(((0,1,0),cy[1:-1]),((0,0,1),cz[1:-1])):
        for q in cc:
            g=bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=Vector(no)*q,plane_no=no,dist=1e-4); e=[x for x in g['geom_cut'] if isinstance(x,bmesh.types.BMEdge)]
            if e: bmesh.ops.split_edges(bm,edges=e)
    me=D.meshes.new(f'front {k}'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in KIT[k].materials]
    if 'custom_normal' in me.attributes: me.attributes.remove(me.attributes['custom_normal'])
    n=len(me.vertices); co=np.empty(n*3,'f'); me.vertices.foreach_get('co',co); co=co.reshape(-1,3); fc=np.zeros((n,3)); cnt=np.zeros(n); li=np.empty(len(me.loops),'i'); me.loops.foreach_get('vertex_index',li); lt=np.empty(len(me.polygons),'i'); me.polygons.foreach_get('loop_total',lt); ce=np.empty(len(me.polygons)*3,'f'); me.polygons.foreach_get('center',ce); np.add.at(fc,li,np.repeat(ce.reshape(-1,3),lt,axis=0)); np.add.at(cnt,li,1); fc/=np.maximum(cnt,1)[:,None]
    a=np.clip(np.searchsorted(cy,fc[:,1])-1,0,len(cy)-2); b=np.clip(np.searchsorted(cz,fc[:,2])-1,0,len(cz)-2); TB=np.zeros((len(cy)-1,len(cz)-1,4),'f'); TB[...,3]=1; Lb=[]
    for i in range(len(cy)-1):
        t0=.5+max(0,abs(y-14)-10)/70+r.random()*.5; per=r.choice((.55,.7,.9,1.1)); up=r.choice((0,1.5,2.8,4.5)) if row==0 else 0
        for j in range(len(cz)-1):
            if row==0: TB[i,j]=(-s*r.choice((0,.6,1.1,1.7,2.4)) if j or abs(y-YC)>70 else -s*r.choice((0,.25,.5)),up,t0+j*.18,per)
            xs=sorted((s*(X+.95),s*(X+(7 if row==0 else 14)))); Lb.append((*xs,cy[i]+.01,cy[i+1]-.01,cz[j],cz[j+1],0,tuple(map(float,TB[i,j]))))
    top=hh-.9; dp=(7,14,13)[row]; X0=X+1.1      # roofs: tar and gravel, low walls, chimneys, vents, a few lit skylights
    for i in range(len(cy)-1):
        at_=tuple(map(float,TB[i,-1])); y0,y1=cy[i]+.02,cy[i+1]-.02; side=lambda a,b:tuple(sorted((s*(X0+a),s*(X0+b)))); Lb.append((*side(.35,dp-1.3),y0,y1,top,top+.12,1,at_)); Lb.append((*side(dp-1.35,dp-1.1),y0,y1,top,top+.9,0,at_))
        for _ in range(1 if row==0 else 16):
            q=r.uniform(y0,y1-.4); u=r.uniform(1,dp-3.2); w1,w2,hh_,m_=r.choice(((.7,.7,1.9,0),(1.4,1.0,.9,3),(2.4,1.6,1.5,3),(1.8,1.8,2.6,0),(.35,.35,2.4,3),(1.6,.9,.35,2),(1.1,2.2,.3,1))); Lb.append((*side(u,u+w1),q,min(q+w2,y1),top+.05,top+.12+hh_,m_,at_))
    for i,nm in enumerate(('out','rise','t0','per')): me.attributes.new(nm,'FLOAT','POINT').data.foreach_set('value',TB[a,b,i].copy())
    bendy('front',me); bendy('behind',boxmesh('behind',Lb,[BRICK,GM[1],SKYL,VENT]))
import hashlib,time as _t; _a=_t.time(); CACHE=ROOT+'/real/takewalls.blend'; sig=hashlib.md5((SRCME[SRCME.index('def boxmesh('):SRCME.index('# ================= cars, lamps')]).encode()).hexdigest(); hit_=False
if os.path.exists(CACHE):
    with D.libraries.load(CACHE) as (f,to_): hit_=('sig '+sig) in f.texts; to_.meshes=[m for m in f.meshes if m.startswith(('front','behind'))] if hit_ else []
    if hit_:
        for m in to_.meshes:
            for i,x in enumerate(m.materials):      # use this scene's own materials, not the copies that came along
                nm=re_.sub(r'\.\d{3}$','',x.name); m.materials[i]=D.materials.get(nm,x)
            bendy(m.name.split('.')[0].split()[0],m)
if not hit_:
    tris=0
    for row in(0,1,2):
        for s in(-1,1):
            seq=(['stank','skriv','alder','doulton','skriv','cinema','smith','stank','sclater'] if s<0 else ['skriv','smith','alder','stank','doulton','skriv','sclater','cinema']) if row==0 else ['skriv','stank','doulton','skriv','stank']; y=Y0; i=0
            while y<Y1-4:
                k=seq[i%len(seq)]; z=(1.25 if k in('sclater','stank') else 1.12) if row==0 else (1.9 if k=='skriv' else 2.3 if k=='stank' else 1.1); z*=1 if Y1-y-W[k]*z>9 else (Y1-y)/(W[k]*z); z=min(z,2.4); front(k,z,s,y+W[k]*z/2,row,i*7+s+row*50); y+=W[k]*z+.04; i+=1
    D.texts.new('sig '+sig); D.libraries.write(CACHE,{o.data for o in C.objects if o.name.startswith(('front','behind'))}|{D.texts['sig '+sig]},fake_user=True)
print('@ walls ready in',round(_t.time()-_a),'s, saved copy used:',hit_)
print('@ walls',len([o for o in C.objects if o.name.startswith('front')]),'triangles k',sum(len(o.data.polygons) for o in C.objects if o.type=='MESH' and o not in BODY)//1000,flush=True)
# ================= cars, lamps and people ride the ring
cars=[v for k,v in keep.items() if k.startswith('car')]; props={k.split('|')[0]:[] for k in keep if k.startswith('prop')}; [props[k.split('|')[0]].append(v) for k,v in keep.items() if k.startswith('prop')]; r=random.Random(4)
def ride(name,me,x,y,z,rot,v=0,fix=None): o=D.objects.new(name,me); C.objects.link(o); animate(o,lambda t:FM(y+v*t,t)@Tr((x,0,z))@(Ro(rot,'Z') if fix is None else fix)); return o
head=lambda me,up:(90 if up else -90)+(180 if 'skoda' in me.name else 0); glow={}
def lamps(me,x,y,up,v,fwd):       # head and tail lights
    d=1 if up else -1; hd=boxes_[0] if fwd else boxes_[1]
    for sx in(-.62,.62): ride('lite',boxes_[0],x+sx,y+d*2.26,.66,0,v); ride('lite',boxes_[1],x+sx,y-d*2.26,.80,0,v)
def glowmat(n,c,p): m=D.materials.new(n); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(0,0,0,1); b.inputs['Emission Color'].default_value=(*c,1); b.inputs['Emission Strength'].default_value=p; return m
boxes_=[boxmesh('hl',[(-.13,.13,-.03,.03,-.06,.06,0,Z)],[glowmat('headlight',(1,.86,.66),38)]),boxmesh('tl',[(-.15,.15,-.03,.03,-.05,.05,0,Z)],[glowmat('taillight',(1,.03,.015),11)])]; bulb=boxmesh('bulb',[(-.16,.16,-.16,.16,-.05,.05,0,Z)],[glowmat('lamp',(1,.62,.28),45)])
for s in(-1,1):
    y=Y0+4
    while y<Y1-5:
        me=r.choice(cars)[0]
        if not 15<y<24: ride('car',me,s*5.75,y,0,head(me,s>0))
        y+=r.choice((5.6,6.0,6.4,11,17))
for i in range(16):
    up=i%2==0; y=Y0+12+i*20.3+r.uniform(-4,4); v=(5.5 if up else -6.5)
    if up and 5<y<48: continue
    me=r.choice(cars)[0]; x=2.95 if up else -2.95; ride('traffic',me,x,y,0,head(me,up),v); lamps(me,x,y,up,v,True)
me=next(c[0] for c in cars if 'skoda' in c[0].name and 'black' in c[0].name) if any('black' in c[0].name for c in cars) else cars[0][0]; ride('stopper',me,.35,STOP+1.95,0,8)
lampo=props.get('prop street_lamp_01',[]); print('@ lamp size',[tuple(round(v,2) for v in np.ptp(np.array([v.co for v in me.vertices]),axis=0)) for me,_ in lampo],flush=True); LH=max((max((M.to_3x3()@v.co).z for v in me.vertices) for me,M in lampo),default=5)
for s in(-1,1):
    for i,y in enumerate(np.arange(Y0+6,Y1-6,27)):
        for me,M in lampo: q=M.copy(); q.translation=(0,0,0); base=Ro(0 if s<0 else 180,'Z')@(q if M.translation.x<0 else Ro(180,'Z')@q); ride('lamp',me,s*7.9,y,.15,0,fix=base)
        o=ride('lamp glow',bulb,s*7.9,y,LH-.35,0)
        if 1: l=D.lights.new('lamp','POINT'); l.energy=260 if -20<y<110 else 520; l.color=(1,.72,.46); l.shadow_soft_size=.18; q=D.objects.new('lamp light',l); C.objects.link(q); animate(q,lambda t,y=y,s=s:FM(y,t)@Tr((s*7.6,0,LH-.7)))
for a in('metal_trash_can','utility_box_01','trashbag'):
    for me,M in props.get('prop '+a,[]):
        for y in np.arange(Y0+r.uniform(3,20),Y1-5,34): s=r.choice((-1,1)); q=M.to_3x3().to_4x4(); ride('prop',me,s*r.uniform(8.1,8.8),y+r.uniform(-5,5),M.translation.z if M.translation.z<.6 else .15,0,fix=q)
exec(SRC[SRC.index('import glob\ncrowd'):SRC.index('F=list(range')].replace('ppl=[','ppl0=[')); S.render.fps=24; ppl=[]; NM=sorted({a for a,b in crowd.m if b=='run'})
for i in range(46):
    rr=random.Random(i+3); s=rr.choice((-1,1)); d=-1 if i<16 else rr.choice((-1,1)); x=s*rr.uniform(7.9,9.6) if i%4 else s*rr.uniform(1.3,2.0); y=rr.uniform(14,75) if i<26 else rr.uniform(75,Y1-6); v=d*rr.uniform(2.8,4.4)
    if abs(x)<3 and d>0: d=-1; v=-abs(v)
    n=rr.choice(NM); o=D.objects.new('person '+n,crowd.m[n,'run'][0]); C.objects.link(o); animate(o,lambda t,x=x,y=y,v=v,d=d:FM(y+v*t,t)@extras.facing((x,0,.15 if abs(x)>7.2 else 0),(0,d,0),(0,0,1))); ppl.append((o,n,rr.random(),abs(v)/2.7))
# ================= materials: textures stick to the bending stone, damp road, lit windows
for m in D.materials:
    if not m.use_nodes: continue
    n=m.node_tree; o=next((x for x in n.nodes if x.type=='TEX_COORD' and x.outputs['Object'].links),None)
    if m in GM or m is BRICK:
        a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='rest'
        for x in [x for x in n.nodes if x.type=='TEX_COORD']:
            for l in list(x.outputs['Object'].links): n.links.new(a.outputs['Vector'],l.to_socket)
    ramp=next((x for x in n.nodes if x.type=='VALTORGB'),None); ge=next((x for x in n.nodes if x.type=='NEW_GEOMETRY' and x.outputs['Position'].links),None); p=next((x for x in n.nodes if x.type=='BSDF_PRINCIPLED'),None)
    if ramp and ge and p and abs(p.inputs['Roughness'].default_value-.05)<1e-3:        # window glass: someone is home behind some of them
        a=n.nodes.new('ShaderNodeAttribute'); a.attribute_name='rest'; [n.links.new(a.outputs['Vector'],l.to_socket) for l in list(ge.outputs['Position'].links)]; w=n.nodes.new('ShaderNodeTexWhiteNoise'); q=n.nodes.new('ShaderNodeVectorMath'); q.operation='SNAP'; q.inputs[1].default_value=(3,2.4,3.4); n.links.new(a.outputs['Vector'],q.inputs[0]); n.links.new(q.outputs[0],w.inputs[0]); g=n.nodes.new('ShaderNodeMapRange'); g.inputs[1].default_value=.72; g.inputs[2].default_value=1; g.inputs[4].default_value=1.7; n.links.new(w.outputs['Value'],g.inputs[0]); p.inputs['Emission Color'].default_value=(1,.60,.27,1); n.links.new(g.outputs[0],p.inputs['Emission Strength'])
    if n.nodes.get('haze'):
        for x in n.nodes:
            if x.type=='MATH' and x.operation=='DIVIDE' and x.inputs[1].default_value<-100: x.inputs[1].default_value=-760
            if x.type=='EMISSION' and x.outputs[0].links and x.outputs[0].links[0].to_node.name=='haze': x.inputs[0].default_value=(.30,.35,.42,1); x.inputs[1].default_value=.36
for x in GM[0].node_tree.nodes:      # rain-damp tarmac that shines softly, no hard-edged puddles
    if x.type=='MAP_RANGE' and abs(x.inputs[1].default_value-.572)<1e-3: x.inputs[1].default_value=.44; x.inputs[2].default_value=.70
    if x.type=='MIX' and x.data_type=='FLOAT': x.inputs[3].default_value=.13
wn=S.world.node_tree; bg=wn.nodes['Background']; e=bg.inputs[0].links[0].from_socket; hs=wn.nodes.new('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.35; mn=wn.nodes.new('ShaderNodeVectorMath'); mn.operation='MINIMUM'; mn.inputs[1].default_value=(.95,.95,.95); tint=wn.nodes.new('ShaderNodeVectorMath'); tint.operation='MULTIPLY'; tint.inputs[1].default_value=(.80,.93,1.12)
wn.links.new(e,mn.inputs[0]); wn.links.new(mn.outputs[0],hs.inputs['Color']); wn.links.new(hs.outputs[0],tint.inputs[0]); wn.links.new(tint.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=.85
l=D.lights.new('cloud glow','POINT'); l.color=(.72,.85,1); l.shadow_soft_size=16; o=D.objects.new('cloud glow',l); C.objects.link(o); o.location=(0,YC-6,60); o.visible_glossy=False; o.visible_camera=False
for f,e_ in((1,0),(int(3*24),0),(int(8*24),52000),(N,68000)): l.energy=e_; l.keyframe_insert('energy',frame=f)      # storm light left inside the ring once the sky is shut out
# ================= your body: torso and hands keep their own weight, the head only looks around
rig=next(o for o in BODY if o.type=='ARMATURE'); rig.animation_data_clear(); P=BD.Pose(rig); B=rig.pose.bones; hid=[(x,x.show_viewport) for o in BODY if o.type=='MESH' for x in o.modifiers]; [setattr(x,'show_viewport',False) for x,_ in hid]
lean=curve([-1,1.8,3.6,4.5,4.75,5.1,5.8,h-.2,h+.12,h+.7,h+1.8,h+5],[11,10,0,-4,-16,-26,-24,-20,20,14,2,-6])
SR=curve([4.4,4.7,5.0,5.5,6.3,7.2,8.2,h-.3,h,h+.5,h+1.2,h+2.2,h+5],[(.3,.34,-.30),(.52,.36,.04),(.44,.05,-.50),(.42,.22,-.44),(.38,.46,-.22),(.46,.10,-.50),(.36,.48,-.16),(.30,.50,-.08),(.26,.50,-.10),(.25,.46,-.34),(.30,.34,-.55),(.32,.2,-.62),(.32,.2,-.62)])
SL=curve([4.4,4.7,5.0,5.5,6.3,7.2,8.2,h-.3,h,h+.5,h+1.2,h+2.2,h+5],[(-.3,.34,-.30),(-.50,.44,.08),(-.40,.30,-.30),(-.44,.02,-.52),(-.46,.10,-.50),(-.36,.46,-.20),(-.42,.24,-.36),(-.30,.52,-.06),(-.24,.50,-.06),(-.22,.47,-.32),(-.2,.44,-.34),(-.30,.2,-.62),(-.30,.2,-.62)])
S.frame_set(1); P.reset(); E0=Vector((0,B['head'].head.y-.11,B['head'].head.z+.085)); act=D.actions.new('you'); rig.animation_data_create().action=act; ROT={b.name:[] for b in B}; ROOTM=[]
mixv=lambda a,b,w:Vector(a)*(1-w)+Vector(b)*w
for f,t in enumerate(TT):
    P.reset(); sl=ss((t-4.65)/.4); kn=ss((t-h)/.6); lt_=R(float(lean(t))-sl*(1-kn)*slope(t)*.35); yw=R(float(yaw_(t))*.35); U=Vector((0,math.sin(lt_),math.cos(lt_))); Fw=Vector((0,math.cos(lt_),-math.sin(lt_))); q=Matrix.Rotation(-yw,3,'Z'); U=q@U; Fw=q@Fw; X=(-Fw).cross(U); M=Matrix(((X.x,-Fw.x,U.x,0),(X.y,-Fw.y,U.y,0),(X.z,-Fw.z,U.z,0),(0,0,0,1))); eye_=VV[f].translation; M.translation=eye_-(M.to_3x3()@E0)-Fw*.02; ROOTM.append(M.copy()); Mi=M.inverted(); M3=Mi.to_3x3(); p=stride(t)*math.pi; amp=min(1,float(vrun(min(t,4.7)))/4); sd=R(slope(t))
    down=lambda v:M3@(Matrix.Rotation(-sd,3,'X')@Vector(v))      # a direction along the sloping road, in body space
    for s,x in(('l',-1),('r',1)):
        a=math.sin(p+(0 if s=='l' else math.pi)); b=math.cos(p+(0 if s=='l' else math.pi)); wob=.12*noise_(t*2,x)
        th=mixv(mixv(M3@Vector((x*.05,.62*a*amp+.08,-1)),down((x*.22,1,.34+wob)),sl),down((x*.16,.75,-.75)),kn); ca=mixv(mixv(M3@Vector((x*.03,-.12-amp*(.75*max(0,b)+.1),-1)),down((x*.10,1,-.42-wob)),sl),down((x*.10,-1,-.12)),kn); P.aim('thigh_'+s,th); P.aim('calf_'+s,ca); P.aim('foot_'+s,mixv(M3@Vector((0,1,-.35)),down((x*.15,.5,.8)),sl*(1-kn)))
        arm=Vector((x*(.25-.05*a),.24-.26*a*amp,-.44-.17*a*amp+.06*amp)); hnd=mixv(arm,(SR if x>0 else SL)(max(t,4.4)),ss((t-4.4)/.25))+Vector((noise_(t*3,x),noise_(t*3,x+2),noise_(t*3,x+4)))*.006
        T_=Mi@(eye_+Matrix.Rotation(-yw,3,'Z')@hnd); A_=B['upperarm_'+s]; L_=B['lowerarm_'+s]; la,lb=A_.length,L_.length; sh=A_.head.copy(); hd=(M3@Vector((-x*.2,1,.35 if sl<.5 else .1))).normalized(); v=T_-hd*.09-sh; d=min(v.length,(la+lb)*.985); u=v.normalized(); c_=(la*la+d*d-lb*lb)/(2*la*d); pole=M3@Vector((x*.6,-.5,-.6)); pole=(pole-u*pole.dot(u)).normalized(); el=sh+u*la*c_+pole*la*math.sqrt(max(0,1-c_*c_)); P.aim('upperarm_'+s,el-sh); P.aim('lowerarm_'+s,(sh+u*d)-L_.head)
        want=(M3@mixv((-x,0,-.15),(0,.35,-1),sl)).normalized(); sg=1 if s=='r' else -1
        for part in(.5,1):
            P.aim('hand_'+s,hd); lat=(B['index_01_'+s].head-B['pinky_01_'+s].head).normalized(); pn=lat.cross(hd)*sg; pn=(pn-hd*pn.dot(hd)).normalized(); w_=(want-hd*want.dot(hd)).normalized(); an=max(-1.7,min(1.7,math.atan2(pn.cross(w_).dot(hd),pn.dot(w_)))); P.turn('lowerarm_'+s,Quaternion((L_.tail-L_.head).normalized(),an*.5)) if part<1 else P.turn('hand_'+s,Quaternion(hd,an))
        P.curl(s,(38*(1-sl)+14*sl)+5*math.sin(t*3.1+x))
    for b_ in B:
        q=b_.rotation_quaternion.copy()
        if ROT[b_.name] and ROT[b_.name][-1].dot(q)<0: q.negate()
        ROT[b_.name].append(q)
for b_ in B:
    V=np.array([tuple(q) for q in ROT[b_.name]])
    if np.ptp(V,axis=0).max()<1e-6: continue
    for j in range(4): fc=act.fcurve_ensure_for_datablock(rig,f'pose.bones["{b_.name}"].rotation_quaternion',index=j); k=fc.keyframe_points; k.add(len(TT)); co=np.empty(len(TT)*2,'f'); co[::2]=range(len(TT)); co[1::2]=V[:,j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(TT),'i')); fc.update()
P.reset(); [(setattr(b,'scale',(1,1,1)),setattr(b,'location',(0,0,0))) for b in B]; [setattr(x,'show_viewport',v) for x,v in hid]; IDX={round(t*FPS):i for i,t in enumerate(TT)}; animate(rig,lambda t:ROOTM[IDX[round(t*FPS)]],act)
c=cam((0,0,1),(0,9,1),20); c.data.clip_start=.06; c.data.clip_end=900; c.data.dof.use_dof=True; c.data.dof.aperture_fstop=4; foc=curve([0,4.6,5,h,h+.6,h+1.6,h+3,h+5],[16,20,6,3,1.2,6,50,60]); animate(c,lambda t:VV[IDX[round(t*FPS)]]@Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1))))
for f,t in enumerate(TT): c.data.dof.focus_distance=float(foc(t)); c.data.dof.keyframe_insert('focus_distance',frame=f)
S.render.use_motion_blur=True; S.render.motion_blur_shutter=.42; S['expo']=[0.,3.,4.9,h-.4,h+.4,h+1.7,h+2.8,h+5.]; S['expov']=[.62,.66,1.05,1.15,1.95,1.6,1.25,1.25]
q=[v.to_quaternion() for v in VV]; an=[math.degrees(a.rotation_difference(b).angle) for a,b in zip(q,q[1:])]; an=[min(a,360-a) for a in an]; print('@ turn per frame typical',round(float(np.median(an)),1),'most',sorted(((round(a,1),i) for i,a in enumerate(an)),reverse=True)[:5],'| objects',len(C.objects),flush=True)
for o,n,ph,fr in ppl: o['n'],o['ph'],o['fr']=n,ph,fr
for f in(60,112,180,300):
    S.frame_set(f); dg=bpy.context.evaluated_depsgraph_get(); o=C.objects['ground']; m=o.evaluated_get(dg).data; idx=range(0,len(m.vertices),997); print('@ bend mismatch at',f,round(max((m.vertices[i].co-F(*o.data.vertices[i].co,T(f))).length for i in idx if abs(o.data.vertices[i].co.x)<10),4),'m',flush=True)
S['N'],S['hit']=N,HIT; bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/take.blend',compress=False); print('@ scene saved',flush=True)
