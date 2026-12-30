# The new vehicles and the crowd, shared by every shot.
import bpy,os,math; import numpy as np; from mathutils import Matrix,Vector; from base import ROOT
D=bpy.data; NAMES=('ana','ben','chi','dev','eli','fay','gus','hal','ivy','jin'); PH_N=16
CITYCARS=['taxi','cab80','taxi','cab80','taxi','SUV','SUV','Sedan','Sedan','Wagon','Hatchback','minivan','Pickup','police_sedan','Coupe','Compact','Offroad']; BIG=['citybus','fire_truck','garbage_truck','ambulance','postvan','school_bus','rdservtruck','towtruck']
def small(before,px=1024):
    for i in D.images:
        if i in before or max(i.size)<=px or i.source!='FILE': continue
        w,h=i.size; i.scale(px*w//max(w,h),px*h//max(w,h)); i.pack()
def vehicles():
    old=set(D.images); om=set(D.materials)
    with D.libraries.load(ROOT+'/cars/cars.blend') as (f,t): t.meshes=[n for n in f.meshes if n.startswith('veh ')]
    V={m.name[4:]:m for m in t.meshes}
    for m in set(D.materials)-om:      # city colours, not toy colours
        if not m.name.startswith('Body') or not m.use_nodes: continue
        n=m.node_tree; b=next((x for x in n.nodes if x.type=='BSDF_PRINCIPLED'),None); L=b.inputs['Base Color'].links if b else None
        if L: s=L[0].from_socket; h=n.nodes.new('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value=.42; h.inputs['Value'].default_value=.62; n.links.new(s,h.inputs['Color']); n.links.new(h.outputs[0],b.inputs['Base Color']); b.inputs['Coat Weight'].default_value=.8
    return V
def dye(m,hue,sat,val):
    b=next((x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED'),None); L=b.inputs['Base Color'].links if b else None
    if L: s=L[0].from_socket; h=m.node_tree.nodes.new('ShaderNodeHueSaturation'); h.inputs['Hue'].default_value,h.inputs['Saturation'].default_value,h.inputs['Value'].default_value=hue,sat,val; m.node_tree.links.new(s,h.inputs['Color']); m.node_tree.links.new(h.outputs[0],b.inputs['Base Color'])
class Crowd:
    def __init__(s,names=NAMES,kinds=('run','fall')):
        old=set(D.images)
        have=[]
        for lib,ks in(('crowd2',[k for k in kinds if k=='run']),('crowd',[k for k in kinds if k!='run'])):
            if not ks: continue
            with D.libraries.load(f'{ROOT}/people/{lib}.blend') as (f,t): t.meshes=[n for n in f.meshes if n.split()[0] in names and n.split()[1] in ks]
            have+=t.meshes
        s.m={}; [s.m.setdefault((a.name.split()[0],a.name.split()[1]),{}).__setitem__(int(a.name.split()[2][:2]),a) for a in have]; [dye(m,*c) for m in D.materials for k,c in (('toigo_female_suit_2',(.60,.55,.42)),('male_worksuit01',(.52,.6,.5))) if k in m.name]; s.who=[]; s.r=np.random.default_rng(12)
    def add(s,loop,M,col,**kw):
        n=NAMES[int(s.r.integers(len(NAMES)))]; o=D.objects.new('person '+n,s.m[n,loop][0]); col.objects.link(o); o.matrix_world=M; s.who.append((o,n,loop,s.r.random(),(1.45 if loop=='run' else .6)*(.88+.24*s.r.random())))
        for a,v in kw.items(): o[a]=v
        return o
    def step(s,t):
        for o,n,k,p,f in s.who: o.data=s.m[n,k][int(((t*f+p)%1)*PH_N)%PH_N]
def facing(at,fwd,up): f=Vector(fwd).normalized(); u=Vector(up).normalized(); y=-f; x=y.cross(u); return Matrix(((x.x,y.x,u.x,at[0]),(x.y,y.y,u.y,at[1]),(x.z,y.z,u.z,at[2]),(0,0,0,1)))
