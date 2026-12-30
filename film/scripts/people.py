# A crowd of different people, each baked into a loop of running and a loop of falling. Run with BLENDER_USER_RESOURCES=people/blender-user
import sys,os,math,random,importlib,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; from mathutils import Matrix,Vector,Quaternion; from base import *
HS=importlib.import_module('bl_ext.user_default.mpfb.services.humanservice').HumanService; D=bpy.data
[D.objects.remove(o) for o in list(D.objects)]; S=bpy.context.scene; COL=S.collection
N=16
#   name gender age  muscle weight height  race(african,asian,caucasian) skin hair eyebrows clothes
W=[('ana',0,.45,.5,.5,.45,(0,0,1),'young_caucasian_female','ponytail01',['toigo_female_suit','shoes04']),
('ben',1,.55,.6,.6,.54,(0,0,1),'middleage_caucasian_male','short02',['toigo_male_suit_3','shoes02']),
('chi',0,.42,.5,.45,.47,(0,1,0),'young_asian_female','bob01',['toigo_female_suit_2','shoes05']),
('dev',1,.45,.6,.5,.52,(.3,.3,.4),'young_asian_male','short04',['male_casualsuit03','shoes01']),
('eli',1,.5,.7,.55,.55,(1,0,0),'young_african_male','afro01',['male_casualsuit06','shoes03']),
('fay',0,.5,.5,.6,.5,(1,0,0),'middleage_african_female','braid01',['toigo_female_double-breasted_suit','shoes04']),
('gus',1,.75,.45,.75,.5,(0,0,1),'old_caucasian_male','short03',['toigo_fisherman_sweater','toigo_wool_pants','shoes02']),
('hal',1,.55,.65,.65,.53,(0,0,1),'middleage_caucasian_male','short01',['male_worksuit01','culturalibre_male_boots']),
('ivy',0,.45,.55,.45,.5,(0,0,1),'young_caucasian_female2','long01',['toigo_basic_tucked_t-shirt','cortu_cargo_pants','shoes04']),
('jin',1,.42,.55,.5,.5,(0,1,0),'young_asian_male','short02',['toigo_male_suit_tie_and_jacket','shoes01'])]
data=os.path.join(os.environ['BLENDER_USER_RESOURCES'],'extensions/.user/user_default/mpfb/data'); byname={}
for r,_,F in os.walk(data):
    for f in F:
        if f.endswith(('.mhclo','.mhmat')): byname.setdefault(f,os.path.relpath(os.path.join(r,f),data).replace('\\','/'))
def rel(f): p=byname[f].split('/'); return '/'.join(p[1:])
def make(w):
    n,g,age,mu,we,he,(af,asi,ca),skin,hair,cl=w; H=HS._create_default_human_info_dict(); H['name']=n; H['phenotype'].update(gender=g,age=age,muscle=mu,weight=we,height=he,proportions=.6); H['phenotype']['race']=dict(african=af,asian=asi,caucasian=ca); H['rig']='game_engine'; H['eyes']='low-poly/low-poly.mhclo'; H['eyebrows']=rel('eyebrow00%d.mhclo'%(1+len(n+skin)%9)); H['eyelashes']=rel('eyelashes01.mhclo'); H['hair']=rel(hair+'.mhclo'); H['clothes']=[rel(c+'.mhclo') for c in cl]; H['skin_mhmat']=rel(skin+'.mhmat'); H['skin_material_type']='MAKESKIN'
    s=HS.get_default_deserialization_settings(); s.update(subdiv_levels=0,scale=.1,mask_helpers=True,feet_on_ground=True,load_clothes=True); b=HS.deserialize_from_dict(H,s); return b
def pose(rig,A):
    for pb in rig.pose.bones: pb.rotation_mode='QUATERNION'; pb.rotation_quaternion=(1,0,0,0)
    for k,L in A.items():
        if k not in rig.pose.bones: continue
        pb=rig.pose.bones[k]; B=pb.bone.matrix_local.to_3x3(); d=(pb.bone.tail_local-pb.bone.head_local).normalized(); Q=Matrix.Identity(3)
        for ax,a in L:
            v={'x':Vector((1,0,0)),'y':Vector((0,1,0)),'z':Vector((0,0,1)),'flex':d.cross(Vector((0,-1,0))).normalized()}[ax]; Q=Matrix.Rotation(math.radians(a),3,v)@Q
        pb.rotation_quaternion=(B.inverted()@Q@B).to_quaternion()
def fists(q): return {f'{f}_0{i}_{s}':[('flex',0)] for f in() for i in() for s in()}
def run(p,q,wild):
    A={}; s1=math.sin(p)
    A['pelvis']=[('x',10),('z',7*s1)]; A['spine_02']=[('x',6),('z',-9*s1)]; A['spine_03']=[('z',-8*s1),('x',3)]; A['neck_01']=[('x',-10+18*wild)]; A['head']=[('x',-8+10*wild),('z',30*(q-.5))]
    for s,ph,m in(('l',0,1),('r',math.pi,-1)):
        a=p+ph; sw=math.sin(a); A['thigh_'+s]=[('x',-(18+44*sw))]; A['calf_'+s]=[('x',28+48*(.5-.5*math.sin(a+.35)) +34*max(0,math.cos(a)))]; A['foot_'+s]=[('x',14*math.cos(a)-4)]
        A['upperarm_'+s]=[('y',m*(38-30*wild*(q>.5))),('x',42*sw+6)]; A['lowerarm_'+s]=[('flex',72+16*math.sin(a+math.pi)-25*wild)]
    return A
def fall(p,q,wild):
    A={'pelvis':[('x',14*math.sin(p))],'spine_02':[('x',-14+10*math.sin(p+q*6))],'spine_03':[('x',-8),('z',12*math.sin(p+1))],'neck_01':[('x',12*math.sin(p+2))],'head':[('x',-14+14*math.sin(p*1+3)),('z',24*math.sin(p+q))]}
    for s,ph,m in(('l',q*3,1),('r',q*3+2.4,-1)):
        a=p+ph; A['thigh_'+s]=[('x',-(34+30*math.sin(a))),('y',-m*(9+9*q))]; A['calf_'+s]=[('x',52+30*math.sin(a+1.2))]; A['foot_'+s]=[('x',24)]
        A['upperarm_'+s]=[('y',m*(-34+28*math.sin(a+.7))),('x',-26+42*math.sin(a+2.1))]; A['lowerarm_'+s]=[('flex',34+28*math.sin(a+3))]
    return A
def bake(b,name):
    dg=bpy.context.evaluated_depsgraph_get(); ob=[]; root=b.parent or b
    for o in [b]+[c for c in root.children_recursive if c is not b]:
        if o.type!='MESH': continue
        me=D.meshes.new_from_object(o.evaluated_get(dg),depsgraph=dg); me.transform(o.matrix_world)
        if not me.polygons: D.meshes.remove(me); continue
        t=D.objects.new('t',me); COL.objects.link(t); ob.append(t)
    with bpy.context.temp_override(active_object=ob[0],object=ob[0],selected_objects=ob,selected_editable_objects=ob): bpy.ops.object.join()
    me=ob[0].data; me.name=name; D.objects.remove(ob[0]); 
    for a in list(me.attributes):
        if a.name.startswith('.') or a.is_internal or a.domain!='POINT' or a.name=='position': continue
        try: me.attributes.remove(a)
        except Exception: pass
    return me
quick='test' in sys.argv; made=[]
for i,w in enumerate(W):
    t0=time.time(); b=make(w); rig=b.parent; q=(i*.618)%1; wild=(i%3)/2
    for o in [b]+list(rig.children_recursive):       # nothing heavy: this is a crowd
        for m in o.modifiers:
            if m.type=='SUBSURF': m.render_levels=m.levels=0
    for kind,fn in(('run',run),('fall',fall)):
        for k in ([3 if kind=='run' else 6] if quick else range(N)):
            pose(rig,fn(2*math.pi*k/N,q,wild)); bpy.context.view_layer.update(); me=bake(b,f'{w[0]} {kind} {k:02d}'); me.use_fake_user=True; made.append(me)
    print('@',w[0],'faces',len(made[-1].polygons),'height',round(max(v.co.z for v in b.data.vertices),2),round(time.time()-t0,1),'s',[m.name for m in made[-1].materials][:9],flush=True)
    for o in [rig]+list(rig.children_recursive): D.objects.remove(o)
if quick:
    gpu(48,1600,900,.05); sky(math.radians(200),1); S.view_settings.exposure=.2
    fl=D.meshes.new('f'); fl.from_pydata([(-20,-20,0),(20,-20,0),(20,20,0),(-20,20,0)],[],[(0,1,2,3)]); m=D.materials.new('g'); m.use_nodes=True; m.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(.12,.12,.13,1); fl.materials.append(m); COL.objects.link(D.objects.new('f',fl))
    for i,me in enumerate(made): o=D.objects.new(me.name,me); COL.objects.link(o); o.location=((i//2-4.5)*1.25,1.2 if i%2 else -1.0,1.75 if i%2 else 0); o.rotation_euler[2]=math.radians(-28+i*3)
    cam((0,-9.5,1.9),(0,0,1.75),26); shoot(ROOT+'/look/people.png')
else:
    [D.meshes.remove(m) for m in list(D.meshes) if m not in made]; bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/people/people.blend',compress=True)
