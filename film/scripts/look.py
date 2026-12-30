import bpy,sys,os
from mathutils import Vector
for p in sys.argv[sys.argv.index('--')+1:]:
    bpy.ops.wm.open_mainfile(filepath=p,use_scripts=False); print('\n@@',os.path.basename(p),'collections',[c.name for c in bpy.data.collections][:12])
    for o in list(bpy.context.scene.objects)[:70]:
        if o.type=='MESH':
            b=[o.matrix_world@Vector(c) for c in o.bound_box]; lo=[min(v[i] for v in b) for i in range(3)]; hi=[max(v[i] for v in b) for i in range(3)]
            print('@',o.name,len(o.data.polygons),'lo',[round(x,2) for x in lo],'hi',[round(x,2) for x in hi],[m.name for m in o.data.materials if m][:4])
