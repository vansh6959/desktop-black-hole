import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; from mathutils import Vector
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bpy.ops.wm.open_mainfile(filepath=R+'/ph/modular_urban_apartments_facade/modular_urban_apartments_facade.blend',use_scripts=False)
from base import *
for c in bpy.data.collections:
    for o in c.objects:
        if c.name in('walls','doors') or o.type!='MESH': continue
        b=[o.matrix_world@Vector(v) for v in o.bound_box]; print('@',c.name,o.name,[round(min(v[i] for v in b),2) for i in range(3)],[round(max(v[i] for v in b),2) for i in range(3)])
gpu(48,1920,900,0.05); sky(0.5); cam((1,-34,9),(1,0,7.5),24); shoot(R+'/look/kit.png')
bpy.context.scene.camera.location=(12,-7,7); bpy.context.scene.camera.rotation_euler=(Vector((10,0,8))-Vector((12,-7,7))).to_track_quat('-Z','Y').to_euler(); shoot(R+'/look/kit2.png')
