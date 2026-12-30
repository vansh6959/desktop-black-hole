# Makes your body look lived in: skin with knuckle creases, tendons, veins and nails, real cloth from the caches, worn dark shoes, hands that never hold one shape. apply(rig) works on the test scene and on the take
import bpy,os,math; import numpy as np; from mathutils import Vector,Quaternion,Matrix
D=bpy.data; ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
class K:
    def __init__(s,m): s.m=m; m.use_nodes=True; s.t=m.node_tree; s.p=next(x for x in s.t.nodes if x.type=='BSDF_PRINCIPLED')
    def n(s,k,**kw): q=s.t.nodes.new(k); [setattr(q,a,v) for a,v in kw.items()]; return q
    def set(s,q,v): (s.t.links.new(v,q) if hasattr(v,'node') else setattr(q,'default_value',v))
    def f(s,op,*a,clamp=False): q=s.n('ShaderNodeMath',operation=op,use_clamp=clamp); [s.set(q.inputs[i],v) for i,v in enumerate(a)]; return q.outputs[0]
    def at(s,name,vec=False): return s.n('ShaderNodeAttribute',attribute_name=name).outputs['Vector' if vec else 'Fac']
    def noise(s,v,sc,det=5,rough=.6): q=s.n('ShaderNodeTexNoise'); s.t.links.new(v,q.inputs['Vector']); q.inputs['Scale'].default_value=sc; q.inputs['Detail'].default_value=det; q.inputs['Roughness'].default_value=rough; return q.outputs[0]
    def cells(s,v,sc,feat='DISTANCE_TO_EDGE'): q=s.n('ShaderNodeTexVoronoi',feature=feat); s.t.links.new(v,q.inputs['Vector']); q.inputs['Scale'].default_value=sc; return q.outputs[0]
    def rng(s,x,a,b,c=0.,d=1.): q=s.n('ShaderNodeMapRange'); s.t.links.new(x,q.inputs[0]); [setattr(q.inputs[i+1],'default_value',v) for i,v in enumerate((a,b,c,d))]; return q.outputs[0]
    def mix(s,f,a,b,how='MIX'): q=s.n('ShaderNodeMix',data_type='RGBA',blend_type=how); [s.set(q.inputs[i],((*v,1) if isinstance(v,tuple) else v)) for i,v in((0,f),(6,a),(7,b))]; return q.outputs[2]
    def bump(s,h,dist,strength=1.,after=None):
        q=s.n('ShaderNodeBump'); q.inputs['Distance'].default_value=dist; q.inputs['Strength'].default_value=strength; s.t.links.new(h,q.inputs['Height']); s.t.links.new(after,q.inputs['Normal']) if after else None; return q.outputs[0]
    def base(s): return s.p.inputs['Base Color'].links[0].from_socket
def hand_marks(me,rig):      # where the joints, tendons and nails are, measured from the bones
    B=rig.data.bones; n=len(me.vertices); co=np.empty(n*3); me.vertices.foreach_get('co',co); KB=me.shape_keys.key_blocks if me.shape_keys else []
    if KB:      # the real body is the base plus its shape keys
        rd=lambda k:(lambda z:(k.data.foreach_get('co',z),z)[1])(np.empty(n*3)); b0=rd(KB[0]); co=b0.copy()
        for k in KB[1:]:
            if k.value and not k.mute: co+=(rd(k)-rd(k.relative_key))*k.value
    co=co.reshape(-1,3); tm=me.copy(); tm.shape_key_clear() if hasattr(tm,'shape_key_clear') else None; fv=np.empty(len(me.loops),'i'); me.loops.foreach_get('vertex_index',fv); st=np.empty(len(me.polygons),'i'); me.polygons.foreach_get('loop_start',st); a_,b_,c_=co[fv[st]],co[fv[st+1]],co[fv[st+2]]; fn=np.cross(b_-a_,c_-a_); no=np.zeros((n,3)); [np.add.at(no,fv[st+i],fn) for i in range(3)]; no/=np.linalg.norm(no,axis=1)[:,None]+1e-12; D.meshes.remove(tm); kn,al,te,na,ti=[np.zeros(n) for _ in range(5)]; h=lambda b:np.array(B[b].head_local); t=lambda b:np.array(B[b].tail_local)
    for s,sg in(('r',1),('l',-1)):
        ax=h('middle_01_'+s)-h('hand_'+s); ax/=np.linalg.norm(ax); lat=h('index_01_'+s)-h('pinky_01_'+s); lat/=np.linalg.norm(lat); back=-np.cross(lat,ax)*sg; back/=np.linalg.norm(back)
        for f in('index','middle','ring','pinky','thumb'):
            for j in(1,2,3):
                b=f'{f}_0{j}_{s}'
                if b not in B: continue
                a=h(b); d=t(b)-a; L=np.linalg.norm(d); d/=L; r=co-a; u=r@d; q=np.linalg.norm(r-np.outer(u,d),axis=1); up=back-d*(back@d); up/=np.linalg.norm(up)
                if f=='thumb': up=-lat*.0+up*.6+lat*.8; up-=d*(up@d); up/=np.linalg.norm(up)
                top=np.clip((no@up-.1)/.6,0,1); size=.013 if j==1 else .0085; m=np.exp(-(u/size)**2)*(q<(.022 if j==1 else .016))*top; k=m>kn; kn=np.where(k,m,kn); al=np.where(k,u,al)
                if j==3:
                    side=np.cross(d,up); wide=max(np.abs((r@side)[(u>L*.3)&(u<L*1.1)&(q<.014)]).max(initial=.006),.004); e=((u-L*.80)/(L*.42))**2+((r@side)/(wide*.80))**2; na=np.maximum(na,np.clip((1-e)*4,0,1)*(q<.018)*(no@up>.35)); ti=np.maximum(ti,np.clip((u-L*.3)/(L*.6),0,1)*(q<.016))
            if f!='thumb':      # the tendon from the wrist to this knuckle
                a=h('hand_'+s)+ax*.012; c=h(f'{f}_01_{s}'); d=c-a; L=np.linalg.norm(d); d/=L; r=co-a; u=r@d; side=np.cross(d,back); te=np.maximum(te,np.exp(-((r@side)/.0032)**2)*np.clip(u/(L*.25),0,1)*np.clip((L*1.02-u)/(L*.2),0,1)*np.clip((no@back-.3)/.4,0,1)*(np.abs(r@back)<.03))
    for name,v in(('knuckle',kn),('along',al),('tendon',te),('nail',na),('tip',ti)): (me.attributes.get(name) or me.attributes.new(name,'FLOAT','POINT')).data.foreach_set('value',v.astype('f'))
    (me.attributes.get('rest') or me.attributes.new('rest','FLOAT_VECTOR','POINT')).data.foreach_set('vector',co.astype('f').ravel()); dl=(no*(te*.0011+kn*.0006-na*.0002)[:,None]).ravel()
    for k in(KB or [None]):
        q=me.vertices if k is None else k.data; z=np.empty(n*3); q.foreach_get('co',z); q.foreach_set('co',z+dl)
    me.update(); print('@ hand marks: knuckle',int((kn>.3).sum()),'tendon',int((te>.3).sum()),'nail',int((na>.3).sum()),flush=True)
def skin(m):
    k=K(m); p=k.p; v=k.at('rest',True); b=k.base(); kn,te,na,ti=k.at('knuckle'),k.at('tendon'),k.at('nail'),k.at('tip')
    hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.78; hs.inputs['Value'].default_value=.62; k.t.links.new(b,hs.inputs['Color']); c=hs.outputs[0]; blot=k.noise(v,38,5); c=k.mix(k.rng(blot,.42,.72,0,.45),c,(.90,.52,.44),'MULTIPLY'); c=k.mix(k.f('MULTIPLY',k.f('MAXIMUM',kn,k.f('MULTIPLY',ti,.8)),.55),c,(.95,.50,.42),'MULTIPLY')
    vn=k.f('SUBTRACT',1.,k.f('MULTIPLY',k.f('ABSOLUTE',k.f('SUBTRACT',k.noise(v,30,1.5,.3),.5)),16.),clamp=True); back=k.f('MULTIPLY',vn,k.f('SUBTRACT',1.,k.f('MAXIMUM',kn,ti),clamp=True)); c=k.mix(k.f('MULTIPLY',back,.22),c,(.52,.62,.66),'MULTIPLY')
    line=k.f('MULTIPLY',k.f('POWER',k.f('ABSOLUTE',k.f('SINE',k.f('ADD',k.f('MULTIPLY',k.at('along'),1900.),k.f('MULTIPLY',k.noise(v,260,5,.7),9.)))),.45),kn); c=k.mix(k.f('MULTIPLY',k.f('SUBTRACT',kn,line,clamp=True),.42),c,(.55,.34,.28),'MULTIPLY')
    dirt=k.rng(k.noise(v,24,9,.72),.50,.68,0,.55); c=k.mix(dirt,c,(.36,.31,.27),'MULTIPLY'); c=k.mix(k.f('MULTIPLY',na,.8),c,(.33,.19,.155)); rim=k.f('MULTIPLY',k.f('MULTIPLY',na,k.f('SUBTRACT',1.,na)),2.2,clamp=True); c=k.mix(k.f('MULTIPLY',rim,.55),c,(.13,.07,.055)); k.t.links.new(c,p.inputs['Base Color'])
    cr=k.rng(k.cells(v,620),0,.12); cr2=k.rng(k.cells(v,1500),0,.2); n=k.bump(k.f('ADD',k.f('MULTIPLY',cr,.7),k.f('MULTIPLY',cr2,.3)),.00022,.75); n=k.bump(line,.0006,.7,n); n=k.bump(back,.0007,.6,n); n=k.bump(rim,-.0004,.8,n); k.t.links.new(n,p.inputs['Normal'])
    r=k.f('ADD',k.rng(k.noise(v,90,4),.3,.7,.42,.62),k.f('MULTIPLY',dirt,.25)); k.t.links.new(k.f('SUBTRACT',r,k.f('MULTIPLY',na,.20)),p.inputs['Roughness']); p.inputs['Subsurface Weight'].default_value=.22; p.inputs['Subsurface Radius'].default_value=(1,.32,.16); p.inputs['Subsurface Scale'].default_value=.006; p.inputs['Specular IOR Level'].default_value=.42
def cloth(rig,what,old,ty,fps,F0=0):
    o=D.objects[old]; mats=[m for m in o.data.materials]
    with D.libraries.load(f'{ROOT}/{CD}/cloth_{what}.blend') as (f,t): t.meshes=list(f.meshes)
    me=t.meshes[0]; me.materials.clear(); [me.materials.append(m) for m in mats]; me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); o.modifiers.clear(); o.data=me; co=np.empty(len(me.vertices)*3,'f'); me.vertices.foreach_get('co',co); (me.attributes.get('rest') or me.attributes.new('rest','FLOAT_VECTOR','POINT')).data.foreach_set('vector',co)
    c=o.modifiers.new('sim','MESH_CACHE'); c.cache_format='PC2'; c.filepath=f'{ROOT}/{CD}/cloth_{what}.pc2'; c.interpolation='LINEAR'; c.frame_start=F0+1; c.frame_scale=fps/24; c.deform_mode='OVERWRITE'; so=o.modifiers.new('thick','SOLIDIFY'); so.thickness=.0022 if ty else .004; so.offset=0; s=o.modifiers.new('fine','SUBSURF'); s.levels=0; s.render_levels=1
    k=K(mats[0]); uv=k.n('ShaderNodeTexCoord').outputs['UV']; b=k.base(); v=k.at('rest',True)
    if ty:      # heavy dark denim, worn on the thighs, muddy at the knees
        hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Value'].default_value=.55; k.t.links.new(b,hs.inputs['Color']); c=k.mix(.75,hs.outputs[0],(.022,.030,.050)); fade=k.rng(k.noise(v,7,8,.7),.45,.75,0,.55); c=k.mix(fade,c,(.10,.125,.165)); mud=k.rng(k.noise(v,16,10,.75),.55,.68,0,.7); c=k.mix(mud,c,(.075,.064,.052)); w=k.n('ShaderNodeTexWave',wave_type='BANDS',bands_direction='DIAGONAL'); w.inputs['Scale'].default_value=420; k.t.links.new(v,w.inputs['Vector']); k.t.links.new(c,k.p.inputs['Base Color']); n=k.bump(w.outputs[0],.0005,.55); n=k.bump(k.noise(v,60,6),.0016,.5,n); k.t.links.new(n,k.p.inputs['Normal']); k.p.inputs['Roughness'].default_value=.86
    else:
        for x in k.t.nodes:
            if x.type=='BUMP': x.inputs['Strength'].default_value*=.4
        hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.45; hs.inputs['Value'].default_value=.42; k.t.links.new(b,hs.inputs['Color']); c=k.mix(.6,hs.outputs[0],(.040,.026,.026)); c=k.mix(k.rng(k.noise(v,14,9,.7),.5,.7,0,.5),c,(.06,.052,.045)); k.t.links.new(c,k.p.inputs['Base Color']); k.p.inputs['Roughness'].default_value=.92
    k.p.inputs['Sheen Weight'].default_value=.25; k.p.inputs['Sheen Roughness'].default_value=.5; k.p.inputs['Specular IOR Level'].default_value=.25
def shoes(m):
    k=K(m); v=k.n('ShaderNodeTexCoord').outputs['Object']; b=k.base(); hs=k.n('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.35; hs.inputs['Value'].default_value=.16; k.t.links.new(b,hs.inputs['Color']); d=k.rng(k.noise(v,30,10,.75),.48,.66,0,.65); c=k.mix(d,hs.outputs[0],(.085,.072,.060)); k.t.links.new(c,k.p.inputs['Base Color']); k.t.links.new(k.f('ADD',k.f('MULTIPLY',d,.4),.38),k.p.inputs['Roughness'])
def hands(rig,N,fps,F0=0):      # fingers that open, grip and tremble one by one, on top of the pose already there
    act=rig.animation_data.action; FR=np.arange(F0+1,N+1); n0=len(FR); T=(FR-1)/fps; B=rig.data.bones; cnt=0
    P=np.interp(T,[0,4.4,4.75,5.6,6.6,7.6,8.6,9.5,9.75,10.6,12,13.2,15.8,16.6,18,21,24,28],[.1,.1,-.75,.55,-.2,.6,-.3,-.7,.75,.25,.05,.6,.35,.75,.35,.1,-.25,.1])      # -1 fingers thrown wide, +1 clenched
    for s,sg in(('r',1),('l',-1)):
        lat=(B['index_01_'+s].head_local-B['pinky_01_'+s].head_local).normalized(); ax=(B['middle_01_'+s].head_local-B['hand_'+s].head_local).normalized(); pn=lat.cross(ax)*sg
        for i,f in enumerate(('index','middle','ring','pinky','thumb')):
            for j in(1,2,3):
                b=f'{f}_0{j}_{s}'
                if b not in B: continue
                ph=i*1.7+j*.4+(0 if s=='r' else 2.3); lag=np.interp(T-.035*i-(0 if s=='r' else .12),T,P); wob=np.sin(T*2.3+ph)*3.5+np.sin(T*5.1+ph*2)*1.6+np.sin(T*47+ph*3)*.7*np.interp(T,[0,9.6,9.9,14,17],[.2,.2,1,1,.4]); deg=(lag*np.array([0,17,24,15])[j]+wob*(.6 if j==1 else 1)+(i-1.5)*2.5*(j>1))*(-.12 if f=='thumb' else 1); spread=(i-1.6)*3.2*np.clip(.35-lag,0,1.2) if j==1 and f!='thumb' else 0*T
                M=B[b].matrix_local.to_3x3().inverted(); a1=(M@lat).normalized(); a2=(M@pn).normalized(); fc=[act.fcurve_ensure_for_datablock(rig,f'pose.bones["{b}"].rotation_quaternion',index=q) for q in range(4)]; V=np.array([[c.evaluate(x) for c in fc] for x in FR]); V[np.linalg.norm(V,axis=1)<.5]=(1,0,0,0)
                for q in range(n0): V[q]=Quaternion(V[q])@Quaternion(a1,math.radians(-sg*float(deg[q])*HS))@Quaternion(a2,math.radians(sg*float(spread[q])))
                for x in range(1,n0):
                    if V[x]@V[x-1]<0: V[x]*=-1
                for q,c in enumerate(fc):
                    c.keyframe_points.clear(); c.keyframe_points.add(n0); z=np.empty(n0*2,'f'); z[::2]=FR; z[1::2]=V[:,q]; c.keyframe_points.foreach_set('co',z); c.keyframe_points.foreach_set('interpolation',np.ones(n0,'i')); c.update()
                cnt+=1
    print('@ finger bones animated',cnt,flush=True)
CD=os.environ.get('CLOTHS','real')
HS=1.      # flipped if a finger closes the wrong way
def apply(N=660,fps=24,cloths=True,F0=0):
    rig=D.objects['you']; body=D.objects['you.body']; hand_marks(body.data,rig); skin(body.data.materials[0]); [setattr(m,'render_levels',1) for m in body.modifiers if m.type=='SUBSURF']; subs=[m for m in body.modifiers if m.type=='SUBSURF']; subs[0].render_levels=2; shoes(D.objects['you.shoes01'].data.materials[0]); hands(rig,N,fps,F0)
    if cloths: cloth(rig,'pants','you.toigo_wool_pants',True,fps,F0); cloth(rig,'sweater','you.toigo_fisherman_sweater',False,fps,F0)
if __name__=='__main__':      # -b real/take.blend -P scripts/realbody.py : dress the finished take
    import sys; S=bpy.context.scene; apply(int(S['N']),S.render.fps,True,int(S.get('F0',0))); bpy.ops.wm.save_mainfile(compress=False); print('@ dressed',flush=True)
