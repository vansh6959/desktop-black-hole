import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; D=bpy.data; import body; from mathutils import Vector,Matrix; import math
[D.objects.remove(o) for o in list(D.objects)]; m,rig=body.build(); P=body.Pose(rig)
print('@ bones',[b.name for b in rig.pose.bones if any(k in b.name for k in('arm','hand','index','thumb','head','neck','thigh'))]); hd=rig.pose.bones['head']; print('@ head',[round(v,2) for v in hd.head],[round(v,2) for v in hd.tail],'rig scale',rig.scale[:],'parts',[(o.name,len(o.data.polygons)) for o in rig.children_recursive if o.type=='MESH'])
gpu(40,960,540,.05); sky(math.radians(200),1); bpy.context.scene.view_settings.exposure=.2
fl=D.meshes.new('f'); fl.from_pydata([(-20,-20,0),(20,-20,0),(20,20,0),(-20,20,0)],[],[(0,1,2,3)]); mt=D.materials.new('g'); mt.use_nodes=True; mt.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(.1,.1,.11,1); fl.materials.append(mt); bpy.context.scene.collection.objects.link(D.objects.new('f',fl))
def arms(up,fo,ha,c):
    for s,x in(('l',1),('r',-1)):
        f=lambda v:(v[0]*x,v[1],v[2]); P.aim('upperarm_'+s,f(up)); P.aim('lowerarm_'+s,f(fo)); P.aim('hand_'+s,f(ha)); P.curl(s,c)
for i,(up,fo,ha,c,look) in enumerate([((.35,-.8,-.45),(-.12,-1,.12),(-.05,-1,.45),18,(0,-1,-.28)),((.5,-.7,-.1),(.15,-1,.35),(.1,-.8,.9),6,(0,-1,.05)),((.3,-.3,-.9),(.05,-1,-.2),(0,-1,-.3),45,(0,-.55,-.85))]):
    P.reset(); arms(up,fo,ha,c); e=rig.matrix_world@Vector((0,hd.head.y-.11,hd.head.z+.085)); cam(tuple(e),tuple(e+Vector(look)),19); bpy.context.scene.camera.data.clip_start=.13; shoot(ROOT+f'/look/body/{i}.png')
cam((1.5,-2.2,1.6),(0,-.2,1.2),35); shoot(ROOT+'/look/body/3.png')
