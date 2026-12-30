# The last second: the pieces of the desktop fly back in and seal. Transparent pictures, laid over the end of the journey.
import sys,os; import bpy; [bpy.data.objects.remove(o) for o in list(bpy.data.objects)]; c=bpy.data.collections.new('city'); bpy.context.scene.collection.children.link(c)
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import opening; from opening import *
m=sys.argv[sys.argv.index('--')+1:]; opening.S=S; desktop(); O=[o for o in D.objects if 'shard' in o]; d=np.array([list(o['shard']) for o in O]); g=np.random.default_rng(6); rn=g.random((len(d),6))
w=int(m[1]); r=S.render; r.engine='CYCLES'; r.resolution_x,r.resolution_y=w,w*9//16//2*2; r.film_transparent=True; r.image_settings.file_format='PNG'; r.image_settings.color_mode='RGBA'; S.cycles.samples=int(m[2]); S.cycles.use_denoising=True; S.view_settings.view_transform='Standard'
pf=bpy.context.preferences.addons['cycles'].preferences; pf.compute_device_type='OPTIX'; pf.get_devices(); [setattr(x,'use',x.type=='OPTIX') for x in pf.devices]; S.cycles.device='GPU'
for n in D.materials['screen'].node_tree.nodes:
    if n.type=='EMISSION': n.inputs[1].default_value=1.
    if n.type=='MIX_SHADER': n.inputs[0].default_value=0.
wd=S.world or D.worlds.new('w'); S.world=wd; wd.use_nodes=True; [setattr(n.inputs[0],'default_value',(.35,.4,.5,1)) for n in wd.node_tree.nodes if n.type=='BACKGROUND']
cam=D.objects.new('cam',D.cameras.new('cam')); S.collection.objects.link(cam); S.camera=cam; cam.data.lens=LENS; cam.data.sensor_width=36; cam.data.clip_start=.02; r.use_motion_blur=True; r.motion_blur_shutter=.45
def put(f,k):
    r_=rn; r0=d[:,2]; c1=ss((f+2.75-r0*.10)/.10); c2=ss((f+1.95-r0*.08)/.10); a=np.maximum(0,f-(-1.42+r0*.28+r_[:,0]*.10)); v=1/(.35+r0); gap=.004*c1*(r_[:,1]-.3)+.016*c2*(r_[:,2]-.25)
    x=d[:,0]*(1+.004*c1+.012*c2)+(d[:,0]-.18)*a*(1.1+1.3*r_[:,3])*v+(r_[:,4]-.5)*a*.5; y=d[:,1]*(1+.004*c1+.012*c2)+(d[:,1]-.06)*a*(1.1+1.3*r_[:,5])*v; z=-1+gap+a*(.25+1.7*r_[:,1])*v+.55*a*a; x=np.where(z>-.35,x+np.sign(x)*(z+.35)*1.6,x)
    for i,o in enumerate(O): b=a[i]+.4*(.010*c1[i]+.03*c2[i]); o.location=(x[i],y[i],z[i]); o.rotation_euler=((r_[i,3]-.5)*9*b,(r_[i,4]-.5)*9*b,(r_[i,5]-.5)*5*a[i]); o.keyframe_insert('location',frame=k); o.keyframe_insert('rotation_euler',frame=k)
def when(k): u=(k-1752)/(1802-1752); return -.15-1.35*u**.75 if u<=1 else -1.5-1.6*min(1,(k-1802)/14)      # blown apart -> together at 1802 -> cracks gone at 1816
out=os.path.join(ROOT,m[0]); os.makedirs(out,exist_ok=True)
for x in m[3:]:
    q=[int(v) for v in x.split(':')]
    for k in (q if len(q)==1 else range(*q)):
        p=f'{out}/{k:04d}.png'
        if os.path.exists(p): continue
        [o.animation_data_clear() for o in O]; [put(when(max(1752,k+j)),2+j) for j in(-1,0,1)]; S.frame_set(2); r.filepath=p; bpy.ops.render.render(write_still=True); print('@',k,flush=True)
