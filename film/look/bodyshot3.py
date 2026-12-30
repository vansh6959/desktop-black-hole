# close-ups of your hands and legs alone: -- outprefix [frames]
import bpy,sys,os,time; sys.path.insert(0,'scripts'); from base import *; from mathutils import Vector
A=sys.argv[sys.argv.index('--')+1:]; S=gpu(48,1280,720,.04); S.render.image_settings.file_format='PNG'; S.render.use_motion_blur=False; S.camera.data.dof.use_dof=False
import realbody; realbody.apply(cloths=False); realbody.cloth(bpy.data.objects["you"],"sweater","you.toigo_fisherman_sweater",False,24)
for nm,f,e,c in(('key',(.80,-.10,.60),3.2,(1,.86,.68)),('sky',(-.4,.1,.7),1.0,(.74,.88,1))):
    l=bpy.data.lights.new(nm,'SUN'); l.energy=e; l.color=c; l.angle=.03 if nm=='key' else 2; o=bpy.data.objects.new(nm,l); S.collection.objects.link(o); o.rotation_euler=Vector(f).to_track_quat('Z','Y').to_euler()
S.view_settings.exposure=-.2
for f in [int(x) for x in (A[1] if len(A)>1 else '150,205,392,600').split(',')]: t=time.time(); S.frame_set(f); shoot(ROOT+f'/{A[0]}{f}.png'); print('@',f,round(time.time()-t,1),flush=True)
