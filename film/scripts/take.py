# One unbroken take. The street rolls up into a closed ring; gravity stays down, so you run, slip and slide to the bottom of it.
# Run on real/street.blend: -- outdir width samples noise frames     (outdir "check" = no pictures, only numbers)
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); HERE=os.path.dirname(os.path.abspath(__file__)); SRC=open(HERE+'/tip.py').read(); exec(SRC[SRC.index('import sys,os,math'):SRC.index('c=cam((0,0,1)')]); import body as BD, fold as FO, crowdlook as CLK, bmesh, re as re_; SRCME=open(__file__).read()
FPS=24; S.render.fps=24; R=math.radians; Tr=Matrix.Translation; Ro=lambda d,a:Matrix.Rotation(R(d),4,a)
YC,RAD=50.,52.5; Y0,Y1=YC-math.pi*RAD,YC+math.pi*RAD; BEND=(1.5,6.4)          # bottom of the ring, its radius, when it bends and for how long
def ss(x): x=min(max(x,0),1); return x*x*(3-2*x)
BEAT=1.
def clock(t): n=math.floor(t/BEAT); return (n+ss((t/BEAT-n)/.78))*BEAT      # move, lock, rest
OPEN=(12.5,3.6); LIFT=(12.75,14.2,275.)      # when the ring unfolds again; when the slab under you starts to rise, for how long, how high
kk=lambda t:ss((.75*t+.25*clock(t)-BEND[0])/BEND[1])*(1-ss((.75*t+.25*clock(t)-OPEN[0])/OPEN[1]))/RAD
def lift(t): x=min(max((t-LIFT[0])/LIFT[1],0),1); return LIFT[2]*(x**2.2*(1-x)+ss(x)*x)
PU=[]; PV,PW=30.,6.5        # waves running through the road towards you: (when, where, how high); their speed and width
PZ=2.6      # seconds for one block: out, quarter turn, home
def spine(y,t):      # the middle of the street, and how far it is rolled over
    c=clock(t); a=(y-YC)/RAD; e=ss((t-1.6)/3.2)*(1-ss((t-OPEN[0])/3)); q=ss((abs(y-25)-36)/50); sn=7.*e*q*math.sin(4*a-.55*c); tw=R(34)*e*q*math.sin(a)*(.55+.45*math.sin(.8*c)); hu=sum(h*math.exp(-((y-y0-(t0-t)*PV)/PW)**2) for t0,y0,h in PU); b=(y-YC)*kk(t)+1e-6; d=y-YC
    return Vector((sn,YC+d*math.sin(b)/b-hu*math.sin(b),d*2*math.sin(b/2)**2/b+hu*math.cos(b))),Vector((math.cos(tw),-math.sin(tw)*math.sin(b),math.sin(tw)*math.cos(b)))
def FM(y,t):
    o,g=spine(y,t); f=(spine(y+.6,t)[0]-spine(y-.6,t)[0]).normalized(); u=g.cross(f).normalized(); g=f.cross(u); return Matrix(((g.x,f.x,u.x,o.x),(g.y,f.y,u.y,o.y),(g.z,f.z,u.z,o.z),(0,0,0,1)))
F=lambda x,y,z,t:FM(y,t)@Vector((x,0,z))
# ================= how you move: run, slow down, slip, slide under real gravity, hit the car
DT=1/240; ysim=[0.]; v=3.8; tm=0.; SLIP=4.65; vrun=curve([-1,0,1.8,2.8,3.6,4.3,4.7],[3.8,3.8,4.3,2.7,1.1,.9,1.5]); STOP=YC+1.0; HIT=None; vmax=0
while tm<29:
    if tm<SLIP: v=float(vrun(tm))
    elif HIT is None: a=(YC-ysim[-1])*kk(tm); v+=9.81*(math.sin(a)-.17*math.cos(a))*DT; vmax=max(vmax,v)
    y=ysim[-1]+v*DT; 
    if HIT is None and y>=STOP: HIT=tm; v=0; y=STOP
    ysim.append(y); tm+=DT
END=27.5; N=int(END*FPS); T=lambda f:(f-1)/FPS; F0=-48; TT=[T(f) for f in range(F0,N+2)]      # frame F0+1 is the first one shown
def ypos(t): i=min(max(t,0)/DT,len(ysim)-2); j=int(i); y=ysim[j]+(ysim[j+1]-ysim[j])*(i-j); return (y+t*3.8 if t<0 else y)-(.32*(1-math.exp(-(t-HIT)*7)) if t>HIT else 0)
PU+=[(4.62,ypos(4.62),.75),(7.35,ypos(7.35),.45),(HIT+2.5,STOP,.85)]; print('@ slide: hit at',round(HIT,2),'s, top speed',round(vmax,1),'m/s, film',N,'frames',flush=True)
h=HIT
eyeh=curve([-1,4.55,4.75,4.95,5.12,5.3,h-.1,h+.1,h+.6,h+1.6,h+2.6,h+5,28],[1.64,1.64,1.42,1.02,.74,.80,.80,.72,.76,.80,.82,.82,.82])
xpos=curve([-1,1.5,3.5,4.8,6.2,7.6,h,h+5,28],[-.5,-.35,-.1,.1,-.35,.25,0,0,0])
HK=[-1,0,1.1,1.9,2.8,3.7,4.3,4.62,4.95,5.5,6.3,7.2,8.2,h-.25,h+.1,h+.6,h+1.3,h+2.1,h+3.1,14.2,15.6,16.5,17.8,19.5,21.3,23.3,28]
pit=curve(HK,[-3,-3,0,9,22,38,45,12,-34,-20,-8,-14,-6,-6,-30,-42,-8,40,70,58,6,-46,-12,8,-2,1,4]); yaw_=curve(HK,[0,0,-7,3,-2,6,0,-9,5,-3,11,-10,5,0,7,3,24,16,5,2,-3,-20,-4,18,-12,4,0]); rol=curve(HK,[0,0,1,-1,2,-3,2,9,-9,5,-7,6,-4,0,11,4,-3,3,-2,1,2,-4,2,-2,1,-1,0])
step=[0.]; [step.append(step[-1]+DT*(1.35+.38*float(vrun(min(i*DT,4.7))))) for i in range(int(4.8/DT))]
def stride(t): return t*(1.35+.38*3.8) if t<0 else step[min(max(int(t/DT),0),len(step)-1)]     # steps taken so far
def slope(t): return math.degrees((YC-ypos(t))*kk(t))
def noise_(t,s): return sum(math.sin(t*f+s*p)/k for f,p,k in((3.1,1.3,1),(7.3,2.1,1.9),(17.7,.7,4.5)))
def view(t):
    y=ypos(t); on=(1-ss((t-4.4)/.35)); amp=on*min(1,float(vrun(min(t,4.7)))/4); p=stride(t)*math.pi; land=abs(math.sin(p)); sl=ss((t-4.9)/.4)*(1-ss((t-h+.05)/.1)); sp=(ypos(t+.02)-ypos(t-.02))/.04
    rough=sl*min(1,sp/9); kick=math.exp(-(t-h)*8)*math.sin((t-h)*31) if t>h else 0
    e=F(float(xpos(t))+amp*.028*math.sin(p),y,0,t)+Vector((0,0,lift(t)+float(eyeh(t))+amp*.055*(land-.6)+rough*.022*noise_(t*5,3)))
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
        for j in range(n): fc=ad.action.fcurve_ensure_for_datablock(o,path,index=j); k=fc.keyframe_points; k.add(len(M)); co=np.empty(len(M)*2,'f'); co[::2]=range(F0,F0+len(M)); co[1::2]=V[:,a+j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(M),'i')); fc.update()
# ================= your body: torso and hands keep their own weight, the head only looks around
rig=next(o for o in BODY if o.type=='ARMATURE'); rig.animation_data_clear(); P=BD.Pose(rig); B=rig.pose.bones; hid=[(x,x.show_viewport) for o in BODY if o.type=='MESH' for x in o.modifiers]; [setattr(x,'show_viewport',False) for x,_ in hid]
lean=curve([-1,1.8,3.6,4.5,4.75,5.1,5.8,h-.2,h+.12,h+.7,h+1.8,h+3.5,15,16.5,18,28],[11,10,0,-4,-16,-26,-24,-20,20,12,-4,-14,-6,9,-4,-6])
SR=curve([4.4,4.7,5.0,5.5,6.3,7.2,8.2,h-.3,h,h+.5,h+1.2,h+2.2,h+5,16.5,18.2,28],[(.3,.34,-.30),(.52,.36,.04),(.44,.05,-.50),(.42,.22,-.44),(.38,.46,-.22),(.46,.10,-.50),(.36,.48,-.16),(.30,.50,-.08),(.26,.50,-.10),(.25,.46,-.34),(.30,.34,-.55),(.34,.12,-.60),(.36,.06,-.62),(.40,.26,-.54),(.36,.10,-.60),(.36,.08,-.62)])
SL=curve([4.4,4.7,5.0,5.5,6.3,7.2,8.2,h-.3,h,h+.5,h+1.2,h+2.2,h+5,16.5,18.2,28],[(-.3,.34,-.30),(-.50,.44,.08),(-.40,.30,-.30),(-.44,.02,-.52),(-.46,.10,-.50),(-.36,.46,-.20),(-.42,.24,-.36),(-.30,.52,-.06),(-.24,.50,-.06),(-.22,.47,-.32),(-.2,.44,-.34),(-.34,.10,-.60),(-.36,.05,-.62),(-.42,.20,-.52),(-.36,.12,-.60),(-.36,.08,-.62)])
S.frame_set(1); P.reset(); E0=Vector((0,B['head'].head.y-.11,B['head'].head.z+.085)); act=D.actions.new('you'); rig.animation_data_create().action=act; ROT={b.name:[] for b in B}; ROOTM=[]
mixv=lambda a,b,w:Vector(a)*(1-w)+Vector(b)*w
for f,t in enumerate(TT):
    P.reset(); sl=ss((t-4.65)/.4); kn=ss((t-h)/.6); dg=ss((t-13.0)/1.3); lt_=R(float(lean(t))-sl*(1-kn)*slope(t)*.35); yw=R(float(yaw_(t))*.35); U=Vector((0,math.sin(lt_),math.cos(lt_))); Fw=Vector((0,math.cos(lt_),-math.sin(lt_))); q=Matrix.Rotation(-yw,3,'Z'); U=q@U; Fw=q@Fw; X=(-Fw).cross(U); M=Matrix(((X.x,-Fw.x,U.x,0),(X.y,-Fw.y,U.y,0),(X.z,-Fw.z,U.z,0),(0,0,0,1))); eye_=VV[f].translation; M.translation=eye_-(M.to_3x3()@E0)-Fw*.02; ROOTM.append(M.copy()); Mi=M.inverted(); M3=Mi.to_3x3(); p=stride(t)*math.pi; amp=min(1,float(vrun(min(t,4.7)))/4); sd=R(slope(t))
    down=lambda v:M3@(Matrix.Rotation(-sd,3,'X')@Vector(v))      # a direction along the sloping road, in body space
    for s,x in(('l',-1),('r',1)):
        a=math.sin(p+(0 if s=='l' else math.pi)); b=math.cos(p+(0 if s=='l' else math.pi)); wob=.12*noise_(t*2,x)
        th=mixv(mixv(M3@Vector((x*.05,.62*a*amp+.08,-1)),down((x*.22,1,.34+wob)),sl),down((x*.17,1,.30-.24*dg+.03*noise_(t,x)*dg)),kn); ca=mixv(mixv(M3@Vector((x*.03,-.12-amp*(.75*max(0,b)+.1),-1)),down((x*.10,1,-.42-wob)),sl),down((x*.08,.75-.72*dg+.10*noise_(t*.8,x+4)*dg,-.75)),kn); P.aim('thigh_'+s,th); P.aim('calf_'+s,ca); P.aim('foot_'+s,mixv(M3@Vector((0,1,-.35)),down((x*.15,.5,.8)),sl))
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
    for j in range(4): fc=act.fcurve_ensure_for_datablock(rig,f'pose.bones["{b_.name}"].rotation_quaternion',index=j); k=fc.keyframe_points; k.add(len(TT)); co=np.empty(len(TT)*2,'f'); co[::2]=range(F0,F0+len(TT)); co[1::2]=V[:,j]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(TT),'i')); fc.update()
P.reset(); [(setattr(b,'scale',(1,1,1)),setattr(b,'location',(0,0,0))) for b in B]; [setattr(x,'show_viewport',v) for x,v in hid]; IDX={round(t*FPS):i for i,t in enumerate(TT)}; animate(rig,lambda t:ROOTM[IDX[round(t*FPS)]],act)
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
a=ma('DIVIDE',ma('MAXIMUM',ma('SUBTRACT',t_,at('t0')),0.),ma('MAXIMUM',at('per'),.1)); fl=ma('FLOOR',a); tick=ma('ADD',fl,sm(ma('DIVIDE',ma('SUBTRACT',a,fl),.78)))      # clockwork: move, rest, move
s_=ma('SIGN',xyz.outputs[0]); pz=ma('MINIMUM',ma('MAXIMUM',ma('DIVIDE',ma('SUBTRACT',t_,at('t1')),PZ),0.),3.); pf=ma('FLOOR',pz); pr=ma('SUBTRACT',pz,pf); on_=ma('ABSOLUTE',at('turn')); seg_=lambda a,b:sm(ma('DIVIDE',ma('SUBTRACT',pr,a),b-a))
an=ma('MULTIPLY',ma('MULTIPLY',at('turn'),math.pi/2),ma('ADD',pf,seg_(.27,.74))); dy_,dz_=ma('SUBTRACT',y,at('my')),ma('SUBTRACT',z,at('mz')); c1,s1=ma('COSINE',an),ma('SINE',an); z0_=z; my_=ma('ADD',at('my'),ma('SUBTRACT',ma('MULTIPLY',dy_,c1),ma('MULTIPLY',dz_,s1))); mz_=ma('ADD',at('mz'),ma('ADD',ma('MULTIPLY',dy_,s1),ma('MULTIPLY',dz_,c1))); y,z=ma('ADD',ma('MULTIPLY',on_,my_),ma('MULTIPLY',ma('SUBTRACT',1.,on_),y)),ma('ADD',ma('MULTIPLY',on_,mz_),ma('MULTIPLY',ma('SUBTRACT',1.,on_),z)); x=ma('SUBTRACT',x,ma('MULTIPLY',ma('MULTIPLY',s_,on_),ma('MULTIPLY',1.5,ma('SUBTRACT',seg_(0.,.24),seg_(.77,1.)))))
x=ma('ADD',x,ma('MULTIPLY',at('out'),ma('PINGPONG',tick,1.))); z=ma('ADD',z,ma('MULTIPLY',at('rise'),ma('DIVIDE',ma('PINGPONG',tick,4.),4.)))
def vm(op,a,b=None):
    n=GN('ShaderNodeVectorMath'); n.operation=op; GL(a,n.inputs[0])
    if b is not None: GL(b,n.inputs['Scale'] if op=='SCALE' else n.inputs[1])
    return n.outputs[0]
def vec(*a):
    n=GN('ShaderNodeCombineXYZ')
    for i,v in enumerate(a): (setattr(n.inputs[i],'default_value',v) if isinstance(v,(int,float)) else GL(v,n.inputs[i]))
    return n.outputs[0]
hx,al=at('hinge'),ma('MULTIPLY',ma('MULTIPLY',at('lean'),ma('DIVIDE',ma('PINGPONG',tick,3.),3.)),s_); ca,sa=ma('COSINE',al),ma('SINE',al); dx=ma('SUBTRACT',x,hx); x,z=ma('SUBTRACT',ma('ADD',hx,ma('MULTIPLY',dx,ca)),ma('MULTIPLY',z,sa)),ma('ADD',ma('MULTIPLY',dx,sa),ma('MULTIPLY',z,ca))      # a column tips over its own foot, it never bends
bt=ma('DIVIDE',t_,BEAT); bf=ma('FLOOR',bt); ck=ma('MULTIPLY',ma('ADD',bf,sm(ma('DIVIDE',ma('SUBTRACT',bt,bf),.78))),BEAT); k_=ma('DIVIDE',sm(ma('DIVIDE',ma('SUBTRACT',ma('ADD',ma('MULTIPLY',.75,t_),ma('MULTIPLY',.25,ck)),BEND[0]),BEND[1])),RAD); k_=ma('MULTIPLY',k_,ma('SUBTRACT',1.,sm(ma('DIVIDE',ma('SUBTRACT',ma('ADD',ma('MULTIPLY',.75,t_),ma('MULTIPLY',.25,ck)),OPEN[0]),OPEN[1])))); e_=sm(ma('DIVIDE',ma('SUBTRACT',t_,1.6),3.2))
e_=ma('MULTIPLY',e_,ma('SUBTRACT',1.,sm(ma('DIVIDE',ma('SUBTRACT',t_,OPEN[0]),3.))))
def spine_(y):
    a=ma('DIVIDE',ma('SUBTRACT',y,YC),RAD); q=ma('MULTIPLY',e_,sm(ma('DIVIDE',ma('SUBTRACT',ma('ABSOLUTE',ma('SUBTRACT',y,25.)),36.),50.))); sn=ma('MULTIPLY',ma('MULTIPLY',7.,q),ma('SINE',ma('SUBTRACT',ma('MULTIPLY',4.,a),ma('MULTIPLY',.55,ck)))); tw=ma('MULTIPLY',ma('MULTIPLY',R(34),q),ma('MULTIPLY',ma('SINE',a),ma('ADD',.55,ma('MULTIPLY',.45,ma('SINE',ma('MULTIPLY',ck,.8)))))); hu=None
    for t0,y0,h_ in PU: w=ma('DIVIDE',ma('SUBTRACT',ma('SUBTRACT',y,y0),ma('MULTIPLY',ma('SUBTRACT',t0,t_),PV)),PW); w=ma('MULTIPLY',h_,ma('EXPONENT',ma('MULTIPLY',ma('MULTIPLY',w,w),-1.))); hu=w if hu is None else ma('ADD',hu,w)
    d=ma('SUBTRACT',y,YC); b=ma('ADD',ma('MULTIPLY',d,k_),1e-6); sb,cb=ma('SINE',b),ma('COSINE',b); h=ma('SINE',ma('MULTIPLY',b,.5)); st,ct=ma('SINE',tw),ma('COSINE',tw)
    return vec(sn,ma('SUBTRACT',ma('ADD',YC,ma('DIVIDE',ma('MULTIPLY',d,sb),b)),ma('MULTIPLY',hu,sb)),ma('ADD',ma('DIVIDE',ma('MULTIPLY',d,ma('MULTIPLY',2.,ma('MULTIPLY',h,h))),b),ma('MULTIPLY',hu,cb))),vec(ct,ma('MULTIPLY',ma('MULTIPLY',st,sb),-1.),ma('MULTIPLY',st,cb))
yc=at('yc'); o_,g_=spine_(yc); f_=vm('NORMALIZE',vm('SUBTRACT',spine_(ma('ADD',yc,.6))[0],spine_(ma('SUBTRACT',yc,.6))[0])); u_=vm('NORMALIZE',vm('CROSS_PRODUCT',g_,f_)); g_=vm('CROSS_PRODUCT',f_,u_); P_=vm('ADD',vm('ADD',o_,vm('SCALE',g_,x)),vm('ADD',vm('SCALE',f_,ma('SUBTRACT',y,yc)),vm('SCALE',u_,z)))
sp=GN('GeometryNodeSetPosition'); GL(st.outputs[0],sp.inputs['Geometry']); GL(P_,sp.inputs['Position']); GL(sp.outputs[0],go.inputs[0])
def bendy(name,me): o=D.objects.new(name,me); C.objects.link(o); m=o.modifiers.new('ring','NODES'); m.node_group=G; return o
def boxmesh(name,L,mats,dy=1.6):      # (x0,x1,y0,y1,z0,z1,material,(out,rise,t0,per)); long boxes are cut so they can bend
    V=[];Fc=[];K=[];AT=[]
    for x0,x1,ya,yb,z0,z1,m,at_ in L:
        n=max(1,math.ceil((yb-ya)/dy)); Q=[ya+(yb-ya)*i/n for i in range(n+1)]; b=len(V)
        for q in Q: V+=[(x0,q,z0),(x1,q,z0),(x1,q,z1),(x0,q,z1)]; AT+=[(tuple(at_)+(0,)*11)[:11]]*4
        f=[(b,b+1,b+2,b+3),(b+4*n+3,b+4*n+2,b+4*n+1,b+4*n)]
        for i in range(n): c=b+4*i; f+=[(c+j,c+4+j,c+4+(j+1)%4,c+(j+1)%4) for j in range(4)]
        Fc+=f; K+=[m]*len(f)
    me=D.meshes.new(name); me.from_pydata(V,[],Fc); [me.materials.append(m) for m in mats]; me.polygons.foreach_set('material_index',K); lay=me.uv_layers.new(name='UVMap').data; A_=np.array(AT,'f')
    for i,nm in enumerate(('out','rise','t0','per','yc','lean','hinge','my','mz','turn','t1')): me.attributes.new(nm,'FLOAT','POINT').data.foreach_set('value',A_[:,i].copy())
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
Z=(0,0,0,1,0,0,0); L=[(-7,7,Y0,Y1,-1,0,0,Z)]
for s in(-1,1): L+=[(min(s*7.32,s*60),max(s*7.32,s*60),Y0,Y1,-1,.15,1,Z)]+[(s*6.72-.05+d,s*6.72+.05+d,Y0,Y1,-.01,.003,4,Z) for d in(-.11,.11)]
yq=Y0
while yq<Y1-.9: L+=[(s*7.16-.16,s*7.16+.16,yq,yq+.985,-1,.165,2,Z) for s in(-1,1)]; yq+=1
L+=[(-.06,.06,q,q+2.2,-.01,.003,3,Z) for q in np.arange(Y0+1,Y1-3,6)]+[(-6.6+i*1.02,-6.1+i*1.02,q,q+3.2,-.01,.004,3,Z) for q in(18,78,150,-50) for i in range(13)]
LK=[]      # the road is a chain of rigid two metre links
for x0,x1,ya,yb,z0,z1,m,_ in L:
    i=math.floor((ya+1e-6)/2)
    while i*2<yb-1e-6: q0,q1=max(ya,i*2),min(yb,i*2+2); LK.append((x0,x1,q0+(.006 if m<3 and q0==i*2 else 0),q1-(.006 if m<3 and q1==i*2+2 else 0),z0,z1,m,(0,0,0,1,i*2+1,0,0))); i+=1
bendy('ground',boxmesh('ground',LK,GM,99))
BAY=5.2; LOD={}; BLOCKS=[]
SOOT=BRICK.copy(); SOOT.name='soot brick'; _p=next(x for x in SOOT.node_tree.nodes if x.type=='BSDF_PRINCIPLED'); _s=_p.inputs['Base Color'].links[0].from_socket; _h=SOOT.node_tree.nodes.new('ShaderNodeHueSaturation'); _h.inputs['Saturation'].default_value=.38; _h.inputs['Value'].default_value=.62; SOOT.node_tree.links.new(_s,_h.inputs['Color']); SOOT.node_tree.links.new(_h.outputs[0],_p.inputs['Base Color'])
SKYL=D.materials.new('skylight'); SKYL.use_nodes=True; b=SKYL.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.02,.02,.02,1); b.inputs['Emission Color'].default_value=(1,.66,.34,1); b.inputs['Emission Strength'].default_value=3.2; VENT=D.materials.new('vent'); VENT.use_nodes=True; b=VENT.node_tree.nodes['Principled BSDF']; b.inputs['Base Color'].default_value=(.20,.21,.22,1); b.inputs['Roughness'].default_value=.45; b.inputs['Metallic'].default_value=.6
def lod(k,far):
    if not far: return KIT[k]
    if k not in LOD:
        o=D.objects.new('lod',KIT[k]); C.objects.link(o); m=o.modifiers.new('d','DECIMATE'); n=len(KIT[k].polygons); m.ratio=min(1,14000/n); bpy.context.view_layer.update(); LOD[k]=D.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); D.objects.remove(o); print('@ light copy',k,n,'->',len(LOD[k].polygons),flush=True)
    return LOD[k]
def front(k,z,s,y,row,seed):      # one scanned front, cut into columns and floors that can slide like drawers, each with solid stone behind it
    r=random.Random(seed); w=W[k]*z; X=(11,28,46)[row]; M=Tr((s*X,y,0))@Ro(-90 if s>0 else 90,'Z')@Matrix.Scale(z,4); bm=bmesh.new(); bm.from_mesh(lod(k,row>0 or not -14<y<92)); bm.transform(M); hh=H[k]*z; cy=[y-w/2]; cz=[-14.]
    while cy[-1]+(3.2 if row==0 else 7)<y+w/2: cy.append(cy[-1]+(r.uniform(1.0,2.4) if row==0 else r.uniform(3.5,5.5)))
    if row==0:
        cz+=[q for q in(r.uniform(3.8,5),r.uniform(8,10),r.uniform(15,18)) if q<hh-2.5]
    puz=row==0 and -16<y<80
    if puz: nq=max(2,round(w/3.3)); cq=w/nq; cy=[y-w/2+cq*i for i in range(nq)]; cz=[-14.]+[4.5+cq*i for i in range(12) if 4.5+cq*i<hh-1.2]
    cy.append(y+w/2); cz.append(hh-.9)
    for no,cc in(((0,1,0),cy[1:-1]),((0,0,1),cz[1:-1])):
        for q in cc:
            g=bmesh.ops.bisect_plane(bm,geom=bm.verts[:]+bm.edges[:]+bm.faces[:],plane_co=Vector(no)*q,plane_no=no,dist=1e-4); e=[x for x in g['geom_cut'] if isinstance(x,bmesh.types.BMEdge)]
            if e: bmesh.ops.split_edges(bm,edges=e)
    me=D.meshes.new(f'front {k}'); bm.to_mesh(me); bm.free(); [me.materials.append(m) for m in KIT[k].materials]
    if 'custom_normal' in me.attributes: me.attributes.remove(me.attributes['custom_normal'])
    n=len(me.vertices); co=np.empty(n*3,'f'); me.vertices.foreach_get('co',co); co=co.reshape(-1,3); fc=np.zeros((n,3)); cnt=np.zeros(n); li=np.empty(len(me.loops),'i'); me.loops.foreach_get('vertex_index',li); lt=np.empty(len(me.polygons),'i'); me.polygons.foreach_get('loop_total',lt); ce=np.empty(len(me.polygons)*3,'f'); me.polygons.foreach_get('center',ce); np.add.at(fc,li,np.repeat(ce.reshape(-1,3),lt,axis=0)); np.add.at(cnt,li,1); fc/=np.maximum(cnt,1)[:,None]
    a=np.clip(np.searchsorted(cy,fc[:,1])-1,0,len(cy)-2); b=np.clip(np.searchsorted(cz,fc[:,2])-1,0,len(cz)-2); TB=np.zeros((len(cy)-1,len(cz)-1,11),'f'); Lb=[]; fan=r.choice((0,-9,-13,11)) if row==0 else r.choice((0,-6,-9)); turn=r.random()<.5; nc=len(cy)-1; tb=1.5+BEAT*round(max(0,abs(y-14)-12)/34)+(BEAT if r.random()<.4 else 0); per0=r.choice((1.,1.,2.)); WALL=r.choice((BRICK,SOOT,SOOT))
    for i in range(len(cy)-1):
        t0=tb+BEAT*.5*(i%2); per=per0; up=(0,3.2,1.6,4.8)[i%4] if row==0 else (0,5,2.5,7)[(i+int(y))%4]; ln=R(fan)*(-1)*((i if turn else nc-1-i)/max(1,nc-1))
        for j in range(len(cz)-1):
            if row==0: TB[i,j,:7]=(-s*(0,1.6,.8,2.4)[(i+2*j)%4] if j or abs(y-YC)>70 else -s*(0,.5)[i%2],up,t0+j*BEAT*.25,per,(cy[i]+cy[i+1])/2,ln,s*X)
            else: TB[i,j,:7]=(0,up,t0,per,(cy[i]+cy[i+1])/2,ln,s*X)
            if puz:
                TB[i,j,:7]=(0,up*.6,max(t0,6.),per,(cy[i]+cy[i+1])/2,ln*.8,s*X); full=0<j<len(cz)-2
                if full and r.random()<.62: TB[i,j,7:]=((cy[i]+cy[i+1])/2,(cz[j]+cz[j+1])/2,1 if (i+j)%2 else -1,-1.1+abs(y+cq*(i-nq/2)-9)/15+1.3*((i+j)%2)+.35*(j%3)); q=tuple(map(float,TB[i,j])); Lb.append((*sorted((s*(X+.22),s*(X+1.2))),cy[i]+.03,cy[i+1]-.03,cz[j]+.03,cz[j+1]-.03,0,q)); Lb.append((*sorted((s*(X+1.25),s*(X+7))),cy[i],cy[i+1],cz[j],cz[j+1],3,q[:7])); BLOCKS.append((q[10],s,q[7],q[8])); continue
            xs=sorted((s*(X+.95),s*(X+(7 if row==0 else 14)))); Lb.append((*xs,cy[i]+.01,cy[i+1]-.01,cz[j],cz[j+1],0,tuple(map(float,TB[i,j]))))
    top=hh-.9; dp=(7,14,13)[row]; X0=X+1.1      # roofs: tar and gravel, low walls, chimneys, vents, a few lit skylights
    for i in range(len(cy)-1):
        at_=tuple(map(float,TB[i,-1])); y0,y1=cy[i]+.02,cy[i+1]-.02; side=lambda a,b:tuple(sorted((s*(X0+a),s*(X0+b)))); Lb.append((*side(.35,dp-1.3),y0,y1,top,top+.12,1,at_)); Lb.append((*side(dp-1.35,dp-1.1),y0,y1,top,top+.9,0,at_))
        for _ in range(1 if row==0 else 4):
            q=r.uniform(y0,y1-.4); u=r.uniform(1,dp-3.2); w1,w2,hh_,m_=r.choice(((.7,.7,1.9,0),(1.4,1.0,.9,3),(2.4,1.6,1.5,3),(1.8,1.8,2.6,0),(.35,.35,2.4,3),(1.6,.9,.35,2),(1.1,2.2,.3,1))); Lb.append((*side(u,u+w1),q,min(q+w2,y1),top+.05,top+.12+hh_,m_,at_))
    for i,nm in enumerate(('out','rise','t0','per','yc','lean','hinge','my','mz','turn','t1')): me.attributes.new(nm,'FLOAT','POINT').data.foreach_set('value',TB[a,b,i].copy())
    bendy('front',me); bendy('behind',boxmesh('behind',Lb,[WALL,GM[1],SKYL,VENT]))
BAYS=[]
def rows(row,s):      # (which front, its size, its place); every second gap in the front row is a machine bay
    seq=(['stank','skriv','alder','doulton','skriv','cinema','smith','stank','sclater'] if s<0 else ['skriv','smith','alder','stank','doulton','skriv','sclater','cinema']) if row==0 else ['skriv','stank','doulton','skriv','stank']; y=Y0; i=0; out=[]
    while y<Y1-4:
        k=seq[i%len(seq)]; z=(1.25 if k in('sclater','stank') else 1.12) if row==0 else (1.9 if k=='skriv' else 2.3 if k=='stank' else 1.1); z*=1 if Y1-y-W[k]*z>9 else (Y1-y)/(W[k]*z); z=min(z,2.4); out.append((k,z,y+W[k]*z/2,i*7+s+row*50)); y+=W[k]*z+.04; i+=1
        if row==0 and i%2==0 and y<Y1-14: BAYS.append((s,y,y+BAY)); y+=BAY
    return out
ROWS={(row,s):rows(row,s) for row in(0,1,2) for s in(-1,1)}
import hashlib,time as _t; _a=_t.time(); CACHE=ROOT+'/real/takewalls.blend'; sig=hashlib.md5((SRCME[SRCME.index('def boxmesh('):SRCME.index('# ================= cars, lamps')]).encode()).hexdigest(); hit_=False
if os.path.exists(CACHE):
    with D.libraries.load(CACHE) as (f,to_): hit_=('sig '+sig) in f.texts; to_.meshes=[m for m in f.meshes if m.startswith(('front','behind'))] if hit_ else []
    if hit_:
        for m in to_.meshes:
            for i,x in enumerate(m.materials):      # use this scene's own materials, not the copies that came along
                nm=re_.sub(r'\.\d{3}$','',x.name); m.materials[i]=D.materials.get(nm,x)
            bendy(m.name.split('.')[0].split()[0],m)
if not hit_:
    for (row,s),L_ in ROWS.items():
        for k,z,y,sd in L_: front(k,z,s,y,row,sd)
    D.texts.new('sig '+sig); D.libraries.write(CACHE,{o.data for o in C.objects if o.name.startswith(('front','behind'))}|{D.texts['sig '+sig]},fake_user=True)
print('@ walls ready in',round(_t.time()-_a),'s, saved copy used:',hit_)
print('@ walls',len([o for o in C.objects if o.name.startswith('front')]),'triangles k',sum(len(o.data.polygons) for o in C.objects if o.type=='MESH' and o not in BODY)//1000,flush=True)
# ================= machinery: gear trains with the right ratios and phase, crank driven pistons, in open bays between the buildings
def iron(name,col,rough,metal):
    m=D.materials.new(name); m.use_nodes=True; n=m.node_tree; p=n.nodes['Principled BSDF']; p.inputs['Metallic'].default_value=metal; t1=n.nodes.new('ShaderNodeTexNoise'); t1.inputs['Scale'].default_value=2.6; t1.inputs['Detail'].default_value=11; t1.inputs['Roughness'].default_value=.68; o=n.nodes.new('ShaderNodeTexCoord'); n.links.new(o.outputs['Object'],t1.inputs['Vector']); q=n.nodes.new('ShaderNodeValToRGB'); e=q.color_ramp.elements; e[0].position=.36; e[0].color=(col[0]*.22,col[1]*.18,col[2]*.16,1); e[1].position=.64; e[1].color=(*col,1); n.links.new(t1.outputs[0],q.inputs[0]); n.links.new(q.outputs[0],p.inputs['Base Color']); w=n.nodes.new('ShaderNodeMapRange'); w.inputs[1].default_value=.3; w.inputs[2].default_value=.7; w.inputs[3].default_value=rough+.32; w.inputs[4].default_value=rough; n.links.new(t1.outputs[0],w.inputs[0]); n.links.new(w.outputs[0],p.inputs['Roughness']); b=n.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.25; b.inputs['Distance'].default_value=.02; n.links.new(t1.outputs[0],b.inputs['Height']); n.links.new(b.outputs[0],p.inputs['Normal']); return m
BRASS,STEEL,DARK=iron('old brass',(.52,.34,.13),.26,1),iron('worn steel',(.36,.37,.39),.24,1),iron('black iron',(.07,.068,.066),.42,.9); MOD=.17
def gear(n,thick,mat,name,MOD=MOD):      # teeth with sloping sides, a rim, spokes and a hub; turns around its own x axis
    R0=n*MOD/2; ro,rr=R0+MOD*.95,R0-MOD*1.15; ri=max(rr-.24,rr*.80); bm=bmesh.new(); out=[]
    for i in range(n):
        for a,q in((-.29,rr),(-.23,R0-.02),(-.115,ro),(.115,ro),(.23,R0-.02),(.29,rr)): th=2*math.pi*(i+a)/n; out.append((th,q))
    def ring(a,b,x0,x1):
        m=len(a); V=[[bm.verts.new((x,q*math.cos(th),q*math.sin(th))) for th,q in L_] for x,L_ in((x0,a),(x1,a),(x0,b),(x1,b))]
        for i in range(m):
            j=(i+1)%m
            for A_,B_,fl in((V[0],V[1],0),(V[3],V[2],0),(V[2],V[0],0),(V[1],V[3],0)): bm.faces.new((A_[i],A_[j],B_[j],B_[i]))
    h_=thick/2; ring(out,[(th,ri) for th,_ in out],-h_,h_); C_=[(2*math.pi*i/40,.0) for i in range(40)]; hub=max(.16,R0*.2); ring([(a,hub) for a,_ in C_],[(a,hub*.35) for a,_ in C_],-h_*1.7,h_*1.7); ring([(a,ri+.02) for a,_ in C_],[(a,ri-.07) for a,_ in C_],-h_*1.25,h_*1.25)
    if n>14:
        for i in range(5 if n<26 else 6):
            th=2*math.pi*i/(5 if n<26 else 6); w=max(.07,R0*.075); Q=[bm.verts.new((x,q*math.cos(th)-e*math.sin(th),q*math.sin(th)+e*math.cos(th))) for x in(-h_*.55,h_*.55) for q,e in((hub*.8,-w*1.5),(ri+.03,-w),(ri+.03,w),(hub*.8,w*1.5))]
            for f in((0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)): bm.faces.new([Q[g] for g in f])
        
    else: ring([(a,ri+.02) for a,_ in C_],[(a,hub*.9) for a,_ in C_],-h_*.5,h_*.5)
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); me=D.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(mat); return me
def rod(name,rad,l,mat,seg=24):
    bm=bmesh.new(); bmesh.ops.create_cone(bm,cap_ends=True,segments=seg,radius1=rad,radius2=rad,depth=l); me=D.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(mat); [setattr(p,'use_smooth',len(p.vertices)==4) for p in me.polygons]; return me
GEARS={(n,m.name):gear(n,.34,m,f'gear {n}') for n in(12,18,24,30) for m in(BRASS,STEEL,DARK)}; ROD,CYL,SHAFT=rod('piston rod',.13,5,STEEL),rod('cylinder',.27,3.2,DARK),rod('shaft',.09,2.6,STEEL); PIPE=rod('pipe',.10,16,DARK)
def ride2(name,me,y,fn): o=D.objects.new(name,me); C.objects.link(o); animate(o,lambda t:FM(y,t)@fn(t)); return o
drive=lambda t,t0:2*math.pi/24*3*(clock(max(0,t-t0))/BEAT)      # three teeth every beat
BIG={}; AXLE,POST=rod('axle',.28,5.6,STEEL),rod('post',.22,14,DARK); nb=0; print('@ bays at',[(s,round(a)) for s,a,b in BAYS],flush=True)
for s,y0,y1 in BAYS:
    y=(y0+y1)/2; r=random.Random(int(y*3)+s); t0=1.0+BEAT*round(max(0,abs(y-14)-12)/34); bz=[0]
    bendy('bay',boxmesh('bay',[(*sorted((s*14.6,s*15.4)),y0,y1,-1,13.5,0,(0,0,0,1,y,0,0))]+[(*sorted((s*11.2,s*15)),q,q+.28,-1,13.6,0,(0,0,0,1,y,0,0)) for q in(y0-.1,y1-.18)]+[(*sorted((s*10.9,s*15)),y0-.1,y1+.1,z,z+.45,0,(0,0,0,1,y,0,0)) for z in(4.3,8.9,13.3)]+[(*sorted((s*14.45,s*14.6)),y0+.5,y0+.62,1,13,1,(0,0,0,1,y,0,0))],[DARK,SKYL]))
    cy_,cz_=y+r.uniform(-.4,.4),1.75; n1=24; th=(lambda t,t0=t0:drive(t,t0)); lay=12.3; seq=[24]+[r.choice((12,18,30,24)) for _ in range(9)]; prev=None
    for q,n in enumerate(seq):
        R0=n*MOD/2
        if prev:
            pn,py,pz,pth=prev; dist=(pn+n)*MOD/2; ty=min(max(y+(1 if q%2 else -1)*r.uniform(.5,1.1),y0+.35+R0*.55),y1-.35-R0*.55); dy=max(-dist*.8,min(dist*.8,ty-py)); dz=math.sqrt(dist*dist-dy*dy); cy_,cz_=py+dy,pz+dz; ph=math.atan2(dz,dy); th=(lambda t,pth=pth,pn=pn,n=n,ph=ph:-(pn/n)*(pth(t)-ph)+ph+math.pi+math.pi/n)
            if cz_>12: break
        ride2('gear',GEARS[n,(BRASS,STEEL,DARK,BRASS)[q%4].name],y,lambda t,cy_=cy_,cz_=cz_,th=th:Tr((s*lay,cy_-y,cz_))@Matrix.Rotation(th(t),4,'X')); ride2('shaft',SHAFT,y,lambda t,cy_=cy_,cz_=cz_:Tr((s*(lay+1),cy_-y,cz_))@Ro(90,'Y')); prev=(n,cy_,cz_,th)
    for q,yy in enumerate((y0+.75,y1-.75)):      # pistons, a quarter turn apart
        ride2('cylinder',CYL,y,lambda t,yy=yy:Tr((s*11.55,yy-y,2.0))); ride2('piston',ROD,y,lambda t,yy=yy,q=q,t0=t0:Tr((s*11.55,yy-y,4.6+1.0*math.sin(drive(t,t0)*2+q*math.pi/2)))); ride2('pipe',PIPE,y,lambda t,yy=yy:Tr((s*14.3,yy-y,6)))
    if -25<y<110: l=D.lights.new('bay','AREA'); l.energy=170; l.size=1.2; l.color=(1,.60,.27); q=D.objects.new('bay light',l); C.objects.link(q); q.visible_camera=False; animate(q,lambda t,y=y,s=s:FM(y,t)@Tr((s*11.6,0,.5))@Ro(-s*28,'Y')@Ro(180,'X'))
    nb+=1
print('@ machine bays',nb,flush=True)
# ================= cars, lamps and people ride the ring
cars=[v for k,v in keep.items() if k.startswith('car')]; props={k.split('|')[0]:[] for k in keep if k.startswith('prop')}; [props[k.split('|')[0]].append(v) for k,v in keep.items() if k.startswith('prop')]; r=random.Random(4)
def ride(name,me,x,y,z,rot,v=0,fix=None):
    o=D.objects.new(name,me); C.objects.link(o); W_=Y1-Y0; at_=lambda t:Y0+(y+v*t-Y0)%W_; animate(o,lambda t:FM(at_(t),t)@Tr((x,0,z))@(Ro(rot,'Z') if fix is None else fix))
    if v:      # driving round again: unseen for the instant it goes from one end to the other
        for i in range(1,len(TT)):
            if abs(at_(TT[i])-at_(TT[i-1]))>W_/2:
                for f,h_ in((i-2,False),(i-1,True),(i,True),(i+1,False)):
                    f+=F0
                    if f>=F0: o.hide_render=h_; o.keyframe_insert('hide_render',frame=f)
    return o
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
exec(SRC[SRC.index('import glob\ncrowd'):SRC.index('F=list(range')].replace('ppl=[','ppl0=[')); S.render.fps=24; CLK.looks({a for d_ in crowd.m.values() for a in d_.values()}); ppl=[]; NM=sorted({a for a,b in crowd.m if b=='run'})
for i in range(46):
    rr=random.Random(i+3); s=rr.choice((-1,1)); d=-1 if i<16 else rr.choice((-1,1)); x=s*rr.uniform(7.9,9.6) if i%4 else s*rr.uniform(1.3,2.0); y=rr.uniform(14,75) if i<26 else rr.uniform(75,Y1-6); v=d*rr.uniform(2.8,4.4)
    if abs(x)<3 and d>0: d=-1; v=-abs(v)
    n=rr.choice(NM); o=D.objects.new('person '+n,crowd.m[n,'run'][0]); C.objects.link(o); animate(o,lambda t,x=x,y=y,v=v,d=d:FM(y+v*t,t)@extras.facing((x,0,.15 if abs(x)>7.2 else 0),(0,d,0),(0,0,1))); ph_=rr.random(); fr_=abs(v)/CLK.INFO[n]['stride']; (CLK.smooth(o,n,fr_,ph_,F0+1,N,FPS) if i<26 else ppl.append((o,n,ph_,fr_)))
def solid(me):      # pieces that never bend still need to know where their own stone and tarmac sit
    co=np.empty(len(me.vertices)*3,'f'); me.vertices.foreach_get('co',co); a=me.attributes.get('rest') or me.attributes.new('rest','FLOAT_VECTOR','POINT'); a.data.foreach_set('vector',co); return me
# ================= the slab that lifts you, and the folded city it lifts you into
SL_=boxmesh('slab',[(-1.9,1.9,-3.4,.52,-.55,.012,0,Z),(-2.0,2.0,-3.5,.60,-.80,-.5,1,Z)]+[(a,a+.24,-3.0,.2,-1.25,-.8,1,Z) for a in(-1.5,-.12,1.26)],[GM[0],DARK],.5); solid(SL_); o=D.objects.new('slab',SL_); C.objects.link(o); at0=STOP; animate(o,lambda t:Tr(F(0,at0,0,t)+Vector((0,0,lift(t)-.004)))@(FM(at0,t).to_3x3().to_4x4() if lift(t)<=0 else Matrix.Identity(4)))
for q in range(5): o=D.objects.new('ram',rod('ram %d'%q,.95-.13*q,72,STEEL if q%2 else DARK,40)); C.objects.link(o); animate(o,lambda t,q=q:Tr((0,at0-1.45,max(-37.5,lift(t)-1.0-36-66*q if q<4 else lift(t)-1.0-36-66*q))))
with D.libraries.load(ROOT+'/real/nyc.blend') as (f,to_): to_.meshes=['midtown','midtown low']
FO.materials(); CC=D.collections.new('new york'); C.children.link(CC); PL=[FO.plate(CC,'below',3,3,-1620,-850),FO.plate(CC,'above',4,3,-2600,-2000),FO.plate(CC,'left',3,3,-1900,-2500)]; PL[0].matrix_world=Tr((-60,0,-.12)); bpy.context.view_layer.update()
def hole(o,x0,x1,y0,y1):      # leave out every building that would stand where our street is
    M=o.matrix_world; me=o.data; n=len(me.polygons); ce=np.empty(n*3,'f'); me.polygons.foreach_get('center',ce); ce=ce.reshape(-1,3); W3=np.array(M); p=ce@W3[:3,:3].T+W3[:3,3]; ins=(p[:,0]>x0)&(p[:,0]<x1)&(p[:,1]>y0)&(p[:,1]<y1)
    if not ins.any(): return
    who=np.empty(n,'f'); me.attributes['bld'].data.foreach_get('value',who); mi=np.empty(n,'i'); me.polygons.foreach_get('material_index',mi); kill=ins|np.isin(who,np.unique(who[ins])); bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm,geom=[bm.faces[i] for i in np.where(kill)[0]],context='FACES'); m2=D.meshes.new(me.name+' with a street'); bm.to_mesh(m2); bm.free(); [m2.materials.append(x) for x in me.materials]; o.data=m2; print('@ made room in',o.name,int(kill.sum()),'faces',flush=True)
[hole(o,-63,63,Y0-6,Y1+6) for o in list(PL[0].children) if o.data.name.startswith('midtown')]
base=[FO.frame((840,1851,1500),(-.20,.13,-1),(0,1,-.13)),FO.frame((-2410,2451,900),(1,-.10,-.42),(.22,1,-.05))]
def swing(t,t0,d): x=min(max((.7*t+.3*clock(t)-t0)/d,0),1); return 1-ss(x)
animate(PL[1],lambda t:Tr((0,1300,0))@Matrix.Rotation(R(-48)*ss((t-23.3)/3.7),4,'Z')@Tr((0,-1300,0))@Tr((0,7000,900))@Matrix.Rotation(R(-34)*swing(t,13.,11.5),4,'X')@Tr((0,-7000,-900))@base[0]); animate(PL[2],lambda t:Tr((-3300,0,0))@Matrix.Rotation(R(-42)*swing(t,14.,10.5),4,'Y')@Tr((3300,0,0))@base[1])
for e in PL[1:]:
    for o in e.children: 
        o.visible_diffuse=False; o.visible_glossy=False; o.visible_shadow=True
        for f,v in((1,True),(int(9.9*24),True),(int(9.9*24)+1,False)): o.hide_render=v; o.keyframe_insert('hide_render',frame=f)
FO.lights(C,[([PL[0]],(.80,-.10,.60),4.6,(1,.84,.64),.16),([PL[1]],(.75,-.25,-.55),3.4,(1,.88,.72),.22),([PL[2]],(.75,-.55,.30),3.0,(1,.88,.74),.25)])
ST=D.collections.new('street lit'); [ST.objects.link(o) for o in C.objects if o.type=='MESH']
for nm,f_,p_,a_,c_ in(('street sun',(.80,-.10,.60),3.8,.012,(1,.86,.68)),('street air',(-.4,.1,.7),1.1,2.2,(.74,.88,1))):
    l=D.lights.new(nm,'SUN'); l.angle=a_; l.color=c_; o=D.objects.new(nm,l); C.objects.link(o); o.rotation_euler=Vector(f_).to_track_quat('Z','Y').to_euler(); o.light_linking.receiver_collection=ST; o.light_linking.blocker_collection=ST
    for f,e_ in((1,0),(int(12.8*24),0),(int(16*24),p_)): l.energy=e_; l.keyframe_insert('energy',frame=f)
V_=extras.vehicles(); _im=set(); [extras.small(_im,512)]; print('@ vehicles',sorted(V_)[:30],flush=True); LY=D.collections.new('stacked streets'); C.children.link(LY); rr=random.Random(11)
RG=boxmesh('strip',[(-7,7,-95,95,-1.1,0,0,Z)]+[(min(s*7.3,s*11.5),max(s*7.3,s*11.5),-95,95,-1.1,.15,1,Z) for s in(-1,1)]+[(s*7.15-.15,s*7.15+.15,-95,95,-1.1,.165,2,Z) for s in(-1,1)]+[(-.12+d,.0+d,-95,95,-.01,.004,4,Z) for d in(-.1,.22)]+[(x-.06,x+.06,q,q+2.6,-.01,.004,3,Z) for x in(-3.5,3.5) for q in range(-94,92,7)]+[(x,x+.9,-95,95,-2.3,-1.1,5,Z) for x in(-9,-3,2.2,8.2)]+[(-11.5,11.5,q,q+.7,-1.9,-1.1,5,Z) for q in range(-92,92,9)]+[(-6.4+i*1.05,-5.9+i*1.05,q,q+3.4,-.01,.005,3,Z) for q in(-42,38) for i in range(13)],GM+[DARK],99)
solid(RG)
def glide(o,M,frm,t0,d):      # comes in along one straight line, slows, stops dead in its place
    o.rotation_mode='QUATERNION'; l,q,_=M.decompose(); o.rotation_quaternion=q; o.location=l; ad=o.animation_data_create(); ad.action=D.actions.new(o.name)
    for j in range(3): fc=ad.action.fcurve_ensure_for_datablock(o,'location',index=j); k=fc.keyframe_points; k.add(len(TT)); co=np.empty(len(TT)*2,'f'); co[::2]=range(F0,F0+len(TT)); co[1::2]=[l[j]+frm[j]*(1-ss((t-t0)/d)) for t in TT]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(TT),'i')); fc.update()
def late(o,t0): 
    for f,v in((1,True),(int(t0*24),True),(int(t0*24)+1,False)): o.hide_render=v; o.keyframe_insert('hide_render',frame=f)
SL2=[k for k in('taxi','cab80','taxi','cab80','taxi','SUV','Sedan','Wagon','SUV','minivan','taxi','citybus') if k in V_]; spots=[(24,28,34,-6,3),(-27,44,66,38,-7),(30,38,88,-58,5),(-12,82,104,86,6),(-34,30,128,12,-9),(33,66,150,52,8),(4,14,176,-84,-5),(-40,60,196,-30,6)]
for i,(x,y,z,yw,bk) in enumerate(spots):
    M=Tr((x,y,z))@Ro(yw,'Z')@Ro(bk,'Y'); e=D.objects.new('stack %d'%i,None); LY.objects.link(e); ax=M.to_3x3()@Vector((0,1,0)); glide(e,M,ax*(150 if i%2 else -150),13.2+i*.45,4.6)
    o=D.objects.new('strip',RG); LY.objects.link(o); o.parent=e; late(o,13.1)
    for ln,(lx,v) in enumerate(((-5.2,-6),(-1.9,-9),(1.9,8),(5.2,5.5))):
        far_=92-abs(v)*.35*9; q=-far_+rr.uniform(0,6)
        while q<far_:
            me=V_[rr.choice(SL2)]; c_=D.objects.new('cab',me); LY.objects.link(c_); c_.parent=e; c_.rotation_euler=(0,0,0 if v>0 else math.pi); late(c_,13.1)
            for f,tt in((1,0.),(N+1,END)): c_.location=(lx,q+v*(tt-19)*(.35),0); c_.keyframe_insert('location',frame=f)
            for fc in c_.animation_data.action.fcurve_ensure_for_datablock(c_,'location',index=1),: [setattr(k,'interpolation','LINEAR') for k in fc.keyframe_points]
            q+=rr.uniform(6.6,12)
    for j in range(9): n=rr.choice(NM); s=rr.choice((-1,1)); o=D.objects.new('person '+n,crowd.m[n,'run'][0]); LY.objects.link(o); o.parent=e; o.matrix_local=extras.facing((s*rr.uniform(8,11),rr.uniform(-60,60),.15),(0,s,0),(0,0,1)); late(o,13.1); ppl.append((o,n,rr.random(),1.))
ROOF_=D.materials['city roof']; CH={k:boxmesh('chunk '+k,[(-W[k]/2+.9,W[k]/2-.9,.9,W[k]-.9,.3,H[k]-.6,1,Z),(-W[k]/2+.15,W[k]/2-.15,.15,W[k]-.15,.05,.5,1,Z),(-W[k]/2+.3,W[k]/2-.3,.3,W[k]-.3,H[k]-1.2,H[k]-.75,1,Z)]+[(-W[k]/2+a*W[k],-W[k]/2+a*W[k]+w_,b*W[k],b*W[k]+w_*1.3,H[k]-.8,H[k]+h_,0,Z) for a,b,w_,h_ in((.2,.25,1.6,1.5),(.62,.5,2.4,2.2),(.35,.7,.9,.7))],[SOOT,ROOF_]) for k in KIT}
[solid(m) for m in CH.values()]
for i in range(38):      # whole buildings' worth of carved front, square to one another in quarter turns, never spinning
    k=rr.choice([q for q in KIT if q!='cinema']); a=rr.uniform(0,2*math.pi); d=rr.uniform(27,66); d+=30 if math.sin(a)>.35 and d<58 else 0; z=rr.uniform(22,235); face=math.degrees(a)+90; M=Tr((d*math.cos(a),STOP+d*math.sin(a),z))@Ro(face+rr.choice((0,0,0,90,-90)),'Z')@Ro(rr.choice((0,0,90,-90,180)),'Y')@Ro(rr.choice((0,0,-24,18)),'X')@Matrix.Scale(1,4)@Tr((0,0,-H[k]/2)); e=D.objects.new('piece %d'%i,None); LY.objects.link(e); ax=M.to_3x3()@Vector(((1,0,0),(0,0,1),(0,1,0))[i%3]); glide(e,M,ax*rr.choice((-34,34,48)),13.4+z/40+rr.uniform(-.6,.8),4.2)
    for q_ in range(5):
        o=D.objects.new('piece',KIT[k] if q_<4 else CH[k]); LY.objects.link(o); o.parent=e; late(o,13.2)
        if q_<4: o.matrix_local=Tr((0,W[k]/2,0))@Ro(90*q_,'Z')@Tr((0,-W[k]/2,0))
[ST.objects.link(o) for o in LY.objects if o.type=='MESH']; print('@ stacked layer',len(LY.objects),'things',flush=True)
# ================= materials: textures stick to the bending stone, damp road, lit windows
for m in D.materials:
    if not m.use_nodes: continue
    n=m.node_tree; o=next((x for x in n.nodes if x.type=='TEX_COORD' and x.outputs['Object'].links),None)
    if m in GM or m in(BRICK,SOOT):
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
wn.links.new(e,mn.inputs[0]); wn.links.new(mn.outputs[0],hs.inputs['Color']); wn.links.new(hs.outputs[0],tint.inputs[0]); wn.links.new(tint.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=.85; am=wn.nodes.new('ShaderNodeMix'); am.data_type='RGBA'; am.inputs[7].default_value=(*[v*.55 for v in FO.AIR],1); wn.links.new(tint.outputs[0],am.inputs[6]); wn.links.new(am.outputs[2],bg.inputs[0])
for f,v in((1,0.),(int(12.6*24),0.),(int(15.5*24),.92)): am.inputs[0].default_value=v; am.inputs[0].keyframe_insert('default_value',frame=f)
l=D.lights.new('cloud glow','POINT'); l.color=(.72,.85,1); l.shadow_soft_size=16; o=D.objects.new('cloud glow',l); C.objects.link(o); o.location=(0,YC-6,60); o.visible_glossy=False; o.visible_camera=False
for f,e_ in((1,0),(int(3*24),0),(int(8*24),52000),(int(12.6*24),64000),(int(15.5*24),0)): l.energy=e_; l.keyframe_insert('energy',frame=f)      # storm light left inside the ring once the sky is shut out
c=cam((0,0,1),(0,9,1),20); c.data.clip_start=.06; c.data.clip_end=32000; c.data.dof.use_dof=True; c.data.dof.aperture_fstop=4; foc=curve([0,4.6,5,h,h+.6,h+1.6,h+3,h+5,28],[16,20,6,3,1.2,6,50,90,300]); animate(c,lambda t:VV[IDX[round(t*FPS)]]@Matrix(((1,0,0,0),(0,0,-1,0),(0,1,0,0),(0,0,0,1))))
for f,t in enumerate(TT,F0): c.data.dof.focus_distance=float(foc(t)); c.data.dof.keyframe_insert('focus_distance',frame=f)
S.render.use_motion_blur=True; S.render.motion_blur_shutter=.42; S['expo']=[0.,3.,4.9,h-.4,h+.4,h+1.7,h+2.8,14.,16.,18.5,28.]; S['expov']=[.62,.66,1.05,1.15,1.95,1.6,1.25,.55,-.35,-.85,-.95]
q=[v.to_quaternion() for v in VV]; an=[math.degrees(a.rotation_difference(b).angle) for a,b in zip(q,q[1:])]; an=[min(a,360-a) for a in an]; print('@ turn per frame typical',round(float(np.median(an)),1),'most',sorted(((round(a,1),i) for i,a in enumerate(an)),reverse=True)[:5],'| objects',len(C.objects),flush=True)
for o,n,ph,fr in ppl: o['n'],o['ph'],o['fr']=n,ph,fr
for f in(60,112,180,300):
    S.frame_set(f); dg=bpy.context.evaluated_depsgraph_get(); o=C.objects['ground']; m=o.evaluated_get(dg).data; idx=range(0,len(m.vertices),997); yc_=o.data.attributes['yc'].data; print('@ bend mismatch at',f,round(max((m.vertices[i].co-FM(yc_[i].value,T(f))@(o.data.vertices[i].co-Vector((0,yc_[i].value,0)))).length for i in idx),4),'m',flush=True)
import json; json.dump(sorted(BLOCKS),open(ROOT+'/look/blocks.json','w')) if BLOCKS else None; S['N'],S['hit'],S['F0']=N,HIT,F0; import clear; clear.run(); bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/take.blend',compress=False); print('@ scene saved',flush=True)
