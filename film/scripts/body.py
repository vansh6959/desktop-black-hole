# Your own body, seen from your own eyes. Builds one detailed person and gives aim()/curl() so arms, legs and fingers can be posed by direction.
import sys,os,math,importlib; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; from mathutils import Matrix,Vector,Quaternion
D=bpy.data
def build():
    src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'people.py')).read()
    a=src.index('data=os.path.join'); b=src.index('def pose(rig,A)'); HS=importlib.import_module('bl_ext.user_default.mpfb.services.humanservice').HumanService
    g=dict(os=os,HS=HS); exec(src[a:b],g)
    w=('you',1,.42,.58,.5,.53,(.3,.3,.4),'young_asian_male','short04',['toigo_fisherman_sweater','toigo_wool_pants','shoes01'])
    m=g['make'](w); rig=m.parent
    for o in [m]+list(rig.children_recursive):
        if o.type!='MESH': continue
        for p in o.data.polygons: p.use_smooth=True
        s=o.modifiers.new('fine','SUBSURF'); s.levels=1; s.render_levels=2
    for pb in rig.pose.bones: pb.rotation_mode='QUATERNION'
    return m,rig
class Pose:
    """Directions are in body space: +y is behind you, -y in front, +z up, +x your left."""
    def __init__(s,rig): s.r=rig; s.b=rig.pose.bones
    def reset(s):
        for p in s.b: p.rotation_quaternion=(1,0,0,0); p.location=(0,0,0)
        bpy.context.view_layer.update()
    def turn(s,n,q):
        p=s.b[n]; M=p.matrix.copy(); h=M.translation.copy(); p.matrix=Matrix.Translation(h)@q.to_matrix().to_4x4()@Matrix.Translation(-h)@M; bpy.context.view_layer.update()
    def aim(s,n,d,twist=0):
        p=s.b[n]; c=(p.tail-p.head).normalized(); d=Vector(d).normalized(); s.turn(n,Quaternion(d,math.radians(twist))@c.rotation_difference(d))
    def curl(s,side,deg,spread=0,thumb=None):
        lat=(s.b['index_01_'+side].head-s.b['pinky_01_'+side].head).normalized(); sg=1 if side=='l' else -1
        for i,f in enumerate(('index','middle','ring','pinky')):
            for k,m in((1,.7),(2,1),(3,.75)):
                n=f'{f}_0{k}_{side}'
                if n in s.b: s.turn(n,Quaternion(lat,math.radians(-sg*deg*m*(1+.12*i))))
        for k in(2,3):
            n=f'thumb_0{k}_{side}'
            if n in s.b: s.turn(n,Quaternion(lat,math.radians(-sg*(deg*.5 if thumb is None else thumb))))
