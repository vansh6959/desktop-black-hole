import bpy,os,math,sys
from mathutils import Vector,Matrix
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
def gpu(samples=64,w=1920,h=1080,noise=0.02):
    p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='OPTIX'; p.get_devices()
    for d in p.devices: d.use=d.type=='OPTIX'
    s=bpy.context.scene; s.render.engine='CYCLES'; c=s.cycles; c.device='GPU'; c.samples=samples; c.use_adaptive_sampling=True; c.adaptive_threshold=noise; c.use_denoising=True; c.denoiser='OPTIX'
    c.max_bounces=6; c.diffuse_bounces=3; c.glossy_bounces=4; c.transmission_bounces=4; c.transparent_max_bounces=8; c.caustics_reflective=c.caustics_refractive=False; c.sample_clamp_indirect=6
    s.render.resolution_x,s.render.resolution_y=w,h; s.render.resolution_percentage=100; s.render.use_persistent_data=True; s.view_settings.view_transform='AgX'; return s
def sky(rot=0,strength=1,name='kloofendal_48d_partly_cloudy_puresky'):
    w=bpy.data.worlds.new('sky'); bpy.context.scene.world=w; w.use_nodes=True; n=w.node_tree; bg=n.nodes['Background']; e=n.nodes.new('ShaderNodeTexEnvironment'); d=os.path.join(ROOT,'ph',name); e.image=bpy.data.images.load(os.path.join(d,[f for f in os.listdir(d) if f.startswith(name)][0])); m=n.nodes.new('ShaderNodeMapping'); t=n.nodes.new('ShaderNodeTexCoord'); m.inputs['Rotation'].default_value[2]=rot; n.links.new(t.outputs['Generated'],m.inputs[0]); n.links.new(m.outputs[0],e.inputs[0]); n.links.new(e.outputs[0],bg.inputs[0]); bg.inputs[1].default_value=strength; return w
def cam(at,to,lens=24,roll=0):
    c=bpy.data.cameras.new('cam'); o=bpy.data.objects.new('cam',c); bpy.context.scene.collection.objects.link(o); bpy.context.scene.camera=o; c.lens=lens; o.location=at; o.rotation_euler=((Vector(to)-Vector(at)).to_track_quat('-Z','Y').to_matrix()@Matrix.Rotation(roll,3,'Z')).to_euler(); return o
def shoot(path): bpy.context.scene.render.filepath=path; bpy.ops.render.render(write_still=True)
