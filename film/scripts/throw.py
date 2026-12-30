# The throw: where every bay, slab and the eye is at any moment. Seconds in, matrices out.
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy,math; import numpy as np; from mathutils import Matrix,Quaternion; from base import *
FPS=60; SPEED=1/1.3;      # story seconds per second of film
DUR=6.5; S=bpy.context.scene; D=bpy.data
def ss(x): x=np.clip(x,0,1); return x*x*x*(x*(6*x-15)+10)
def bump(t,a,b,c,d): return ss((t-a)/(b-a))*(1-ss((t-c)/(d-c)))
# --- the eye: thrown, not walking.  t, x, y, z, yaw, pitch, roll (degrees)
K=np.array([[-.4,.6,-2,1.70,1,3,1],[0,.6,-2,1.70,0,3,1],[.38,.55,-2.5,1.62,-2,7,3],[.75,.2,1.5,2.7,4,-9,-7],[1.2,-2.2,13,5.6,10,-4,-34],[1.7,-5.4,26,9.0,2,-2,-78],[2.2,-5.2,39,10.4,-8,2,-96],[2.75,-1.6,54,8.2,3,-3,-50],[3.3,.6,69,6.2,2,4,-8],[3.8,.2,83,7.4,-5,7,38],[4.4,-.8,98,9.4,3,16,95],[5.0,.3,113,11,0,28,158],[5.5,1,124,12,0,34,190]],float)
def eye(t):
    k=int(np.clip(np.searchsorted(K[:,0],t)-1,0,len(K)-2)); a,b=K[k],K[k+1]; h=b[0]-a[0]; u=(t-a[0])/h
    m=lambda i:(K[i+1,1:]-K[i-1,1:])/(K[i+1,0]-K[i-1,0]) if 0<i<len(K)-1 else np.zeros(6)
    p=(2*u**3-3*u*u+1)*a[1:]+(u**3-2*u*u+u)*h*m(k)+(-2*u**3+3*u*u)*b[1:]+(u**3-u*u)*h*m(k+1)
    q=float(ss((t-.35)/.3)); jerk=sum(a0*math.exp(-(t-t0)*7)*math.sin((t-t0)*38)*(t>t0) for t0,a0 in((.36,1.),(1.62,.7),(3.05,.9),(3.55,.6)))
    p[3]+=q*(.7*math.sin(t*9.1)+.4*math.sin(t*17.3+1))+2.2*jerk; p[4]+=q*(.6*math.sin(t*7.7+2)+.4*math.sin(t*15.1))+1.7*jerk; p[5]+=q*1.0*math.sin(t*6.3)+2.5*jerk; p[0]+=.05*jerk; p[2]+=.012*math.sin(t*3.1)
    return p
# --- gears cut into the walls: side, y, z, radius, start, quarter turns, seconds
G=[(-1,31,13,6.6,1.0,2,1.5),(1,24,10,5.0,.75,-1,1.0),(-1,49,10,6.2,1.7,-2,1.4),(1,46,14,7.5,1.5,1,1.3),(1,64,11,6.2,2.3,-2,1.5),(-1,69,14,7.6,2.5,1,1.3),(-1,92,11,6.5,3.2,2,1.6),(1,97,13,7.5,3.3,-1,1.4),(1,120,12,8,3.7,2,1.3),(-1,121,14,8,3.8,-2,1.3)]
G+=[(sd,y+(6 if sd>0 else 0),13.5,10.2,1.3+((y//22)*5+(sd>0)*3)%7*.33,3*(1 if (y//22+(sd>0))%2 else -1),2.6) for y in range(146,280,22) for sd in(-1,1)]
class City:
    def __init__(s):
        A=[]; 
        for o in S.collection.all_objects:
            k='cell' if 'b' in o else 'ground' if 'g' in o else 'bulk' if 'bulk' in o else 'root' if 'root' in o else None
            if k: A.append((o,k))
        s.o=[o for o,_ in A]; s.k=np.array([k for _,k in A]); s.M=np.array([np.array(o.matrix_world) for o in s.o]); s.P=s.M[:,:3,3].copy(); s.sc=np.linalg.norm(s.M[:,:3,:3],axis=1); s.R=s.M[:,:3,:3]/s.sc[:,None,:]
        s.f=np.array([o.get('f',-9) for o in s.o]); s.side=np.array([o.get('s',0) for o in s.o]); g=np.random.default_rng(4); s.h=g.random((len(A),3)); s.cell=s.k=='cell'; s.walls=s.cell&(s.f>=0)
        s.fire=np.array(['fire' in o.data.name if o.data else False for o in s.o]); s.isbay=np.array([o.data is not None and o.data.name.startswith('cell') for o in s.o])
        s.b=np.array([o.get('b',o.get('bulk',-1)) for o in s.o]); s.by=np.zeros(len(A)); [s.by.__setitem__(s.b==b,s.P[s.b==b,1].mean()) for b in set(s.b) if b>=0]
        s.dy=np.array([o.get('ay',o.matrix_world.translation.y)-o.matrix_world.translation.y for o in s.o])
        s.stop=np.full(len(A),99.); s.gear=np.full(len(A),-1)
        # middle of each bay, so it turns about itself
        s.mid=s.P+np.where(s.cell[:,None],np.einsum('nij,j->ni',s.R,np.array([1.5,0,1.5])),0)
        for i,(sd,yc,zc,r,t0,q,T) in enumerate(G):          # who belongs to which gear is settled once, so nothing ever jumps
            y=s.mid[:,1]+s.slide(t0-.4); hit=s.walls&(s.side==sd)&(s.gear<0)&s.isbay&((y-yc)**2+(s.mid[:,2]-zc)**2<r*r); s.gear[hit]=i; s.stop[hit]=t0-.4
    def slide(s,t):
        t=s.stop-.09*np.logaddexp(0,(s.stop-t)/.09); a=np.zeros(len(s.P))
        for k in range(4): a+=(3,3,-3,3)[k]*ss((t-(.55+k*.95+.07*(s.f%5)+np.clip(s.mid[:,1],0,140)*.004))/.62)
        return np.where(s.walls&(s.f>=2),a*np.where(s.f%2==0,1,-1)*np.where(s.f%3==2,2,1)*s.side,0)
    def at(s,t):
        P=s.P.copy(); R=s.R.copy(); mid=s.mid.copy(); cam=eye(t); far=mid[:,1]-cam[1]; w=s.walls; n=-s.side.astype(float)
        go=ss((t-.45)/.5)
        # 1 floors run past each other like drawers, one bay at a time, with a hard stop
        slide=s.slide(t); P[:,1]+=slide; mid[:,1]+=slide
        # 2 single bays push out of the wall and sink back
        ph=(t*.85+s.h[:,0]*3.1+mid[:,1]*.02)%1.55; push=(.35+1.9*s.h[:,1])*bump(ph,0,.42,.75,1.2)*go*(s.h[:,2]<.42)*s.isbay*(s.f>=1)*w*(1-ss((t-s.stop+.45)/.42))
        # 3 gears
        for i,(sd,yc,zc,r,t0,q,T) in enumerate(G):
            hit=s.gear==i
            if t<t0-.35 or not hit.any(): continue
            rad=np.hypot(mid[:,1]-yc,s.mid[:,2]-zc)
            for ring,sgn,o2 in ((hit&(rad>=r*.52),1,2.2),(hit&(rad<r*.52),-1,3.3)):
                if not ring.any(): continue
                out=float(ss((t-t0+.35)/.35)); a=sgn*q*math.pi/2*float(ss((t-t0)/T)); c,sn=math.cos(a),math.sin(a); X=np.array([[1,0,0],[0,c,-sn],[0,sn,c]]); v=P[ring]-np.array([0,yc,zc]); v[:,0]=0; v=v@X.T; P[ring]=np.column_stack([P[ring][:,0]+n[ring]*o2*out,v[:,1]+yc,v[:,2]+zc]); R[ring]=np.einsum('ij,njk->nik',X,R[ring])
        P[:,0]+=n*push
        # 4 the two sides of the street close on you as you go through
        yy=mid[:,1]; close=5.6*np.exp(-((yy-84)/15.)**2)*float(ss((t-2.2)/1.5))*(1-.8*float(ss((t-3.9)/.8))); sd=np.where(s.side!=0,s.side,np.where(np.abs(s.P[:,0])>4.3,np.sign(s.P[:,0]),0)); P[:,0]-=sd*close
        # whole buildings sway over the street and pump up and down ahead of you, and stand straight again as you pass
        fa=ss((s.by-cam[1]-16)/34)*float(ss((t-.5)/1.2))*(s.b>=0); a=-s.side*np.radians(15)*np.sin(t*2.3+s.b*2.1)*fa; P[:,2]-=np.where(s.b%3==0,8*(.5-.5*np.cos(t*1.9+s.b*1.3)),0)*fa; c,sn=np.cos(a),np.sin(a); px=s.side*10.5; X=np.zeros((len(P),3,3)); X[:,0,0]=c; X[:,0,2]=sn; X[:,1,1]=1; X[:,2,0]=-sn; X[:,2,2]=c; dx=P[:,0]-px; P=np.column_stack([px+c*dx+sn*P[:,2],P[:,1],-sn*dx+c*P[:,2]]); R=np.einsum('nij,njk->nik',X,R)
        # 5 the road heaves and runs ahead of you
        low=(s.k=='ground')|(s.k=='root'); yw=-8+34*max(0,t-.15); 
        for lag,am in((0,1.0),(17,.6),(-24,.8)):
            d=(s.P[:,1]-(yw+lag))/5.5; e=np.exp(-d*d)*am*float(ss((t-.12)/.3)); P[:,2]+=np.where(low,e,0); sl=np.where(low,-2*d/5.5*e,0); a=np.arctan(sl); c,sn=np.cos(a),np.sin(a); X=np.zeros((len(P),3,3)); X[:,0,0]=1; X[:,1,1]=c; X[:,1,2]=-sn; X[:,2,1]=sn; X[:,2,2]=c; R=np.einsum('nij,njk->nik',X,R)
        return s.world(P,R,t)
    def world(s,P,R,t):
        # 6 ahead of you the whole avenue corkscrews, then rolls up and over your head
        P=P.copy(); P[:,1]+=s.dy; R0=R      # a wall hangs from its own slice of building
        cy=eye(t)[1]; tw=math.radians(1.75)*float(bump(t,1.5,3.0,9,10)); y1=cy+16; d=np.maximum(0,P[:,1]-y1); a=tw*d*d/(d+25); a=2.9*np.tanh(a/2.9); c,sn=np.cos(a),np.sin(a); X=np.zeros((len(P),3,3)); X[:,0,0]=c; X[:,0,2]=sn; X[:,1,1]=1; X[:,2,0]=-sn; X[:,2,2]=c; C=np.array([0,0,9.]); q=P.copy(); q[:,1]=0; q=np.einsum('nij,nj->ni',X,q-C)+C; q[:,1]=P[:,1]; P=q; R=np.einsum('nij,njk->nik',X,R)
        k=float(ss((t-.55)/2.6))/47.
        if k>1e-6:
            y0=cy+20-6*float(ss((t-3)/2)); g=np.linspace(0,420,8401); th=k*np.where(g<24,g*g/48,g-12); th=3.5-.25*np.logaddexp(0,(3.5-th)/.25); th-=th[0]; dg=g[1]; cy_=np.concatenate([[0],np.cumsum(np.cos((th[1:]+th[:-1])/2))*dg]); cz_=np.concatenate([[0],np.cumsum(np.sin((th[1:]+th[:-1])/2))*dg]); on=P[:,1]>y0; d=np.maximum(0,P[:,1]-y0); a=np.interp(d,g,th); c,sn=np.cos(a),np.sin(a); y=np.where(on,y0+np.interp(d,g,cy_)-P[:,2]*sn,P[:,1]); z=np.where(on,np.interp(d,g,cz_)+P[:,2]*c,P[:,2]); P=np.column_stack([P[:,0],y,z]); X=np.zeros((len(P),3,3)); X[:,0,0]=1; X[:,1,1]=c; X[:,1,2]=-sn; X[:,2,1]=sn; X[:,2,2]=c; R=np.einsum('nij,njk->nik',X,R)
        P=P-np.einsum('nij,nkj,k->ni',R,R0,np.array([0,1.,0]))*s.dy[:,None]
        return P,R
def quats(R):
    m=R; q=np.zeros((len(m),4)); t=np.stack([1+m[:,0,0]+m[:,1,1]+m[:,2,2],1+m[:,0,0]-m[:,1,1]-m[:,2,2],1-m[:,0,0]+m[:,1,1]-m[:,2,2],1-m[:,0,0]-m[:,1,1]+m[:,2,2]],1); b=t.argmax(1); r=np.arange(len(m)); s=np.sqrt(np.maximum(t[r,b],1e-9))*2
    F=[lambda m,s:(s/4,(m[:,2,1]-m[:,1,2])/s,(m[:,0,2]-m[:,2,0])/s,(m[:,1,0]-m[:,0,1])/s),lambda m,s:((m[:,2,1]-m[:,1,2])/s,s/4,(m[:,0,1]+m[:,1,0])/s,(m[:,0,2]+m[:,2,0])/s),lambda m,s:((m[:,0,2]-m[:,2,0])/s,(m[:,0,1]+m[:,1,0])/s,s/4,(m[:,1,2]+m[:,2,1])/s),lambda m,s:((m[:,1,0]-m[:,0,1])/s,(m[:,0,2]+m[:,2,0])/s,(m[:,1,2]+m[:,2,1])/s,s/4)]
    for i in range(4): j=b==i; q[j]=np.stack(F[i](m[j],s[j]),1) if j.any() else q[j]
    return q
def expo(t): return 2.15+.4*float(ss((t-4)/.8))+1.15*float(bump(t,2.9,3.5,3.8,4.5))      # eyes adjusting in the gap
def camq(p): y,pi,r=np.radians(p[3:]); return (Matrix.Rotation(-y,3,'Z')@Matrix.Rotation(math.pi/2+pi,3,'X')@Matrix.Rotation(r,3,'Z')).to_quaternion()
class Rig:
    def __init__(s):
        from bpy_extras.anim_utils import action_ensure_channelbag_for_slot as bag
        s.c=City(); s.cam=cam((0,0,0),(0,1,0),17); s.obs=s.c.o+[s.cam]; s.fc=[]; t0=time.time()
        for o in s.obs:
            o.rotation_mode='QUATERNION'
            for f in (0,1,2): o.keyframe_insert('location',frame=f); o.keyframe_insert('rotation_quaternion',frame=f)
            ad=o.animation_data; L=bag(ad.action,ad.action_slot).fcurves
            for c in L:
                for k in c.keyframe_points: k.interpolation='LINEAR'
            d={(c.data_path[0],c.array_index):c for c in L}; s.fc.append([d['l',0],d['l',1],d['l',2]]+[d['r',i] for i in range(4)])
        print('@ rig',len(s.obs),round(time.time()-t0,1),'s',flush=True)
    def pose(s,t):
        V=[]
        for d in (-1,0,1):
            tt=t+d/FPS*SPEED; P,R=s.c.at(tt); q=quats(R); e=eye(tt); c=camq(e); V.append(np.vstack([np.hstack([P,q]),np.array([*e[:3],c.w,c.x,c.y,c.z])]))
        V=np.stack(V); 
        for i in (0,2): V[i,:,3:]*=np.where((V[i,:,3:]*V[1,:,3:]).sum(1)<0,-1,1)[:,None]
        co=np.zeros((V.shape[1],7,3,2),np.float32); co[...,0]=[0,1,2]; co[...,1]=V.transpose(1,2,0); co=co.reshape(len(s.fc),7,6)
        for i,L in enumerate(s.fc):
            for j,c in enumerate(L): kp=c.keyframe_points; kp.foreach_set('co',co[i,j]); 
        for i,o in enumerate(s.obs): o.location=V[1,i,:3]; o.rotation_quaternion=V[1,i,3:]
        S.view_settings.exposure=expo(t)
        S.frame_set(0); S.frame_set(1)
def setup(w,h,spp,noise):
    gpu(spp,w,h,noise); sky(math.radians(115),1); S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=2.1; S.render.use_motion_blur=True; S.render.motion_blur_shutter=0.45; S.render.motion_blur_position='CENTER'; S.cycles.volume_max_steps=64
if __name__=='__main__' and 'check' in sys.argv:
    c=City(); prev=None; pc=None; J=[]; N=[]; box=c.isbay
    for i in range(0,600,2):
        t=i/120; P,R=c.at(t); e=eye(t)
        L=np.einsum('nji,nj->ni',R[box],e[:3]-P[box]); g=np.maximum(np.maximum(-L,L-np.array([3,3.2,3])),0); N.append((round(float(np.linalg.norm(g,axis=1).min()),2),round(t,2)))
        if prev is not None:
            v=P-prev; 
            if pv is not None: acc=np.linalg.norm(v-pv,axis=1); near=np.linalg.norm(P-e[:3],axis=1)<60; m=np.where(near,acc,0); J.append((m.max(),t,c.k[m.argmax()],int(c.gear[m.argmax()]),float(np.linalg.norm((e-pc)[:3])*60)))
            pv=v
        else: pv=None
        prev=P; pc=e
    N.sort(); print('@ closest wall to the eye (m, story s)',N[:12:3]); J.sort(reverse=True); print('@ biggest sudden changes (m per 1/60 s)',[(round(float(a),3),round(b,2),k,g) for a,b,k,g,_ in J[:8]]); print('@ typical',round(float(np.median([x[0] for x in J])),3),'top eye speed m/s',round(max(x[4] for x in J),1))
elif __name__=='__main__':
    a=sys.argv[sys.argv.index('--')+1:]; out=os.path.join(ROOT,a[0]); w,spp,noise=int(a[1]),int(a[2]),float(a[3]); setup(w,w*9//16,spp,noise); r=Rig(); os.makedirs(out,exist_ok=True); S.render.image_settings.file_format='PNG'
    for x in a[4:]:
        L=[int(x)] if '-' not in x else range(*[int(v) for v in x.split('-')[0:2]],int(x.split('-')[2]) if x.count('-')>1 else 1)
        for f in L:
            p=f'{out}/{f:04d}.png'
            if os.path.exists(p): continue
            t0=time.time(); r.pose(f/FPS*SPEED); t1=time.time(); S.render.filepath=p; bpy.ops.render.render(write_still=True); print('@',f,'pose',round(t1-t0,1),'render',round(time.time()-t1,1),flush=True)
