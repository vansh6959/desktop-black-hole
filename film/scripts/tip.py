# The 3 second test: the street tips and you fall along it. -- outdir width samples noise frames(1:73 or 4,20,35)
import sys,os,math,random; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; import extras; from fallmove import *; from fallmove import body as lean; from mathutils import Matrix,Vector,Quaternion; import numpy as np; D=bpy.data
A=sys.argv[sys.argv.index('--')+1:]; S=gpu(int(A[2]),int(A[1]),int(A[1])*9//16//2*2,float(A[3])); S.cycles.max_bounces=6; S.cycles.sample_clamp_indirect=4; S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=.25; S.render.fps=FPS; C=S.collection; rnd=random.Random(9)
old=set(D.materials)
with D.libraries.load(ROOT+'/real/body.blend') as (f,t): t.objects=[n for n in f.objects]
for o in t.objects:
    if o: C.objects.link(o) if o.type in('MESH','ARMATURE') else None
BODY=[o for o in t.objects if o]
for o in t.objects:                      # wool and skin: finer grain up close
    if o and o.type=='MESH':
        for m in o.data.materials:
            p=next((x for x in m.node_tree.nodes if x.type=='BSDF_PRINCIPLED'),None) if m and m.use_nodes else None
            if p and ('sweater' in m.name): p.inputs['Sheen Weight'].default_value=.35
for o in BODY:                           # your eyes sit where your head is, so the head itself must not be in the picture
    if o.type!='MESH': continue
    if any(k in o.name for k in('eyebrow','eyelash','low-poly','short04')): o.visible_camera=False; o.visible_glossy=False
    if o.name.startswith('you.body'):
        ids={g.index for g in o.vertex_groups if g.name in('head','neck_01')}; hv=o.vertex_groups.new(name='nohead'); hv.add([v.index for v in o.data.vertices if sum(g.weight for g in v.groups if g.group in ids)>.35],1,'REPLACE'); m=o.modifiers.new('nohead','MASK'); m.vertex_group='nohead'; m.invert_vertex_group=True; o.modifiers.move(len(o.modifiers)-1,0)
key=lambda o,f:(o.keyframe_insert('location',frame=f),o.keyframe_insert('rotation_quaternion',frame=f))
c=cam((0,0,1),(0,9,1),21); c.rotation_mode='QUATERNION'; c.data.clip_start=.12; c.data.clip_end=1500; c.data.dof.use_dof=True; c.data.dof.aperture_fstop=2.8; foc=curve([0,.9,1.25,1.95,2.35,3.1],[14,9,.62,.62,9,22]); pq=None
R=math.radians; T=lambda f:(f-1)/FPS
for f in range(0,N+2):
    t=T(f); j=shake(t); d=R(down(t)+j[0]*.6); y=R(yaw(t)+j[1]*.5); fw=Vector((-math.sin(y)*math.cos(d),math.cos(y)*math.cos(d),-math.sin(d))); q=fw.to_track_quat('-Z','Y')@Quaternion((0,0,1),R(-float(roll(t))-j[2]*.5)); 
    if pq and pq.dot(q)<0: q.negate()
    pq=q.copy(); c.location=Vector(eye(t))+Vector((j[1],0,j[0]))*.004; c.rotation_quaternion=q; key(c,f); c.data.dof.focus_distance=float(foc(t)); c.data.dof.keyframe_insert('focus_distance',frame=f)
# down swings towards the end of the street and to the right: everything loose lets go, slides, then flies
def slide(t,t0,a): s=max(0,t-t0); return .5*a*s*s
near=9e9
for o in [o for o in C.objects if o.name.startswith(('car','traffic','person','prop trashbag','prop metal'))]:
    p=o.matrix_world.translation.copy(); q0=o.matrix_world.to_quaternion(); sc=o.matrix_world.to_scale(); loose=o.name.startswith('p'); prop=o.name.startswith('prop'); rr=random.Random(hash((round(p.x,2),round(p.y,2)))); 
    if p.y<-8 or p.y>95: continue
    t0=(.62 if loose else .95)+rr.random()*.3; a=(9.5 if loose else 7.5)*(.85+.3*rr.random()); ax=Vector((rr.uniform(-1,1),rr.uniform(-1,1),rr.uniform(-.6,.6))).normalized(); w=rr.uniform(2.2,4.2) if loose else rr.uniform(.7,1.5); side=rr.uniform(.10,.38); o.rotation_mode='QUATERNION'; path=[]
    for f in range(0,N+2):
        t=T(f); s=slide(t,t0,a); x=p.x+side*s; lim=9.6 if not loose else 10.2; x=min(x,lim) if p.x<lim else p.x; lift=max(0,s-(1.2 if loose else 5))*(.16 if loose else .13); path.append((x,p.y+s,p.z+lift))
    P=np.array(path); Ey=np.array([eye(T(f)) for f in range(0,N+2)]); mind=np.linalg.norm(P+np.array([0,0,.7])-Ey,axis=1); need=1.7 if loose else 3.6
    if mind.min()<need: D.objects.remove(o); continue
    near=min(near,mind.min())
    for f in range(0,N+2): t=T(f); s=max(0,t-t0); g=s*s/(s+.5); o.location=path[f]; o.rotation_quaternion=Quaternion(ax if loose else Vector((.25,.2,1 if rr.random()<2 else 0)).normalized(),w*g*(1 if loose else (1 if p.x<0 else -1)))@q0; o.scale=sc; key(o,f)
print('@ closest thing to your eyes',round(float(near),2),'m')
import glob
crowd=extras.Crowd(); [setattr(m,'use_fake_user',True) for d in crowd.m.values() for m in d.values()]
import re
big=('Image_','asphalt','sky4k','Facade'); mid=('concrete_pavement','large_red')     # memory diet: only what fills the view keeps full size
for i in list(D.images):
    b=re.sub(r'\.\d{3}$','',i.name)
    if b!=i.name and not i.name.startswith('Image_') and b in D.images and D.images[b].filepath==i.filepath and tuple(D.images[b].size)==tuple(i.size): i.user_remap(D.images[b]); D.images.remove(i)
mine={x.image for o in BODY if o.type=="MESH" for m in o.data.materials if m and m.use_nodes for x in m.node_tree.nodes if x.type=='TEX_IMAGE'}
for i in D.images:
    lim=99999 if i.name.startswith(big) or i in mine else 1024 if i.name.startswith(mid) else 512
    if max(i.size)>lim and i.source=='FILE': w,h=i.size; i.scale(max(1,lim*w//max(w,h)),max(1,lim*h//max(w,h))); i.pack()
for a,b in(('skoda skoda white','skoda skoda silver'),('skoda skoda blue','skoda skoda black'),('merc merc blue','merc merc black')): D.meshes[a].user_remap(D.meshes[b]); D.meshes.remove(D.meshes[a])
bpy.ops.outliner.orphans_purge(do_recursive=True); print('@ textures MB',round(sum(i.size[0]*i.size[1]*(16 if i.is_float else 4) for i in D.images)/1e6)); ppl=[(o,o.name.split()[1].split('.')[0],rnd.random(),.62+rnd.random()*.3) for o in C.objects if o.name.startswith('person')]
for m in set(D.materials)-old:           # same air for the new things
    if m.use_nodes and not m.node_tree.nodes.get('haze'):
        src=open(ROOT+'/scripts/street.py').read(); g={}; exec(src[src.index('def haze'):src.index('crowd=extras')],g); g['haze'](m)
for x in D.materials['wet road'].node_tree.nodes:
    if x.type=='MAP_RANGE' and abs(x.inputs[1].default_value-.53)<1e-3 and abs(x.inputs[2].default_value-.60)<1e-3: x.inputs[1].default_value=.572; x.inputs[2].default_value=.584
    if x.type=='TEX_NOISE' and abs(x.inputs['Scale'].default_value-.3)<1e-4: x.inputs['Detail'].default_value=2.5; x.inputs['Roughness'].default_value=.45
for m in D.materials:
    n=m.node_tree if m.use_nodes else None
    if n and n.nodes.get('haze'): [setattr(x.inputs[1],'default_value',-620) for x in n.nodes if x.type=='MATH' and x.operation=='DIVIDE' and abs(x.inputs[1].default_value+430)<1]
for x in D.materials['wet road'].node_tree.nodes:
    if x.type=='VECT_MATH' and abs(x.inputs['Scale'].default_value-.62)<1e-3 and not x.inputs['Scale'].links: x.inputs['Scale'].default_value=.40
S.render.use_motion_blur=True; S.render.motion_blur_shutter=.36; S.render.image_settings.file_format='PNG'; S.render.image_settings.color_depth='8'
F=list(range(*map(int,A[4].split(':')))) if ':' in A[4] else [int(x) for x in A[4].split(',')]; out=os.path.join(ROOT,A[0]); os.makedirs(out,exist_ok=True); import time
for f in F:
    p=f'{out}/{f:04d}.png'
    if os.path.exists(p): continue
    S.frame_set(f); t=T(f)
    if 1:
        for o,n,ph,fr in ppl:
            k,fr=('fall',fr) if t>.8 else ('run',1.45)
            if (n,k) in crowd.m: o.data=crowd.m[n,k][int(((t*fr+ph)%1)*extras.PH_N)%extras.PH_N]
    a=time.time(); shoot(p); print('@',f,round(time.time()-a,1),'s',flush=True)
