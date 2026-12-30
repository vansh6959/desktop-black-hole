# One picture per downloaded model, straight on and from a corner, with its real size printed.
import sys,os,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; D=bpy.data; from mathutils import Vector
fs=sys.argv[sys.argv.index('--')+1:]; S=bpy.context.scene
for f in fs:
    [D.objects.remove(o) for o in list(D.objects)]; bpy.ops.import_scene.gltf(filepath=f); bpy.context.view_layer.update(); n=os.path.basename(f)[:-4]; M=[o for o in D.objects if o.type=='MESH']
    P=[o.matrix_world@Vector(c) for o in M for c in o.bound_box]; lo=Vector([min(p[i] for p in P) for i in range(3)]); hi=Vector([max(p[i] for p in P) for i in range(3)]); d=hi-lo; c=(lo+hi)/2; r=d.length
    im={i.image for o in M for s in o.material_slots if s.material and s.material.node_tree for i in s.material.node_tree.nodes if i.type=='TEX_IMAGE' and i.image}
    print('@',n,'size',[round(v,2) for v in d],'min',[round(v,2) for v in lo],'parts',len(M),'faces',sum(len(o.data.polygons) for o in M),'mats',len({s.material for o in M for s in o.material_slots}),'tex',sorted({i.size[0] for i in im},reverse=True)[:4],len(im),flush=True)
    gpu(24,640,480,.08); sky(math.radians(200),1)
    for k,(x,y,z) in enumerate([(0,-1,.05),(1,-1,.25),(-1,1,.25)]):
        v=Vector((x,y,z)).normalized(); o=cam(tuple(c+v*r*1.25),tuple(c),42); o.data.clip_end=r*9; o.data.clip_start=r/500; shoot(f'{ROOT}/look/models/{n[:22]}_{k}.jpg'); D.objects.remove(o)
