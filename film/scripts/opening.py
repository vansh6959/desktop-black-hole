# Shot 1 and 2 together: your desktop cracks and bursts, and behind it is the avenue, now with traffic and people. Film time 0 is where the avenue shot starts.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import throw; from throw import *; from extras import *; import bmesh
START=-4.0; ROOTS={}
eye0=throw.eye; throw.eye=lambda t: eye0(max(t,-.30)); E0=throw.eye(-.3); LENS=17; W=36/LENS; H=W*9/16
def voronoi(n,seed=4):
    r=np.random.default_rng(seed); hit=np.array([.18,.06]); P=[]
    for k in range(n): a=r.random()*2*math.pi; d=1.35*r.random()**1.7; P.append(hit+[d*math.cos(a),d*math.sin(a)*.62])
    P=[p for p in P if abs(p[0])<W/2 and abs(p[1])<H/2]; out=[]
    for p in P:
        poly=[np.array(q) for q in((-W/2,-H/2),(W/2,-H/2),(W/2,H/2),(-W/2,H/2))]
        for q in P:
            if q is p: continue
            m=(p+q)/2; n_=q-p; new=[]
            for i in range(len(poly)):
                a,b=poly[i],poly[(i+1)%len(poly)]; da,db=(a-m)@n_,(b-m)@n_
                if da<=0: new.append(a)
                if da*db<0: new.append(a+(b-a)*da/(da-db))
            poly=new
            if len(poly)<3: break
        if len(poly)>=3: out.append((p,poly))
    return out,hit
def desktop():
    img=D.images.load(ROOT+'/look/desktop.png'); m=D.materials.new('screen'); m.use_nodes=True; n=m.node_tree; n.nodes.remove(n.nodes['Principled BSDF']); e=n.nodes.new('ShaderNodeEmission'); i=n.nodes.new('ShaderNodeTexImage'); i.image=img; g=n.nodes.new('ShaderNodeBsdfGlossy'); g.inputs['Roughness'].default_value=.03; mx=n.nodes.new('ShaderNodeMixShader'); mx.inputs[0].default_value=.018; n.links.new(i.outputs[0],e.inputs[0]); e.inputs[1].default_value=.42; n.links.new(e.outputs[0],mx.inputs[1]); n.links.new(g.outputs[0],mx.inputs[2]); n.links.new(mx.outputs[0],n.nodes['Material Output'].inputs[0])
    ed=D.materials.new('glass edge'); ed.use_nodes=True; b=ed.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.55,.8,.78,1); b.inputs['Roughness'].default_value=.05; b.inputs['Metallic'].default_value=.3; b.inputs['Emission Color'].default_value=(.6,.85,.9,1); b.inputs['Emission Strength'].default_value=.10
    cells,hit=voronoi(230); S.view_layers[0].update()
    for p,poly in cells:
        c=sum(poly)/len(poly); bm=bmesh.new(); uv=bm.loops.layers.uv.new('metres'); f=[bm.verts.new((*(q-c),0)) for q in poly]; k=[bm.verts.new((*(q-c),-.011)) for q in poly]; top=bm.faces.new(f); bm.faces.new(k[::-1]); [bm.faces.new((f[(i+1)%len(f)],f[i],k[i],k[(i+1)%len(f)])) for i in range(len(f))]; me=D.meshes.new('shard')
        for q in bm.faces: q.material_index=0 if q is top else 1
        for q in top.loops: q[uv].uv=((q.vert.co.x+c[0])/W+.5,(q.vert.co.y+c[1])/H+.5)
        bm.to_mesh(me); bm.free(); me.materials.append(m); me.materials.append(ed); o=D.objects.new('shard',me); city().objects.link(o); o['root']=1; o['shard']=[float(c[0]),float(c[1]),float(np.hypot(*(c-hit)))]
def city(): return [c for c in D.collections if c.name.startswith('city')][0]
def cast():
    V=vehicles(); r=np.random.default_rng(41); A=Crowd(); throw.Rig.crowd=A; bye=[]; n=0; first=['cab80','SUV','Sedan','taxi']
    for o in list(S.collection.all_objects):
        if 'root' in o and len(o.children)>20:
            bye+=list(o.children); y=o.matrix_world.translation.y; k=first[n%4] if y<16 and y>-4 else CITYCARS[int(r.integers(len(CITYCARS)))]; n+=1; q=D.objects.new('veh',V[k]); city().objects.link(q); q['root']=1; q.matrix_world=o.matrix_world.copy(); bye.append(o)
    D.batch_remove(list({b.name:b for b in bye}.values())); print('@ old cars out',flush=True)
    for k in range(120):
        sd=float(r.choice([-1,1])); road=r.random()<.35; y=float(r.uniform(11,40) if k<45 else r.uniform(20,150)); x=sd*float(r.uniform(.8,3.4) if road else r.uniform(7.4,9.9)); v=float(r.choice([-1,1],p=[.8,.2])*r.uniform(2.6,4.4)); dx=float(-.25*sd*r.random() if road else 0); o=A.add('run',facing((x,y,.17 if not road else .01),(dx,v,0),(0,0,1)),city()); o['root']=1; o['go']=[dx,v]
    print('@ vehicles',n,'people',len(A.who))
class Street(throw.City):
    def __init__(s):
        super().__init__(); s.ru=np.array(['go' in o for o in s.o]); s.go=np.array([list(o['go']) for o in s.o if 'go' in o]); s.sh=np.array(['shard' in o for o in s.o]); s.sd=np.array([list(o['shard']) for o in s.o if 'shard' in o]); s.p0=s.P[s.ru].copy(); g=np.random.default_rng(6); s.rn=g.random((len(s.sd),6)); s.cm=np.array(camq(E0).to_matrix())
    def at(s,t):
        s.P[s.ru]=s.p0+np.column_stack([s.go*t,np.zeros(len(s.go))]); P,R=super().at(max(t,0.) if t<0 else t)
        f=t/SPEED; d=s.sd; r=s.rn; r0=d[:,2]                                    # shards, in film seconds, seen from where you sit
        c1=ss((f+2.75-r0*.10)/.10); c2=ss((f+1.95-r0*.08)/.10); tb=-1.42+r0*.28+r[:,0]*.10; a=np.maximum(0,f-tb); v=1/(.35+r0); gap=.004*c1*(r[:,1]-.3)+.016*c2*(r[:,2]-.25)
        x=d[:,0]*(1+.004*c1+.012*c2)+(d[:,0]-.18)*a*(1.1+1.3*r[:,3])*v+(r[:,4]-.5)*a*.5; y=d[:,1]*(1+.004*c1+.012*c2)+(d[:,1]-.06)*a*(1.1+1.3*r[:,5])*v-.25*a*a; z=-1.0+gap+a*(.25+1.7*r[:,1])*v+.55*a*a*np.where(r[:,2]<.72,1,-2.2)
        x=np.where(z>-.35,x+np.sign(x)*(z+.35)*1.6,x); q=np.column_stack([x,y,z]); P[s.sh]=E0[:3]+q@s.cm.T
        w1,w2,w3=[(r[:,i]-.5)*k for i,k in((3,9),(4,9),(5,5))]; T=[]
        for i in range(len(d)): b=.010*c1[i]+.03*c2[i]; T.append(s.cm@np.array(Matrix.Rotation(w1[i]*(a[i]+b*.4),3,'X')@Matrix.Rotation(w2[i]*(a[i]+b*.4),3,'Y')@Matrix.Rotation(w3[i]*a[i],3,'Z')))
        R[s.sh]=np.array(T); return P,R
throw.City=Street
if __name__=='__main__':
    m=sys.argv[sys.argv.index('--')+1:]; cast(); desktop()
    if m[0]=='check':
        c=Street(); N=[]; J=[]; pr=pv=None; w=c.ru; Sh=[]
        for i in range(int(START*30),int(6.5*30)):
            t=i/30*SPEED; P,R=c.at(t); e=throw.eye(t); body=P[w]+np.einsum('nij,j->ni',R[w],np.array([0,0,.95])); N.append((round(float(np.linalg.norm(body-e[:3],axis=1).min()),2),round(i/30,2))); Sh.append((round(float(np.linalg.norm(P[c.sh]-e[:3],axis=1).min()),2),round(i/30,2)))
            if pr is not None:
                v=P-pr
                if pv is not None: ac=np.linalg.norm(v-pv,axis=1)*(np.linalg.norm(P-e[:3],axis=1)<60)*~c.sh; k=ac.argmax(); J.append((round(float(ac[k]),2),round(i/30,2),c.k[k]))
                pv=v
            pr=P
        print('@ closest person',sorted(N)[:5]); print('@ closest shard',sorted(Sh)[:3]); print('@ jumps',sorted(J,reverse=True)[:5])
    else:
        out=os.path.join(ROOT,m[0]); w,spp,noise=int(m[1]),int(m[2]),float(m[3]); setup(w,w*9//16//2*2,spp,noise); r=throw.Rig(); os.makedirs(out,exist_ok=True); S.render.image_settings.file_format='JPEG'; S.render.image_settings.quality=98; ex=throw.expo
        for x in m[4:]:
            a=[int(v) for v in x.split(':')]
            for f in (a if len(a)==1 else range(*a)):      # frame 1000 is the start of the avenue shot
                p=f'{out}/{f:04d}.jpg'
                if os.path.exists(p): continue
                t=(f-1000)/FPS; t0=time.time(); throw.Rig.crowd.step(t); r.pose(t*SPEED); S.cycles.use_animated_seed=False; t1=time.time(); S.render.filepath=p; bpy.ops.render.render(write_still=True); print('@',f,'pose',round(t1-t0,1),'render',round(time.time()-t1,1),flush=True)
