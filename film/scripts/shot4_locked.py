# The collision: a second city comes down upside down and the towers of both slide between each other like teeth.
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import throw; from throw import *; from extras import *
DUR=6.5; PIT=44; HT=122.; throw.SPEED=1.
K=np.array([[-.5,0,-3,214,-6,-58,-14],[0,0,0,206,0,-62,0],[.9,-1,4,189,16,-68,24],[1.8,1.2,12,158,10,-46,48],[2.6,2,26,123,-4,-12,36],[3.3,0,44,94,-7,20,8],[4.0,-2,63,76,4,12,-26],[4.8,0,84,64,3,0,-72],[5.6,1,105,59,0,4,-122],[6.6,0,130,60,0,10,-182],[7,0,140,60,0,10,-200]],float)
HITS=((1.25,.8),(2.75,1.),(4.15,1.2),(5.3,1.6))      # when the falling city slams to a stop
def eye(t):
    k=int(np.clip(np.searchsorted(K[:,0],t)-1,0,len(K)-2)); a,b=K[k],K[k+1]; h=b[0]-a[0]; u=(t-a[0])/h
    m=lambda i:(K[i+1,1:]-K[i-1,1:])/(K[i+1,0]-K[i-1,0]) if 0<i<len(K)-1 else np.zeros(6)
    p=(2*u**3-3*u*u+1)*a[1:]+(u**3-2*u*u+u)*h*m(k)+(-2*u**3+3*u*u)*b[1:]+(u**3-u*u)*h*m(k+1)
    j=sum(q*math.exp(-(t-t0)*6)*math.sin((t-t0)*34)*(t>t0) for t0,q in HITS)
    p[3]+=.6*math.sin(t*7.1)+.35*math.sin(t*13.3+1)+1.6*j; p[4]+=.5*math.sin(t*6.1+2)+.3*math.sin(t*12.1)+1.3*j; p[5]+=.9*math.sin(t*4.9)+2.2*j; p[0]+=.05*j; return p
def path(t): return sum(eye(t+d) for d in np.linspace(-.22,.22,7))/7      # where you go, without the shaking
def cast():
    # new traffic, then everyone who lives here
    V=vehicles(); r=np.random.default_rng(21); col=[c for c in D.collections if c.name.startswith('city')][0]
    for o in list(col.objects):
        if o.data and o.data.name.startswith('car') : o.data=V[(CITYCARS+BIG)[int(r.integers(len(CITYCARS)+len(BIG)))] if o['kind']=='car' else CITYCARS[int(r.integers(len(CITYCARS)))]]
    c=City(); near=c.fl&(np.abs(c.cx)<23)&(c.q==0)&(c.cy>-30)&(c.cy<230); A=Crowd(); done=set()
    for i in r.permutation(np.flatnonzero(near)):
        o=c.o[i]; f=int(c.f[i]); key=(c.tid[i],f//3)
        if not o.data.name.startswith('floor') or f<4 or key in done or len(done)>=64 or max(o.dimensions)<20: continue
        done.add(key); sd=-1 if c.cx[i]>0 else 1; go=float((1 if r.random()<.8 else -1)*(1 if c.ci[i]==0 else 1)*r.uniform(2.2,3.8)); y0=c.cy[i]-math.copysign(9.5,go)+math.copysign(r.uniform(0,3),go); A.add('run',facing((c.cx[i]+sd*10.62,y0,c.P[i,2]+1.5),(0,go,0),(sd,0,0)),col,kind='runner',ci=int(c.ci[i]),tid=float(c.tid[i]),cx=float(c.cx[i]),cy=float(c.cy[i]),n=0,f=f,hz=float(c.P[i,2]),go=min(3.,abs(go))*math.copysign(1,go))
    for x in (-22,22):
        for j in range(-1,5):
            n=c.top.get((0,x,j*PIT))
            for k in range(3) if n else (): a=r.uniform(-7,7); go=float(r.uniform(1.8,2.6)); A.add('run',facing((x+a,j*PIT-8+k*1.7,n*3+.45),(0,1,0),(0,0,1)),col,kind='runner',ci=0,tid=-5.,cx=float(x),cy=float(j*PIT),n=0,f=0,hz=0.,go=go)
    for k in range(150): x=float(r.choice([-1,1])*r.choice([r.uniform(9.2,10.8),r.uniform(0,6)],p=[.7,.3])); v=float(r.choice([-1,1])*r.uniform(3,4.6)); A.add('run',facing((x,r.uniform(-50,240),.17 if abs(x)>9 else .01),(0,v,0),(0,0,1)),col,kind='car',ci=0,v=v)
    for k in range(20): a=k*2.4; near=k<6; d=2.6+1.6*r.random() if near else 4.2+5.2*r.random(); A.add('fall',Matrix.Identity(4),col,kind='faller',ci=0,off=[float(q) for q in(d*math.cos(a)*.8,d*math.sin(a)+(3 if near else 7),-4.2-4*r.random() if near else -9-26*r.random(),r.uniform(-.8,.8),r.uniform(-1.2,1.2),r.uniform(-2.2,2.5),r.random(),r.random(),r.random())])
    throw.Rig.crowd=A; print('@ people',len(A.who),'on walls',len(done)); return A
def height(t): return 232-(232-HT)*(.22*ss((t+.5)/1.8)+.28*ss((t-1.35)/1.45)+.30*ss((t-2.85)/1.35)+.20*ss((t-4.25)/1.1))
def open_up():
    # daylight: the sky city is narrower than the one below and most of its paving has fallen away
    r=np.random.default_rng(8); gone=set(); bye=[]; spot=lambda x,y:(math.floor((x+22)/11),math.floor((y+22)/11))
    for o in list(S.collection.all_objects):
        if o.get('ci')==1 and o.get('kind')!='still':
            x,y,z=o.matrix_world.translation; big=o.data.name.startswith('box') and o.dimensions.x>10 and o.dimensions.y>10
            if abs(o.get('cx',x))>95 or (big and o.dimensions.x<12 and r.random()<(.45 if abs(x)<12 else .85)): (gone.add(spot(x,y)) if big else None); bye.append(o)
    D.batch_remove(bye); bye=[]
    for o in list(S.collection.all_objects):      # nothing painted or parked on paving that is gone
        if o.get('ci')==1 and (o.get('kind')=='car' or (o.get('kind')=='g' and o.dimensions.x<10.9 and spot(*o.matrix_world.translation[:2]) in gone)): bye.append(o)
    D.batch_remove(bye)
    L=D.materials['ceiling lamp'].node_tree.nodes
    for n in L:
        if n.type=='MATH' and n.operation=='GREATER_THAN': n.inputs[1].default_value=.80
        if n.type=='MATH' and n.operation=='MULTIPLY' and n.inputs[1].default_value>10: n.inputs[1].default_value=9
def sun_at(az):
    # turn the sky so its sun stands at this compass angle (0 = straight ahead)
    e=[n for n in S.world.node_tree.nodes if n.type=='TEX_ENVIRONMENT'][0].image; w,h=e.size; a=np.empty(w*h*4,np.float32); e.pixels.foreach_get(a); a=a.reshape(h,w,4)[...,:3].sum(2); v,u=np.unravel_index(a.argmax(),a.shape); f=2*math.pi*((u+.5)/w-.5); d=math.atan2(math.sin(f),-math.cos(f)); want=math.pi/2-math.radians(az); [n for n in S.world.node_tree.nodes if n.type=='MAPPING'][0].inputs['Rotation'].default_value[2]=d-want; print('@ sun height',round(math.degrees(((v+.5)/h-.5)*math.pi),1))
class City:
    def __init__(s):
        s.o=[o for o in S.collection.all_objects if o.get('kind','still')!='still']; g=lambda k,d:np.array([o.get(k,d) for o in s.o],float)
        s.M=np.array([np.array(o.matrix_world) for o in s.o]); s.P=s.M[:,:3,3].copy(); s.R=s.M[:,:3,:3]/np.linalg.norm(s.M[:,:3,:3],axis=1)[:,None,:]; s.k=np.array([o['kind'] for o in s.o]); s.isbay=s.fl=s.k=='floor'; s.att=s.k=='runner'; s.on=s.fl|s.att; s.z=np.where(s.att,g('hz',0),s.P[:,2]); s.go=g('go',0); s.off=np.array([list(o.get('off',(0,0,0,0,0,0,0,0,0))) for o in s.o],float)
        s.ci=g('ci',0); s.f=g('f',0); s.cx=np.where(s.on,g('cx',0),s.P[:,0]); s.cy=np.where(s.on,g('cy',0),s.P[:,1]); s.v=g('v',0); s.tid=g('tid',-1); s.gear=np.zeros(len(s.o))
        top={(c,x,y):n for c,x,y,n in zip(s.ci,g('cx',0),g('cy',0),g('n',0)) if n}; s.top=top
        # tallest neighbour in the other city, which will slide past this tower (the other city is turned over, so its x is mirrored)
        s.opp=np.array([max(top.get((1-c,-x,y+q),0) for q in ((-44,0) if c==0 else (0,44))) if fl else 0 for c,x,y,fl in zip(s.ci,s.cx,s.cy,s.on)])*3+7.
        T=np.linspace(-6,7,1301); H=np.array([height(a) for a in T]); s.t_in=np.interp(-(s.z+s.opp+4),-H,T,right=99)     # when the other tip reaches this floor
        t0={}
        for a,b,c in zip(s.tid[~s.att],s.t_in[~s.att],s.f[~s.att]): t0[a]=min(t0.get(a,99),b-.035*c)
        r=np.random.default_rng(3); s.tw={a:(r.random()<.62,r.choice((-1,1))*r.choice((1,1,2)),r.random()) for a in t0}; s.t0=np.array([min(t0.get(a,9.),5.2+s.tw.get(a,(0,0,0))[2])-1.7-s.tw.get(a,(0,0,0))[2]*.5 for a in s.tid]); s.q=np.array([s.tw.get(a,(0,0,0))[0]*s.tw.get(a,(0,0,0))[1] for a in s.tid]); s.q[~s.fl]=0
        s.sgn=np.where(s.f%2==0,1,-1)*np.where(s.f%3==2,1.35,.8); s.h=r.random(len(s.o))
    def at(s,t):
        P=s.P.copy(); R=s.R.copy(); H=height(t); P[:,1]+=s.v*t+s.go*t
        # storeys turn a quarter, one after another, before the other city gets there
        a=s.q*np.pi/2*ss((t-s.t0-.035*s.f)/1.35); c,sn=np.cos(a),np.sin(a); X=np.zeros((len(P),3,3)); X[:,0,0]=c; X[:,0,1]=-sn; X[:,1,0]=sn; X[:,1,1]=c; X[:,2,2]=1; R=np.einsum('nij,njk->nik',X,R)
        # storeys part like a comb as the other tower drives in, and keep grinding past each other
        d=s.z-(H-s.opp); P[:,0]+=np.where(s.on&(s.f>0),s.sgn*(3.0*np.exp(-((d-5)/9.)**2)+2.2*ss((d-6)/25)*np.sin(t*1.5+s.f*.55)),0)
        # every slam runs through the ground as a wave
        for t0,q in HITS:
            rr=np.hypot(s.cx,s.cy-40)-(t-t0)*75; P[:,2]+=q*1.5*np.exp(-(rr/16.)**2)*float(ss((t-t0)/.15))
        # the sky city: paving tiles swing open so daylight falls through, then the whole of it is turned over and lowered
        up=s.ci==1; g=(s.k=='g')&up&(np.abs(s.P[:,2]+.7)<.01); loose=g&(s.h<.42); P[loose,2]-=(3+9*s.h[loose]/.42)*1.
        P[up,1]+=22; P[up,0]*=-1; P[up,2]=H-P[up,2]; R[up]=np.diag([-1.,1,-1])@R[up]
        # far ahead, both cities twist together like a drill
        cy=eye(t)[1]; yy=np.where(up,s.cy+22,s.cy); dd=np.maximum(0,yy-cy-75); a=math.radians(.42)*float(ss((t-1.6)/2.6))*dd*dd/(dd+50); c,sn=np.cos(a),np.sin(a); z0=62.; x,z=P[:,0].copy(),P[:,2]-z0; P[:,0]=c*x+sn*z; P[:,2]=-sn*x+c*z+z0; X=np.zeros((len(P),3,3)); X[:,0,0]=c; X[:,0,2]=sn; X[:,1,1]=1; X[:,2,0]=-sn; X[:,2,2]=c; R=np.einsum('nij,njk->nik',X,R)
        # people torn loose with you: they hang around you like skydivers, then are swept on ahead
        w=s.k=='faller'
        if w.any():
            e=path(t); o=s.off[w]; u=float(ss((t-2.3)/1.9)); q=np.column_stack([o[:,0]+o[:,3]*(t-1.4),o[:,1]*(1-u)+(o[:,1]*.3+22+o[:,6]*26)*u+o[:,4]*(t-1.4),o[:,2]*(1-u)+(o[:,2]+26)*.55*u+o[:,5]*(t-1.4)]); q[:,0]=np.clip(q[:,0],-7.6,7.6); P[w]=e[:3]+q; T=[]
            for a in o: T.append(np.array(Matrix.Rotation(a[7]*2*math.pi+t*(a[6]-.5)*2.6,3,Vector((a[7]-.5,a[8]-.5,.35)).normalized())@Matrix.Rotation(-1.1+a[8],3,'X')))
            R[w]=np.array(T)
        return P,R
throw.City=City; throw.eye=eye; throw.expo=lambda t:2.75+.6*float(ss((t-2)/2))+.85*float(ss((t-4.2)/1.4))
if __name__=='__main__': open_up(); A=cast()
if __name__=='__main__' and 'check' in sys.argv:
    c=City(); W=np.array([13 if o.data.name.split('.')[0] in('x',) else 0 for o in c.o]); pr=pv=None; J=[]; N=[]; ov=[]; t_=time.time(); B=c.fl; half=np.array([max(abs(v) for q in o.bound_box for v in q[:2]) for o in c.o])
    for i in range(0,int(DUR*60)+1):
        t=i/60; P,R=c.at(t); e=eye(t); L=np.einsum('nji,nj->ni',R[B],e[:3]-P[B]); hb=half[B]; q=np.column_stack([np.abs(L[:,0])-hb,np.abs(L[:,1])-hb,np.maximum(-L[:,2],L[:,2]-3)]); N.append((round(float(np.linalg.norm(np.maximum(q,0),axis=1).min()),2),round(t,2)))
        if pr is not None:
            v=P-pr
            if pv is not None: ac=np.linalg.norm(v-pv,axis=1)*(np.linalg.norm(P-e[:3],axis=1)<150); J.append((round(float(ac.max()),3),round(t,2),c.k[ac.argmax()]))
            pv=v
        pr=P; w=c.k=='faller'; near=min(globals().get('near',99),float(np.linalg.norm(P[w]-e[:3],axis=1).min()))
    N.sort(); J.sort(reverse=True); print('@ closest wall (m, s)',N[:6]); print('@ biggest sudden changes',J[:6],'typical',J[len(J)//2][0]); print('@ closest person (m)',round(near,1)); print('@ objects',len(c.o),'seconds',round(time.time()-t_,1))
elif __name__=='__main__':
    a=sys.argv[sys.argv.index('--')+1:]; out=os.path.join(ROOT,a[0]); w,spp,noise=int(a[1]),int(a[2]),float(a[3]); setup(w,w*9//16,spp,noise); sun_at(34); r=throw.Rig(); os.makedirs(out,exist_ok=True); S.render.image_settings.file_format='PNG'
    for x in a[4:]:
        L=[int(x)] if '-' not in x else range(*[int(v) for v in x.split('-')[0:2]],int(x.split('-')[2]) if x.count('-')>1 else 1)
        for f in L:
            p=f'{out}/{f:04d}.png'
            if os.path.exists(p): continue
            t0=time.time(); A.step(f/FPS); r.pose(f/FPS); t1=time.time(); S.render.filepath=p; bpy.ops.render.render(write_still=True); print('@',f,'pose',round(t1-t0,1),'render',round(time.time()-t1,1),flush=True)
