# Real cloth for your trousers and jumper: simulated on the moving body, in body space, and stored as vertex caches (real/cloth_*.pc2). Run on real/bodyscene.blend: -- pants|sweater [last frame]
import bpy,sys,os,struct,time; import numpy as np; from mathutils import Vector
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); D=bpy.data; S=bpy.context.scene; ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT=os.environ.get('OUT','real'); A=sys.argv[sys.argv.index('--')+1:]; what=A[0]; rig=D.objects['you']; N=int(A[1]) if len(A)>1 else int(S.get('N',660)); F1=int(S.get('F0',0))+1; S.render.use_simplify=False
RW={}
for f in range(F1,N+1): S.frame_set(f); RW[f]=rig.matrix_world.to_3x3().inverted()@Vector((0,0,-9.81))
act=rig.animation_data.action
import bpy_extras
bag=act.layers[0].strips[0].channelbags[0] if hasattr(act,'layers') and act.layers else act
for fc in [c for c in bag.fcurves if c.data_path in('location','rotation_quaternion','rotation_euler','scale')]: bag.fcurves.remove(fc)
rig.location=(0,0,0); rig.rotation_mode='QUATERNION'; rig.rotation_quaternion=(1,0,0,0); rig.scale=(1,1,1); S.use_gravity=True
for f in range(F1,N+1): S.gravity=RW[f]; S.keyframe_insert('gravity',frame=f)
S.frame_set(F1); body=D.objects['you.body']; [body.modifiers.remove(m) for m in list(body.modifiers) if m.type=='SUBSURF' or m.name=='nohead']; cm=body.modifiers.new('hit','COLLISION'); body.collision.thickness_outer=.004; body.collision.thickness_inner=.02; body.collision.cloth_friction=12; body.collision.damping=.3
o=D.objects['you.toigo_wool_pants' if what=='pants' else 'you.toigo_fisherman_sweater']; [o.modifiers.remove(m) for m in list(o.modifiers) if m.type!='ARMATURE']; bpy.context.view_layer.objects.active=o; me=o.data; co=np.array([v.co for v in me.vertices]); B=rig.data.bones; J=lambda n:np.array(rig.matrix_world@B[n].head_local); T=lambda n:np.array(B[n].tail_local)
if what=='pants':
    top=J('thigh_l')[2]; hem=co[:,2].min(); w=np.clip((co[:,2]-(top-.02))/.05,0,1); w=np.maximum(w,.92*np.clip(1-(co[:,2]-hem-.015)/.05,0,1)); w=np.maximum(w,.035); grow=.014; shrink=-.05      # held at the waist and at the cuffs, loose in between
else:
    sh=abs(J('upperarm_l')[0]); wr=abs(J('hand_l')[0]); x=np.abs(co[:,0]); w=np.clip(1-(x-(sh+.02))/.07,0,1); near=np.array([min(np.linalg.norm(p-J('hand_l')),np.linalg.norm(p-J('hand_r'))) for p in co]); w=np.maximum(w,.8*np.clip(1-(near-.02)/.05,0,1)); w=np.maximum(w,.01); grow=.010; shrink=-.06
g=o.vertex_groups.new(name='hold'); [g.add([i],float(v),'REPLACE') for i,v in enumerate(w)]; g2=o.vertex_groups.new(name='loose'); [g2.add([i],float(1-min(1,v*(1 if v>.5 else 0)))*1.0,'REPLACE') for i,v in enumerate(w)]
s=o.modifiers.new('fine','SUBSURF'); s.levels=s.render_levels=int(os.environ.get('LEVEL',2 if what=='pants' else 1)); d=o.modifiers.new('loose','DISPLACE'); d.strength=grow; d.mid_level=0; d.vertex_group='loose'
c=o.modifiers.new('cloth','CLOTH'); q=c.settings; q.quality=9; q.mass=.32 if what=='pants' else .28; q.vertex_group_mass='hold'; q.pin_stiffness=1.2; q.tension_stiffness=q.compression_stiffness=22; q.shear_stiffness=8; q.bending_stiffness=.35 if what=='pants' else .8; q.tension_damping=q.compression_damping=9; q.shear_damping=8; q.bending_damping=.6; q.air_damping=1.2; q.shrink_min=shrink; k=c.collision_settings; k.use_collision=True; k.distance_min=.004; k.collision_quality=3; k.use_self_collision=False; c.point_cache.frame_start=F1; c.point_cache.frame_end=N
t0=time.time(); fr=[]; dg=bpy.context.evaluated_depsgraph_get()
for f in range(F1,N+1):
    S.frame_set(f); e=o.evaluated_get(dg); m=e.to_mesh(); v=np.empty(len(m.vertices)*3,'f'); m.vertices.foreach_get('co',v); e.to_mesh_clear(); fr.append(v)
    if f in(F1,F1+10) or f%100==0: print('@',what,f,round(time.time()-t0),'s, verts',len(v)//3,'moved',round(float(np.abs(v-fr[0]).max()),2),flush=True)
F=np.array(fr); j=np.linalg.norm((F[1:]-F[:-1]).reshape(len(F)-1,-1,3),axis=2).max(1); print('@ biggest step per frame (m)',[(round(float(j[i]),2),int(i)+2) for i in np.argsort(-j)[:6]],'bad numbers',int(np.isnan(F).sum()),flush=True)
F2=F.copy(); F2[1:-1]=F[1:-1]*.5+(F[2:]+F[:-2])*.25      # takes the simulator's tremble out
with open(f'{ROOT}/{OUT}/cloth_{what}.pc2','wb') as h: h.write(struct.pack('<12siiffi',b'POINTCACHE2\0',1,F2.shape[1]//3,1.,1.,len(F2))); h.write(F2.astype('<f4').tobytes())
S.frame_set(F1); m=D.meshes.new_from_object(o.evaluated_get(dg),depsgraph=dg); m.name='cloth '+what; m.use_fake_user=True; D.libraries.write(f'{ROOT}/{OUT}/cloth_{what}.blend',{m},fake_user=True); print('@ saved',what,round(time.time()-t0),'s',flush=True)
