import bpy,sys; sys.path.insert(0,'scripts')
D=bpy.data; S=bpy.context.scene; rig=next(o for o in D.objects if o.type=='ARMATURE' and 'you' in o.name); keep={rig,S.camera,*rig.children_recursive}|{o for o in D.objects if o.name=='slab'}
print('@ rig',rig.name,[o.name for o in rig.children_recursive],[(m.type,m.name) for o in rig.children_recursive if 'body' in o.name for m in o.modifiers])
[D.objects.remove(o) for o in list(D.objects) if o not in keep]
for c in list(D.collections):
    if not c.all_objects: D.collections.remove(c)
bpy.ops.outliner.orphans_purge(do_recursive=True); bpy.ops.wm.save_as_mainfile(filepath=bpy.path.abspath('//bodyscene.blend'),compress=False,copy=True); print('@ saved',len(D.objects))
