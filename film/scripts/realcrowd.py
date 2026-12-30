# The ten people again, moving like the real runners recorded by Carnegie Mellon's motion capture lab (mocap.cs.cmu.edu). Run with BLENDER_USER_RESOURCES=people/blender-user: [-- test]
# Writes people/run_NAME.pc2 (one smooth stride, 48 steps and an overlap), people/crowd2.blend (base meshes and 16 light poses each) and people/run.json
import sys,os,math,json,struct,time; import numpy as np; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; from mathutils import Matrix,Vector,Quaternion; from base import *
src=open(os.path.join(ROOT,'scripts/people.py')).read(); exec(src[src.index('import importlib') if 'import importlib' in src else src.index('import sys'):src.index("quick='test'")].replace("os.path.abspath(__file__)","ROOT+'/scripts/x'")); import body as BD
def bvh(p):
    T=open(p).read().split(); i=0; J=[]; st=[]; 
    while T[i]!='MOTION':
        w=T[i]
        if w in('ROOT','JOINT'): J.append(dict(n=T[i+1],p=st[-1] if st else -1,ch=[])); cur=len(J)-1; i+=2
        elif w=='End': J.append(dict(n=J[st[-1]]['n']+'_end',p=st[-1],ch=[])); cur=len(J)-1; i+=2
        elif w=='{': st.append(cur); i+=1
        elif w=='}': st.pop(); i+=1
        elif w=='OFFSET': J[st[-1]]['o']=np.array(list(map(float,T[i+1:i+4]))); i+=4
        elif w=='CHANNELS': k=int(T[i+1]); J[st[-1]]['ch']=T[i+2:i+2+k]; i+=2+k
        else: i+=1
    n=int(T[i+2]); X=np.array(list(map(float,T[i+6:]))).reshape(n,-1); P={}; R=[None]*len(J); W_=[None]*len(J); c=0
    def rot(ax,a):
        a=np.radians(a); s,k=np.sin(a),np.cos(a); M=np.zeros((n,3,3)); q='XYZ'.index(ax); M[:,q,q]=1; u,v=(q+1)%3,(q+2)%3; M[:,u,u]=k; M[:,v,v]=k; M[:,u,v]=-s; M[:,v,u]=s; return M
    for j,b in enumerate(J):
        M=np.tile(np.eye(3),(n,1,1)); t=np.tile(b['o'],(n,1))
        for h in b['ch']:
            if h.endswith('position'): t=t.copy(); t[:,'XYZ'.index(h[0])]=X[:,c]+(0 if b['p']<0 else b['o']['XYZ'.index(h[0])])
            else: M=M@rot(h[0],X[:,c])
            c+=1
        if b['p']<0: R[j],W_[j]=M,t
        else: q=b['p']; R[j]=R[q]@M; W_[j]=W_[q]+np.einsum('nij,nj->ni',R[q],t)
        P[b['n']]=np.stack([W_[j][:,0],-W_[j][:,2],W_[j][:,1]],1)      # y up to z up
    return P
def stride(f):      # one clean step cycle, travelling towards -y
    P=bvh(f'{ROOT}/people/mocap/{f}.bvh'); h=P['Hips']; n=len(h); d=h[-1]-h[0]; an=math.atan2(-d[0],-d[1])*1.; c,s=math.cos(-math.atan2(d[0],-d[1])),math.sin(-math.atan2(d[0],-d[1])); Rz=np.array([[c,-s,0],[s,c,0],[0,0,1]]); P={k:v@Rz.T for k,v in P.items()}; h=P['Hips'].copy(); leg=np.linalg.norm(P['LeftUpLeg']-P['LeftLeg'],axis=1).mean()+np.linalg.norm(P['LeftLeg']-P['LeftFoot'],axis=1).mean(); Q=np.concatenate([(P[k]-h)/leg for k in('LeftFoot','RightFoot','LeftLeg','RightLeg','LeftHand','RightHand')],1); sp=np.linalg.norm(np.gradient(h[:,:2],axis=0),axis=1); best=None
    for L in range(62,min(125,n-14)):
        for a in range(4,n-L-6,3):
            e=np.abs(Q[a:a+6]-Q[a+L:a+L+6]).mean()+.0008*abs(L-85)/10; e+=.15*max(0,.75-sp[a:a+L].min()/sp.max())
            if best is None or e<best[0]: best=(e,a,L)
    e,a,L=best; walk=float(np.linalg.norm((h[a+L]-h[a])[:2])/leg); O={}
    dr=h.copy(); dr[:,2]=h[a:a+L,2].mean()
    for k,v in P.items(): v=v-dr; w=np.linspace(0,1,L+1)[:,None]; g=v[a:a+L+1]; O[k]=(g+(g[0]-g[-1])*(w-.5))/leg      # spread the small mismatch over the whole stride
    print('@',f,'frames',n,'stride',L,'mismatch',round(e,3),'leg lengths per stride',round(walk,2),flush=True); return O,L,walk
CL=dict(ana='35_22',ben='16_45',chi='09_01',dev='16_55',eli='09_05',fay='16_35',gus='35_17',hal='16_08',ivy='16_57',jin='16_55'); NS=48; test='test' in sys.argv; out={}; keepm=[]
def basis(x,z): x=Vector(x).normalized(); z=Vector(z); z=(z-x*z.dot(x)).normalized(); y=z.cross(x); return Matrix((x,y,z)).transposed()
for i,w in enumerate(W):
    if test and i not in(0,3,7): continue
    t0=time.time(); n=w[0]; O,L,walk=stride(CL[n]); b=make(w); rig=b.parent; P=BD.Pose(rig); BO=rig.data.bones; q_=(i*.618)%1
    for o in [b]+list(rig.children_recursive):
        for m in o.modifiers:
            if m.type=='SUBSURF': m.render_levels=m.levels=0
    for pb in rig.pose.bones: pb.rotation_mode='QUATERNION'
    leg=(BO['thigh_l'].head_local-BO['calf_l'].head_local).length+(BO['calf_l'].head_local-BO['foot_l'].head_local).length; r0=basis(BO['thigh_l'].head_local-BO['thigh_r'].head_local,(0,0,1)); c0=basis(BO['upperarm_l'].head_local-BO['upperarm_r'].head_local,(0,0,1)); C_=[]; light=[]
    def absr(b_,R):
        p=rig.pose.bones[b_]; M=(R@p.bone.matrix_local.to_3x3()).to_4x4(); M.translation=p.matrix.translation; p.matrix=M; bpy.context.view_layer.update()
    for k in ([10] if test else range(NS)):
        f=k/NS*L; j=int(f); g=lambda a:Vector(O[a][j]*(1-f+j)+O[a][min(j+1,L)]*(f-j)); P.reset(); hip=basis(g('LeftUpLeg')-g('RightUpLeg'),g('Spine')-g('Hips')); ch=basis(g('LeftArm')-g('RightArm'),g('Neck')-g('Spine')); Rp=(hip@r0.inverted()).to_quaternion(); Rc=(ch@c0.inverted()).to_quaternion(); absr('pelvis',Rp.to_matrix())
        for s,b_ in((.33,'spine_01'),(.66,'spine_02'),(1.,'spine_03')):
            if b_ in rig.pose.bones: absr(b_,Rp.slerp(Rc,s).to_matrix())
        look=Rc.slerp(Quaternion(),.65)@Quaternion((0,0,1),math.radians(26*(q_-.5)+7*math.sin(2*math.pi*k/NS)))@Quaternion((1,0,0),math.radians(-4-14*(i%3==0))); [absr(b_,Rc.slerp(look,s).to_matrix()) for s,b_ in((.5,'neck_01'),(1.,'head'))]
        for s,S_ in(('l','Left'),('r','Right')):
            P.aim('thigh_'+s,g(S_+'Leg')-g(S_+'UpLeg')); P.aim('calf_'+s,g(S_+'Foot')-g(S_+'Leg')); P.aim('foot_'+s,g(S_+'ToeBase')-g(S_+'Foot')); P.aim('upperarm_'+s,(g(S_+'ForeArm')-g(S_+'Arm'))+Vector(((.12 if s=='l' else -.12),0,0))); P.aim('lowerarm_'+s,g(S_+'Hand')-g(S_+'ForeArm')); P.curl(s,24+12*(i%3))
        rig.pose.bones['pelvis'].matrix=Matrix.Translation((0,0,0))@rig.pose.bones['pelvis'].matrix; bpy.context.view_layer.update(); me=bake(b,f'{n} run {len(light):02d}'); co=np.empty(len(me.vertices)*3,'f'); me.vertices.foreach_get('co',co); co=co.reshape(-1,3); C_.append(co)
        if k%3==0 or test: me.use_fake_user=True; light.append(me); keepm.append(me)
        else: D.meshes.remove(me)
    A=np.array(C_); low=A[:,:,2].min(1); H_=np.array([O['Hips'][int(k/NS*L)][2] for k in range(len(A))])*leg; H_-=H_.mean() if len(H_)>1 else 0; ground=np.percentile(low-H_*-1 if False else low+H_,8); A[:,:,2]+=(H_-ground)[:,None]      # keep the bounce, feet on the ground
    for me,k in zip(light,([0] if test else range(0,NS,3))): me.vertices.foreach_set('co',A[k].ravel()); me.update(); me.polygons.foreach_set('use_smooth',[True]*len(me.polygons))
    if not test:
        F=np.concatenate([A,A[:4]]); open(f'{ROOT}/people/run_{n}.pc2','wb').write(struct.pack('<12siiffi',b'POINTCACHE2\0',1,A.shape[1],0.,1.,len(F))+F.astype('<f4').tobytes())
    out[n]=dict(stride=round(walk*leg,3),verts=int(A.shape[1]),clip=CL[n]); print('@',n,'verts',A.shape[1],'metres per stride',out[n]['stride'],'lowest foot',A[:,:,2].min(1).round(2)[:12:3],round(time.time()-t0,1),'s',flush=True)
    for o in [rig]+list(rig.children_recursive): D.objects.remove(o)
if test:
    S=gpu(48,1500,900,.05); fl=D.meshes.new('f'); fl.from_pydata([(-9,-9,0),(9,-9,0),(9,9,0),(-9,9,0)],[],[(0,1,2,3)]); COL.objects.link(D.objects.new('f',fl)); sky(math.radians(200),1); S.view_settings.exposure=-.4
    for i,me in enumerate(keepm):
        for j,a in enumerate((90,-25)): o=D.objects.new(me.name,me); COL.objects.link(o); o.location=(i*2.4-3+j*1.15,0,0); o.rotation_euler[2]=math.radians(a)
    cam((0,-7.5,1.4),(0,0,.95),32); shoot(ROOT+'/look/runners.png')
else:
    json.dump(out,open(ROOT+'/people/run.json','w')); D.libraries.write(ROOT+'/people/crowd2.blend',set(keepm),fake_user=True); print('@ saved',len(keepm),'light poses',flush=True)
