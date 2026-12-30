# One unbroken fall around the collision (t=0..6.5 is shot 4, untouched): the floor opens above it, mirrors close in after it, then the yank back.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import collide,throw; from collide import *
T0,T1=-6.,13.9; UP=2.8; Y1=158.
pre=[[-6,-1,-47,266,0,24,-176],[-5.1,-.4,-31,263,2,4,-118],[-4.2,.6,-18,254,-3,-20,-42],[-3.3,.5,-12.5,246.5,-3,-42,6],[-2.4,.3,-9.5,243.5,1,-56,-6],[-1.6,0,-6.5,240.5,-2,-67,-10],[-1.0,0,-4.2,230,-5,-65,-13]]
post=[[7,0,140,60,0,10,-200],[7.8,0,157,60,0,4,-226],[8.8,0,180,60,2,0,-250],[9.8,0,203,60,-2,1,-280],[10.7,0,223,60,1,0,-318],[11.4,0,235,60,0,0,-352],[11.75,0,236,60,0,0,-362],[12.3,0,206,60,0,1,-364],[12.9,.2,125,60.5,1,2,-358],[13.5,0,38,61,0,1,-360],[14.1,0,-44,62,0,0,-360],[14.4,0,-80,62,0,0,-360]]
collide.K=np.vstack([pre,K[:-1],post])
HUB=np.array([0,0,232+UP])
def grow():
    col=[c for c in D.collections if c.name.startswith('city')][0]; V=vehicles_ready(); r=np.random.default_rng(33); bye=[]
    for o in list(col.objects):
        k=o.get('kind'); 
        if k not in('floor','g','car') or 'person' in o.name: continue
        x,y,z=o.matrix_world.translation; cx,cy=o.get('cx',x),o.get('cy',y)
        if o['ci']==1 and k=='g' and abs(x)<11 and abs(y+22)<11: bye.append(o)      # nothing left hanging under the hole
        if k=='car' and abs(x)<12.5 and abs(y+22)<17: continue
        if o['ci']==0 and abs(cx)<70 and -140<cy<240 and not(k=='g' and max(abs(x)+min(o.dimensions.x,11)/2-11,abs(y+22)+min(o.dimensions.y,11)/2-11)<.3):
            q=D.objects.new(o.name,o.data); col.objects.link(q); q.matrix_world=o.matrix_world
            for a in('kind','f','cx','cy','n','v'): 
                if a in o: q[a]=o[a]
            q['ci']=2; q['tid']=float(o.get('tid',-1))+5000 if k=='floor' else -1.
            if k=='car' and abs(y+22)<60: q['v']=0.; 
    D.batch_remove(bye)
    # the crossing itself, cut into small stones; the white bars are cut with them
    road,under,paint=D.materials['road'],D.materials['under'],D.materials['road paint']; N=12; w=22/N; import bmesh
    for i in range(N):
        for j in range(N):
            x,y=-11+(i+.5)*w,-11+(j+.5)*w; bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(w-.03,w-.03,.55),verts=bm.verts); bmesh.ops.bevel(bm,geom=bm.edges[:],offset=.035,segments=2); bmesh.ops.translate(bm,vec=(0,0,-.275),verts=bm.verts); [setattr(f,'material_index',0 if f.normal.z>.9 else 1) for f in bm.faces]
            for s in(-1,1):
                for q in range(-7,8):
                    a0,a1=max(x-w/2+.04,q*1.15-.28),min(x+w/2-.04,q*1.15+.28); b0,b1=max(y-w/2+.04,s*7-2),min(y+w/2-.04,s*7+2)
                    if a1-a0>.05 and b1-b0>.05: f=bm.faces.new([bm.verts.new((u-x,v-y,.006)) for u,v in((a0,b0),(a1,b0),(a1,b1),(a0,b1))]); f.material_index=2
            me=D.meshes.new('stone'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in(road,under,paint)]; u=me.uv_layers.new(name='metres').data
            for p in me.polygons:
                for l in p.loop_indices: c=me.vertices[me.loops[l].vertex_index].co; u[l].uv=(c.x+x,c.y+y) if abs(p.normal.z)>.5 else (c.x+c.y,c.z)
            o=D.objects.new('stone',me); col.objects.link(o); o['kind']='flip'; o['ci']=2; o['off']=[x,y,0.,0.,0.,0.,0.,0.,0.]
    A=throw.Rig.crowd
    for k in range(110):
        a=r.uniform(0,2*math.pi); d=r.uniform(4,20) if k<70 else r.uniform(18,60); f=(math.cos(a),math.sin(a)) if k<70 else (0.,float(r.choice([-1,1]))); p=(math.cos(a)*d,math.sin(a)*d) if k<70 else (float(r.choice([-1,1])*r.uniform(9,10.9)),float(r.uniform(-60,90))); v=float(r.uniform(3,4.8))
        if k<70 and max(abs(p[0]),0)>10.8 and abs(p[1])>10.8: continue
        A.add('run',facing((*p,HUB[2]),(*f,0),(0,0,1)),col,kind='flee',ci=2,off=[f[0]*v,f[1]*v,0.,0.,0.,0.,0.,0.,0.])
    # mirrors: three walls of a prism, in panels
    m=D.materials.new('mirror'); m.use_nodes=True; b=m.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.93,.95,.96,1); b.inputs['Metallic'].default_value=1; b.inputs['Roughness'].default_value=.0
    e=D.materials.new('mirror edge'); e.use_nodes=True; b=e.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.35,.5,.5,1); b.inputs['Roughness'].default_value=.05
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); bmesh.ops.scale(bm,vec=(.07,3.99,.997),verts=bm.verts); bmesh.ops.bevel(bm,geom=bm.edges[:],offset=.03,segments=1); [setattr(f,'material_index',0 if abs(f.normal.x)>.99 else 1) for f in bm.faces]; me=D.meshes.new('mirror'); bm.to_mesh(me); bm.free(); me.materials.append(m); me.materials.append(e)
    for s in range(3):
        for i in range(5):
            for j in range(6): o=D.objects.new('mirror',me); col.objects.link(o); o.scale=(1,1,3.6); o['kind']='mirror'; o['ci']=3; o['off']=[float(s),float(i),float(j),*[float(q) for q in r.random(6)]]
def vehicles_ready(): return {m.name[4:]:m for m in D.meshes if m.name.startswith('veh ')}
class Whole(collide.City):
    def __init__(s):
        super().__init__(); c=s.ci==2; r=np.random.default_rng(9); T={a:(r.random()<.6,r.choice((-1,1)),r.uniform(-5.4,-2.6)) for a in np.unique(s.tid[c&s.fl])}
        for i in np.flatnonzero(c&s.fl): a=T[s.tid[i]]; s.q[i]=a[0]*a[1]; s.t0[i]=a[2]
        s.c2=c; s.w2=c&s.on&(s.f>0); s.fp=s.k=='flip'; s.fe=s.k=='flee'; s.mi=s.k=='mirror'; s.fa=s.k=='faller'; g=np.random.default_rng(2); n=int(s.fa.sum()); a=g.random(n)*6.28; d=g.uniform(1.5,8,n); s.gp=np.column_stack([d*np.cos(a),d*np.sin(a),np.full(n,HUB[2]+.05)])
    def at(s,t):
        P,R=super().at(t); c=s.c2&~s.fp&~s.fe
        if c.any():
            P[c]=P[c]*[1,1,1]+[0,22,HUB[2]]; P[s.w2,0]+=(s.sgn*2.4*ss((t+5.6-s.f*.02)/1.4)*np.sin(t*1.7+s.f*.55))[s.w2]
        if s.fe.any(): P[s.fe]=s.P[s.fe]+np.column_stack([s.off[s.fe,0]*(t+3.),s.off[s.fe,1]*(t+3.),np.zeros(s.fe.sum())])
        if s.fp.any():      # the crossing: rings turn against each other, sink like a spiral stair, and stand up around the hole
            x,y=s.off[s.fp,0],s.off[s.fp,1]; r=np.hypot(x,y); th=np.arctan2(y,x); ring=np.round(r/1.83); on=r<10.9; di=np.where(ring%2==0,1,-1); o=ss((t+3.35-r*.075)/1.75)*on; early=ss((t+4.0-ring*.04)/.5)*on; turn=di*(1.25*ss((t+3.75)/2.6)+.16*np.maximum(0,t+3.5))*on; r2=r+(10.3+.12*ring-r)*.93*o; z=-early*(.62*(ring%2)+.06*ring)-o*(11-r)*1.05; h=th+turn
            P[s.fp]=np.column_stack([r2*np.cos(h),r2*np.sin(h),HUB[2]+z]); a=-o*np.radians(97); X=np.zeros((len(r),3,3)); ax=np.column_stack([-np.sin(th),np.cos(th),0*th]); K_=np.zeros_like(X); K_[:,0,2]=ax[:,1]; K_[:,1,2]=-ax[:,0]; K_[:,2,0]=-ax[:,1]; K_[:,2,1]=ax[:,0]; X=np.eye(3)+np.sin(a)[:,None,None]*K_+(1-np.cos(a))[:,None,None]*(K_@K_); cc,sn=np.cos(turn),np.sin(turn); Z=np.zeros_like(X); Z[:,0,0]=cc; Z[:,0,1]=-sn; Z[:,1,0]=sn; Z[:,1,1]=cc; Z[:,2,2]=1; R[s.fp]=Z@X
        if s.fa.any() and t<-.1:      # the ones on the crossing drop through first, and become the ones who fall beside you
            u=ss((t+2.75)/2.6); q=s.gp.copy(); q[:,2]=np.minimum(q[:,2],HUB[2]+.05-1.2*float(ss((t+3)/.5))); P[s.fa]=q*(1-u)+P[s.fa]*u
        if s.mi.any():
            o=s.off[s.mi]; y=eye(min(t,11.6))[1]-5+o[:,2]*4; td=6.6+(5-o[:,2])*.13+o[:,3]*.45; u=ss((t-td)/.8); inr=4.6+.9*math.sin((t-7.6)*1.3)*float(ss((t-8)/1)); side=inr*2*math.sqrt(3); wd=side/5; a=o[:,0]*2*math.pi/3+.38*(t-7.5); v=(o[:,1]-2)*wd; c_,s_=np.cos(a),np.sin(a); Pd=np.column_stack([inr*c_-v*s_,y,60+inr*s_+v*c_]); X=np.zeros((len(o),3,3)); X[:,0,0]=c_; X[:,2,0]=s_; X[:,0,2]=-s_; X[:,2,2]=c_; X[:,1,1]=1
            # before they lock in they spin along the walls of the canyon
            Pf=np.column_stack([17*c_-v*s_,y+12*o[:,5],60+17*s_+v*c_]); b=(1-u)*(o[:,7]-.5)*9; cb,sb=np.cos(b),np.sin(b); Yr=np.zeros_like(X); Yr[:,0,0]=cb; Yr[:,0,1]=-sb; Yr[:,1,0]=sb; Yr[:,1,1]=cb; Yr[:,2,2]=1; P[s.mi]=Pf*(1-u[:,None])+Pd*u[:,None]; R[s.mi]=X@Yr
        return P,R
throw.City=Whole
def daylight(t,L=[]):      # the street above stops blocking the light, tower by tower, while it comes apart
    if not L:
        g=np.random.default_rng(12); W={}
        for o in S.collection.all_objects:
            if o.get('ci')==2: L.append([o,-2.9+2.3*W.setdefault(o.get('tid',-1) if o.get('kind')=='floor' else o.name,g.random()),True])
    for q in L:
        on=t<q[1]
        if on!=q[2]: q[2]=on; q[0].visible_shadow=on; q[0].visible_diffuse=on
base=throw.expo; throw.expo=lambda t: (2.1+(2.75-2.1)*float(ss((t+1.7)/1.6)) if t<0 else base(t)+.45*float(ss((t-7.3)/1))-.35*float(ss((t-11.8)/.8))+.0)
if __name__=='__main__':
    open_up(); cast(); grow(); m=sys.argv[sys.argv.index('--')+1:]
    if m[0]=='check':
        c=Whole(); B=c.fl; half=np.array([max(abs(v) for q in o.bound_box for v in q[:2]) for o in c.o])[B]; pr=pv=None; J=[]; N=[]; Mi=[]; fl=[]
        for i in range(int(T0*30),int(T1*30)+1):
            t=i/30; P,R=c.at(t); e=eye(t); L=np.einsum('nji,nj->ni',R[B],e[:3]-P[B]); q=np.column_stack([np.abs(L[:,0])-half,np.abs(L[:,1])-half,np.maximum(-L[:,2],L[:,2]-3)]); N.append((round(float(np.linalg.norm(np.maximum(q,0),axis=1).min()),2),round(t,2)))
            if t>7.5: L=np.einsum('nji,nj->ni',R[c.mi],e[:3]-P[c.mi]); Mi.append((round(float(np.linalg.norm(np.maximum(np.abs(L)-[.04,2,1.8],0),axis=1).min()),2),round(t,2)))
            if t<0: fl.append((round(float(np.linalg.norm(P[c.fp]-e[:3],axis=1).min()),2),round(t,2)))
            if pr is not None:
                v=P-pr
                if pv is not None: ac=np.linalg.norm(v-pv,axis=1)*(np.linalg.norm(P-e[:3],axis=1)<110)*(P[:,2]>-100); k=ac.argmax(); J.append((round(float(ac[k]),2),round(t,2),str(c.k[k])))
                pv=v
            pr=P
        print('@ walls',sorted(N)[:5]); print('@ mirrors',sorted(Mi)[:4]); print('@ stones',sorted(fl)[:4]); print('@ jumps per 1/30 s',sorted(J,reverse=True)[:12]); print('@ objects',len(c.o))
    else:
        out=os.path.join(ROOT,m[0]); w,spp,noise=int(m[1]),int(m[2]),float(m[3]); setup(w,w*9//16//2*2,spp,noise); sun_at(34); S.cycles.max_bounces=12; S.cycles.glossy_bounces=10; r=throw.Rig(); os.makedirs(out,exist_ok=True); S.render.image_settings.file_format='JPEG'; S.render.image_settings.quality=98
        for x in m[4:]:
            a=[int(v) for v in x.split(':')]; 
            for f in (a if len(a)==1 else range(*a)):      # frame 1000 is t=0
                p=f'{out}/{f:04d}.jpg'
                if os.path.exists(p): continue
                t=(f-1000)/FPS; t0=time.time(); throw.Rig.crowd.step(t); r.pose(t); daylight(t); t1=time.time(); S.render.filepath=p; bpy.ops.render.render(write_still=True); print('@',f,'pose',round(t1-t0,1),'render',round(time.time()-t1,1),flush=True)
