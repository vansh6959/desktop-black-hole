import shutil; shutil.copy('scripts/take.py','look/take_fold.py'); t=open('scripts/take.py').read()
def r(a,b,c=1):
    global t; assert t.count(a)==c,(t.count(a),a[:80]); t=t.replace(a,b)
# ---- slower, cleaner clock
r("BEAT=.5\n","BEAT=1.\n"); r("ss((t/BEAT-n)/.62)","ss((t/BEAT-n)/.78)"); r("ma('SUBTRACT',bt,bf),.62)","ma('SUBTRACT',bt,bf),.78)"); r("ma('SUBTRACT',a,fl),.6)","ma('SUBTRACT',a,fl),.78)")
r("(.6*t+.4*clock(t)-BEND[0])","(.75*t+.25*clock(t)-BEND[0])"); r("(.6*t+.4*clock(t)-OPEN[0])","(.75*t+.25*clock(t)-OPEN[0])"); r("ma('MULTIPLY',.6,t_),ma('MULTIPLY',.4,ck)","ma('MULTIPLY',.75,t_),ma('MULTIPLY',.25,ck)",2)
r("per0=r.choice((.5,.5,1.0))","per0=r.choice((1.,1.,2.))"); r("END=22.6;","END=27.5;"); r("while tm<24:","while tm<29:"); r("LIFT=(12.75,8.6,330.)","LIFT=(12.75,12.6,330.)")
r("14.1,15.1,15.8,17.0,18.3,19.8,21.2,23]\n","14.2,15.6,16.5,17.8,19.5,21.3,23.3,28]\n"); r("58,2,-50,-14,2,9,17,20])","58,6,-46,-12,10,2,6,14])"); r("5,2,-3,-12,-17,-6,10,3,0])","5,2,-3,-20,16,-12,4,0])" if "5,2,-3,-12,-17,-6,10,3,0])" in t and False else "5,2,-3,-20,-4,18,-12,4,0])")
r("h+5,23]","h+5,28]",3); r("15,15.8,17,23]","15,16.5,18,28]"); r("h+5,15.8,17.5,23]","h+5,16.5,18.2,28]",2)
r("h+2.8,14.,16.,23.]","h+2.8,14.,17.5,28.]"); r("swing(t,11.5,9.5)","swing(t,13.,11.5)"); r("swing(t,12.5,8.5)","swing(t,14.,10.5)")
# ---- wall blocks that slide out, turn a quarter, slide home
r("('out','rise','t0','per','yc','lean','hinge')","('out','rise','t0','per','yc','lean','hinge','my','mz','turn','t1')",2); r("AT+=[at_]*4","AT+=[(tuple(at_)+(0,)*11)[:11]]*4")
r("s_=ma('SIGN',xyz.outputs[0]); x=ma('ADD',x,ma('MULTIPLY',at('out')","""s_=ma('SIGN',xyz.outputs[0]); pz=ma('MINIMUM',ma('MAXIMUM',ma('DIVIDE',ma('SUBTRACT',t_,at('t1')),PZ),0.),3.); pf=ma('FLOOR',pz); pr=ma('SUBTRACT',pz,pf); on_=ma('ABSOLUTE',at('turn')); seg_=lambda a,b:sm(ma('DIVIDE',ma('SUBTRACT',pr,a),b-a))
an=ma('MULTIPLY',ma('MULTIPLY',at('turn'),math.pi/2),ma('ADD',pf,seg_(.27,.74))); dy_,dz_=ma('SUBTRACT',y,at('my')),ma('SUBTRACT',z,at('mz')); c1,s1=ma('COSINE',an),ma('SINE',an); z0_=z; my_=ma('ADD',at('my'),ma('SUBTRACT',ma('MULTIPLY',dy_,c1),ma('MULTIPLY',dz_,s1))); mz_=ma('ADD',at('mz'),ma('ADD',ma('MULTIPLY',dy_,s1),ma('MULTIPLY',dz_,c1))); y,z=ma('ADD',ma('MULTIPLY',on_,my_),ma('MULTIPLY',ma('SUBTRACT',1.,on_),y)),ma('ADD',ma('MULTIPLY',on_,mz_),ma('MULTIPLY',ma('SUBTRACT',1.,on_),z)); x=ma('SUBTRACT',x,ma('MULTIPLY',ma('MULTIPLY',s_,on_),ma('MULTIPLY',1.5,ma('SUBTRACT',seg_(0.,.24),seg_(.77,1.)))))
x=ma('ADD',x,ma('MULTIPLY',at('out')""")
r("def spine(y,t):","PZ=2.6      # seconds for one block: out, quarter turn, home\ndef spine(y,t):")
r("    cy.append(y+w/2); cz.append(hh-.9)\n","""    puz=row==0 and -16<y<80
    if puz: nq=max(2,round(w/3.3)); cq=w/nq; cy=[y-w/2+cq*i for i in range(nq)]; cz=[-14.]+[4.5+cq*i for i in range(12) if 4.5+cq*i<hh-1.2]
    cy.append(y+w/2); cz.append(hh-.9)
""")
r("TB=np.zeros((len(cy)-1,len(cz)-1,7),'f')","TB=np.zeros((len(cy)-1,len(cz)-1,11),'f')")
r("            else: TB[i,j]=(0,up,t0,per,(cy[i]+cy[i+1])/2,ln,s*X)\n            xs=","""            else: TB[i,j,:7]=(0,up,t0,per,(cy[i]+cy[i+1])/2,ln,s*X)
            if puz:
                TB[i,j,:7]=(0,up*.6,max(t0,6.),per,(cy[i]+cy[i+1])/2,ln*.8,s*X); full=0<j<len(cz)-2
                if full and r.random()<.62: TB[i,j,7:]=((cy[i]+cy[i+1])/2,(cz[j]+cz[j+1])/2,1 if (i+j)%2 else -1,.9+abs(y+cq*(i-nq/2)-13)/17+1.3*((i+j)%2)+.35*(j%3)); q=tuple(map(float,TB[i,j])); Lb.append((*sorted((s*(X+.22),s*(X+1.2))),cy[i]+.03,cy[i+1]-.03,cz[j]+.03,cz[j+1]-.03,0,q)); Lb.append((*sorted((s*(X+1.25),s*(X+7))),cy[i],cy[i+1],cz[j],cz[j+1],3,q[:7])); BLOCKS.append((q[10],s,q[7],q[8])); continue
            xs=""")
r("-s*X)","-s*X)") if False else None
r("BAY=5.2; LOD={}\n","BAY=5.2; LOD={}; BLOCKS=[]\n"); r("if row==0:\n                TB[i,j]","if row==0:\n                TB[i,j]") if False else None
t=t.replace("TB[i,j]=(-s*(0,1.6,.8,2.4)[(i+2*j)%4]","TB[i,j,:7]=(-s*(0,1.6,.8,2.4)[(i+2*j)%4]")
# ---- streets stacked at different heights and angles, with their own traffic, and whole pieces of facade gliding on straight rails
r("# ================= materials: textures stick","""V_=extras.vehicles(); _im=set(); [extras.small(_im,512)]; print('@ vehicles',sorted(V_)[:30],flush=True); LY=D.collections.new('stacked streets'); C.children.link(LY); rr=random.Random(11)
RG=boxmesh('strip',[(-7,7,-95,95,-1.1,0,0,Z)]+[(min(s*7.3,s*11.5),max(s*7.3,s*11.5),-95,95,-1.1,.15,1,Z) for s in(-1,1)]+[(s*7.15-.15,s*7.15+.15,-95,95,-1.1,.165,2,Z) for s in(-1,1)]+[(-.12+d,.0+d,-95,95,-.01,.004,4,Z) for d in(-.1,.22)]+[(x-.06,x+.06,q,q+2.6,-.01,.004,3,Z) for x in(-3.5,3.5) for q in range(-94,92,7)]+[(x,x+.9,-95,95,-2.3,-1.1,5,Z) for x in(-9,-3,2.2,8.2)]+[(-11.5,11.5,q,q+.7,-1.9,-1.1,5,Z) for q in range(-92,92,9)]+[(-6.4+i*1.05,-5.9+i*1.05,q,q+3.4,-.01,.005,3,Z) for q in(-42,38) for i in range(13)],GM+[DARK],99)
def glide(o,M,frm,t0,d):      # comes in along one straight line, slows, stops dead in its place
    o.rotation_mode='QUATERNION'; l,q,_=M.decompose(); o.rotation_quaternion=q; o.location=l; ad=o.animation_data_create(); ad.action=D.actions.new(o.name)
    for j in range(3): fc=ad.action.fcurve_ensure_for_datablock(o,'location',index=j); k=fc.keyframe_points; k.add(len(TT)); co=np.empty(len(TT)*2,'f'); co[::2]=range(len(TT)); co[1::2]=[l[j]+frm[j]*(1-ss((t-t0)/d)) for t in TT]; k.foreach_set('co',co); k.foreach_set('interpolation',np.ones(len(TT),'i')); fc.update()
def late(o,t0): 
    for f,v in((1,True),(int(t0*24),True),(int(t0*24)+1,False)): o.hide_render=v; o.keyframe_insert('hide_render',frame=f)
SL2=[k for k in('taxi','cab80','taxi','cab80','taxi','SUV','Sedan','Wagon','SUV','minivan','taxi','citybus') if k in V_]; spots=[(24,28,34,-6,3),(-27,44,66,38,-7),(30,38,88,-58,5),(-12,82,104,86,6),(-34,30,128,12,-9),(33,66,150,52,8),(4,14,176,-84,-5),(-40,60,196,-30,6)]
for i,(x,y,z,yw,bk) in enumerate(spots):
    M=Tr((x,y,z))@Ro(yw,'Z')@Ro(bk,'Y'); e=D.objects.new('stack %d'%i,None); LY.objects.link(e); ax=M.to_3x3()@Vector((0,1,0)); glide(e,M,ax*(150 if i%2 else -150),13.2+i*.45,4.6)
    o=D.objects.new('strip',RG); LY.objects.link(o); o.parent=e; late(o,13.1)
    for ln,(lx,v) in enumerate(((-5.2,-6),(-1.9,-9),(1.9,8),(5.2,5.5))):
        q=-90+rr.uniform(0,6)
        while q<90:
            me=V_[rr.choice(SL2)]; c_=D.objects.new('cab',me); LY.objects.link(c_); c_.parent=e; c_.rotation_euler=(0,0,0 if v>0 else math.pi); late(c_,13.1)
            for f,tt in((1,0.),(N+1,END)): c_.location=(lx,q+v*(tt-19)*(.35),0); c_.keyframe_insert('location',frame=f)
            for fc in c_.animation_data.action.fcurve_ensure_for_datablock(c_,'location',index=1),: [setattr(k,'interpolation','LINEAR') for k in fc.keyframe_points]
            q+=rr.uniform(6.6,12)
    for j in range(9): n=rr.choice(NM); s=rr.choice((-1,1)); o=D.objects.new('person '+n,crowd.m[n,'run'][0]); LY.objects.link(o); o.parent=e; o.matrix_local=extras.facing((s*rr.uniform(8,11),rr.uniform(-60,60),.15),(0,s,0),(0,0,1)); late(o,13.1); ppl.append((o,n,rr.random(),1.))
CH={k:boxmesh('chunk '+k,[(-W[k]/2+.12,W[k]/2-.12,.9,7.5,.12,H[k]-1.0,0,Z),(-W[k]/2-.25,W[k]/2+.25,.4,7.8,-.9,.12,1,Z),(-W[k]/2-.3,W[k]/2+.3,.2,7.9,H[k]-1.0,H[k]-.35,1,Z)],[SOOT,GM[2]]) for k in KIT}
for i in range(54):      # whole buildings' worth of carved front, square to one another in quarter turns, never spinning
    k=rr.choice([q for q in KIT if q!='cinema']); a=rr.uniform(0,2*math.pi); d=rr.uniform(21,62); z=rr.uniform(22,235); face=math.degrees(a)+90; M=Tr((d*math.cos(a),STOP+d*math.sin(a),z))@Ro(face+rr.choice((0,0,0,90,-90)),'Z')@Ro(rr.choice((0,0,90,-90,180)),'Y')@Ro(rr.choice((0,0,-24,18)),'X')@Matrix.Scale(1,4)@Tr((0,0,-H[k]/2)); e=D.objects.new('piece %d'%i,None); LY.objects.link(e); ax=M.to_3x3()@Vector(((1,0,0),(0,0,1),(0,1,0))[i%3]); glide(e,M,ax*rr.choice((-34,34,48)),13.4+z/40+rr.uniform(-.6,.8),4.2)
    for me in(KIT[k],CH[k]): o=D.objects.new('piece',me); LY.objects.link(o); o.parent=e; late(o,13.2)
[ST.objects.link(o) for o in LY.objects if o.type=='MESH']; print('@ stacked layer',len(LY.objects),'things',flush=True)
# ================= materials: textures stick""")
r("S['N'],S['hit']=N,HIT;","import json; json.dump(sorted(BLOCKS),open(ROOT+'/look/blocks.json','w')) if BLOCKS else None; S['N'],S['hit']=N,HIT;")
open('scripts/take.py','w').write(t); print('ok')
