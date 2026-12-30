# Every vehicle from the three packs as one clean mesh, nose along +X, wheels on the ground.
import sys,os,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; import numpy as np; from mathutils import Vector,Matrix; from base import *
D=bpy.data; bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.preferences.addon_enable(module='cycles'); S=bpy.context.scene; out={}
FLIP=set((sys.argv[sys.argv.index('--')+1:] or [''])[0].split(','))
for f in ('generic_passenger_car_pack','generic_civil_service_vehicles_pack','taxi_nyc_1980'):
    old=set(D.objects); bpy.ops.import_scene.gltf(filepath=f'{ROOT}/cars/{f}.glb'); bpy.context.view_layer.update(); M=[o for o in D.objects if o not in old and o.type=='MESH']; G={}
    def mid(o): b=[o.matrix_world@Vector(c) for c in o.bound_box]; return sum(b,Vector())/8
    if f.startswith('taxi'): G['cab80']=M
    else:
        W=[]
        for o in M:
            n=o.name
            if n.startswith('Cylinder'): continue
            if n.startswith('Wheel'): W.append(o); continue
            k=(o.parent.name if 'Object_' not in o.parent.name else o.parent.parent.name).replace(' Body','').replace(' body',''); G.setdefault(k,[]).append(o)
        C={k:mid(max(v,key=lambda o:len(o.data.polygons))) for k,v in G.items()}
        for o in W: c=mid(o); G[min(C,key=lambda k:(C[k]-c).length)].append(o)
    for k,L in G.items():
        ob=[]
        for o in L: me=o.data.copy(); me.transform(o.matrix_world); t=D.objects.new('t',me); S.collection.objects.link(t); ob.append(t)
        with bpy.context.temp_override(active_object=ob[0],object=ob[0],selected_objects=ob,selected_editable_objects=ob): bpy.ops.object.join()
        me=ob[0].data; D.objects.remove(ob[0]); v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); v=v.reshape(-1,3); p=v[:,:2]-v[:,:2].mean(0); w,e=np.linalg.eigh(p.T@p); a=math.atan2(e[1,1],e[0,1])+(math.pi if k in FLIP else 0); me.transform(Matrix.Rotation(-a,4,'Z')); me.vertices.foreach_get('co',v.reshape(-1)) ; v=np.empty(len(me.vertices)*3); me.vertices.foreach_get('co',v); v=v.reshape(-1,3); c=(v.max(0)+v.min(0))/2; me.transform(Matrix.Translation((-c[0],-c[1],-v[:,2].min()))); me.name='veh '+k; me.use_fake_user=True; out[k]=me; print('@',k,np.round(v.max(0)-v.min(0),2),len(me.polygons))
    [D.objects.remove(o) for o in list(D.objects)]
for i in D.images:
    if max(i.size)>1024: i.scale(1024,1024*i.size[1]//i.size[0]); i.pack()
[D.meshes.remove(m) for m in list(D.meshes) if not m.name.startswith('veh ')]
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/cars/cars.blend',compress=True)
gpu(24,1600,1000,.1); sky(2,1); S.view_settings.exposure=.2
for i,(k,me) in enumerate(out.items()):
    o=D.objects.new(k,me); S.collection.objects.link(o); x,y=(i%5-2)*9.5,-(i//5)*7.5; o.location=(x,y,0); t=D.curves.new(k,'FONT'); t.body=k+' >'; t.size=1.3; q=D.objects.new(k,t); S.collection.objects.link(q); q.location=(x-3,y-3.4,.05)
cam((0,-46,32),(0,-15.5,0),33); None
