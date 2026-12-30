import bpy,sys; from mathutils import Vector
for f in sys.argv[sys.argv.index('--')+1:]:
    bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=f); bpy.context.view_layer.update(); print('##',f)
    M=[o for o in bpy.data.objects if o.type=='MESH']; print(len(M),'meshes',[(i.name,i.size[0]) for i in bpy.data.images][:14])
    for o in M[:70]: b=[o.matrix_world@Vector(c) for c in o.bound_box]; lo=[round(min(c[i] for c in b),2) for i in range(3)]; hi=[round(max(c[i] for c in b),2) for i in range(3)]; p=o.parent; pp=p.parent if p else None; print(o.name[:28],'|',p and p.name[:22],'|',pp and pp.name[:18],'|',lo,hi,len(o.data.polygons),[m and m.name[:14] for m in o.data.materials])
