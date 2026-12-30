import shutil; shutil.copy('scripts/take.py','look/take_chunks.py'); shutil.copy('scripts/takeshots.py','look/takeshots_old.py'); shutil.copy('scripts/soundtake.py','look/soundtake_v2.py')
def edit(p):
    global t,path; path=p; t=open(p).read()
def r(a,b,c=1):
    global t; assert t.count(a)==c,(path,t.count(a),a[:80]); t=t.replace(a,b)
def save(): open(path,'w').write(t)
edit('scripts/take.py')
# two more seconds of an ordinary street before anything bends: the film starts at frame F0
r("TT=[T(f) for f in range(0,N+2)]","F0=-48; TT=[T(f) for f in range(F0,N+2)]      # frame F0+1 is the first one shown")
n=t.count("co[::2]=range(len(M))")+t.count("co[::2]=range(len(TT))"); t=t.replace("co[::2]=range(len(M))","co[::2]=range(F0,F0+len(M))").replace("co[::2]=range(len(TT))","co[::2]=range(F0,F0+len(TT))"); assert n==3,n
r("for f,t in enumerate(TT): c.data.dof","for f,t in enumerate(TT,F0): c.data.dof")
r("for f,h_ in((i-2,False),(i-1,True),(i,True),(i+1,False)):\n                    if f>=0: o.hide_render","for f,h_ in((i-2,False),(i-1,True),(i,True),(i+1,False)):\n                    f+=F0\n                    if f>=F0: o.hide_render")
r("def stride(t): return step","def stride(t): return t*(1.35+.38*3.8) if t<0 else step")
r(",.9+abs(y+cq*(i-nq/2)-13)/17",",-1.1+abs(y+cq*(i-nq/2)-9)/15")
# the overhead city makes the same move as the first stone in the wall: one slow turn, then it locks
r("animate(PL[1],lambda t:Tr((0,7000,900))","animate(PL[1],lambda t:Tr((0,1300,0))@Matrix.Rotation(R(-48)*ss((t-23.3)/3.7),4,'Z')@Tr((0,-1300,0))@Tr((0,7000,900))")
r("d=rr.uniform(27,66); z=","d=rr.uniform(27,66); d+=30 if math.sin(a)>.35 and d<58 else 0; z=")
r("(-.4,.1,.7),.6,2.2,","(-.4,.1,.7),1.1,2.2,")
# the people: real strides, worn clothes
r("ppl.append((o,n,rr.random(),abs(v)/2.7))","ph_=rr.random(); fr_=abs(v)/CLK.INFO[n]['stride']; (CLK.smooth(o,n,fr_,ph_,F0+1,N,FPS) if i<26 else ppl.append((o,n,ph_,fr_)))")
r("import body as BD, fold as FO,","import body as BD, fold as FO, crowdlook as CLK,")
r("S.render.fps=24; ppl=[];","S.render.fps=24; CLK.looks({a for d_ in crowd.m.values() for a in d_.values()}); ppl=[];")
r("S['N'],S['hit']=N,HIT;","S['N'],S['hit'],S['F0']=N,HIT,F0;")
# your body is posed before the city exists: hundreds of times quicker
i=t.index("# ================= your body: torso"); j=t.index("c=cam((0,0,1),(0,9,1),20)"); blk=t[i:j]; t=t[:i]+t[j:]; k=t.index("# ================= the bend itself"); t=t[:k]+blk+t[k:]
save()
edit('scripts/extras.py')
r("        with D.libraries.load(ROOT+'/people/crowd.blend') as (f,t): t.meshes=[n for n in f.meshes if n.split()[0] in names and n.split()[1] in kinds]\n","""        have=[]
        for lib,ks in(('crowd2',[k for k in kinds if k=='run']),('crowd',[k for k in kinds if k!='run'])):
            if not ks: continue
            with D.libraries.load(f'{ROOT}/people/{lib}.blend') as (f,t): t.meshes=[n for n in f.meshes if n.split()[0] in names and n.split()[1] in ks]
            have+=t.meshes
"""); r("for a in t.meshes]; [dye","for a in have]; [dye"); save()
edit('scripts/crowdlook.py'); r("def smooth(o,n,freq,ph,N,fps):","def smooth(o,n,freq,ph,f0,N,fps):"); r("    base=0.\n    for f in range(1,N+1):","    base=math.floor(u(f0)/48)*48.\n    for f in range(f0,N+1):"); r("pts=[(1-.0,u(1))]+pts","pts=[(f0,u(f0)-math.floor(u(f0)/48)*48)]+pts"); save()
edit('scripts/realbody.py'); r("def hands(rig,N,fps):","def hands(rig,N,fps,F0=0):"); r("T=np.arange(1,N+1)/fps","FR=np.arange(F0+1,N+1); n0=len(FR); T=(FR-1)/fps"); r("for x in range(1,N+1)])","for x in FR])"); r("for q in range(N): V[q]","for q in range(n0): V[q]"); r("for x in range(1,N):","for x in range(1,n0):"); r("c.keyframe_points.add(N); z=np.empty(N*2,'f'); z[::2]=np.arange(1,N+1);","c.keyframe_points.add(n0); z=np.empty(n0*2,'f'); z[::2]=FR;"); r("np.ones(N,'i')","np.ones(n0,'i')")
r("def cloth(rig,what,old,ty,fps):","def cloth(rig,what,old,ty,fps,F0=0):"); r("c.frame_start=1;","c.frame_start=F0+1;"); r("def apply(N=660,fps=24,cloths=True):","def apply(N=660,fps=24,cloths=True,F0=0):"); r("hands(rig,N,fps)\n","hands(rig,N,fps,F0)\n"); r("True,fps);","True,fps,F0);"); r("False,fps)","False,fps,F0)")
r("3.2,clamp=True); c=k.mix(rim,c,(.09,.05,.04))","2.2,clamp=True); c=k.mix(k.f('MULTIPLY',rim,.55),c,(.13,.07,.055))")
r("    else: hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.45; hs.inputs['Value'].default_value=.42; k.t.links.new(b,hs.inputs['Color']); c=k.mix(k.rng(k.noise(v,14,9,.7),.5,.7,0,.5),hs.outputs[0],(.06,.052,.045))","""    else:
        for x in k.t.nodes:
            if x.type=='BUMP': x.inputs['Strength'].default_value*=.4
        hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.45; hs.inputs['Value'].default_value=.42; k.t.links.new(b,hs.inputs['Color']); c=k.mix(.6,hs.outputs[0],(.040,.026,.026)); c=k.mix(k.rng(k.noise(v,14,9,.7),.5,.7,0,.5),c,(.06,.052,.045))""")
t+="""if __name__=='__main__':      # -b real/take.blend -P scripts/realbody.py : dress the finished take
    import sys; S=bpy.context.scene; apply(int(S['N']),S.render.fps,True,int(S.get('F0',0))); bpy.ops.wm.save_mainfile(compress=False); print('@ dressed',flush=True)
"""; save()
edit('scripts/clothsim.py'); r("N=int(A[1]) if len(A)>1 else 660;","N=int(A[1]) if len(A)>1 else int(S.get('N',660)); F1=int(S.get('F0',0))+1;"); n=t.count("range(1,N+1)"); t=t.replace("range(1,N+1)","range(F1,N+1)"); assert n==3,n; n=t.count("S.frame_set(1)"); t=t.replace("S.frame_set(1)","S.frame_set(F1)"); assert n==2; r("point_cache.frame_start=1;","point_cache.frame_start=F1;"); r("if f in(1,10,30)","if f in(F1,F1+10)"); save()
edit('scripts/clear.py'); save()
edit('scripts/takeshots.py'); r("N=S['N'];","F0=int(S.get('F0',0)); N=S['N']-F0;"); r("S.frame_set(f); t=(f-1)/24;","f_=f+F0; S.frame_set(f_); t=(f_-1)/24;"); r("(((f-1)/24*o['fr']","(((f_-1)/24*o['fr']"); save()      # pictures are still numbered from 1
# ---- sound: everything keeps its place in the story, which now begins two seconds earlier
edit('scripts/soundtake.py'); r("LEN=27.54;","PRE=2.; LEN=27.54;"); r(".replace('6.517',str(LEN)))",".replace('6.517',str(LEN+PRE)))"); r("T=np.arange(N)/SR\n","T=np.arange(N)/SR-PRE; put_=put\ndef put(x,t,*a,**k): return put_(x,t+PRE,*a,**k)\n"); r("np.interp(np.arange(mix.shape[1])/SR,","np.interp(np.arange(mix.shape[1])/SR-PRE,"); r("put(band(loop(norm(rec('2981',2,9)),N),160,1400)*I([0,.3,","put(band(loop(norm(rec('2981',2,9)),N),160,1400)*I([-2,-1.6,"); r(",0,.05,-.4,.4,.5)",",-PRE,.05,-.4,.4,.5)"); r("put(band(y,120,900)*speed**.8,0,","put(band(y,120,900)*speed**.8,-PRE,"); r("speed**2,0,.38","speed**2,-PRE,.38")
r("ph=0; k=0\nfor i in range(int(4.6*200)):\n    t=i/200;","ph=0; k=0\nfor i in range(int(6.6*200)):\n    t=i/200-PRE;"); r("t=.15\nwhile t<4.2:","t=-1.7\nwhile t<4.2:"); r("if .2<a<9: ev","if -1.5<a<9: ev"); r("if len(used)>=16","if len(used)>=20"); r("for b in range(1,int(LEN)):","for b in range(-1,int(LEN)):"); r("[t,[1,2.5,5" if False else "np.interp(t,[1,2.5,5,8.5","np.interp(t,[1,2.5,5,8.5"); r("chunk[b%4]","chunk[b%4]")
r("for a,g in((23.6,.8),(24.9,1.))","for a,g in((23.2,.7),(24.6,.6),(26.95,1.15))"); r("24.95,.26,0,None,.7)","26.95,.30,0,None,.7)"); save(); print('ok')
