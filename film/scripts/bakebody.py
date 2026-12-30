# Bakes the body's movement and saves real/body.blend. Run with BLENDER_USER_RESOURCES=people/blender-user
import sys,os,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; from fallmove import *; from fallmove import body as body_; import body; from mathutils import Vector,Matrix,Quaternion; D=bpy.data
[D.objects.remove(o) for o in list(D.objects)]; m,rig=body.build(); P=body.Pose(rig); B=rig.pose.bones; S=bpy.context.scene; S.render.fps=FPS
ms=[o for o in rig.children_recursive if o.type=='MESH']; vis=[(x,x.show_viewport) for o in ms for x in o.modifiers]; [setattr(x,'show_viewport',False) for x,_ in vis]; E0=Vector((0,B['head'].head.y-.11,B['head'].head.z+.085)); R=math.radians; worst=0
def frame(t):
    global worst
    P.reset(); th=R(body_(t)); rl=R((.5+.42*turn(t))*float(roll(t))); U=Vector((0,math.sin(th),math.cos(th))); F=Vector((0,math.cos(th),-math.sin(th))); q=Quaternion((0,1,0),rl); U=q@U; F=q@F; X=(-F).cross(U); e=Vector(eye(t)); lead=.17*min(max((t-.75)/.5,0),1); M=Matrix(((X.x,-F.x,U.x,0),(X.y,-F.y,U.y,0),(X.z,-F.z,U.z,0),(0,0,0,1))); M.translation=e-M.to_3x3()@E0+Vector((0,lead,0)); rig.matrix_world=M; Mi=M.inverted(); M3=Mi.to_3x3()
    for s,x in(('l',1),('r',-1)):      # legs: walking, then kicking behind you
        a=t*7.5+(0 if s=='l' else math.pi); k=min(max((t-.7)/.6,0),1); sw=math.sin(a)*(.32+.12*k); P.aim('thigh_'+s,(x*(.08+.12*k),-sw+.12*k,-1)); P.aim('calf_'+s,(x*.05,.25+.35*max(0,math.cos(a))+.3*k*max(0,math.sin(a*1.1)),-1))
    for s,x in(('r',-1),('l',1)):
        o=rel[s](t); c=on(s,t); o=Quaternion((0,1,0),R(float(roll(t)))*turn(t))@Vector(o); w=e+Vector(o); w.z=w.z*(1-c)+.075*c if c else max(w.z,.10); T=Mi@w; A=B['upperarm_'+s]; L=B['lowerarm_'+s]; H=B['hand_'+s]; a=A.length; b=L.length; hd=Vector(M3@(Vector((o[0]*-.25,1,-.15)) if t>1 else Vector((0,.8,-.45)))).normalized(); hd=(hd*(1-c)+(M3@Vector((-.12*(1 if s=='r' else -1),1,-.10))).normalized()*c).normalized(); sh=A.head.copy(); v=T-hd*.09-sh; d=min(v.length,(a+b)*.985); worst=max(worst,v.length/(a+b)); u=v.normalized(); ca=(a*a+d*d-b*b)/(2*a*d); pole=Vector((x*.75,.35,-.55)); pole=(pole-u*pole.dot(u)).normalized(); el=sh+u*a*ca+pole*a*math.sqrt(max(0,1-ca*ca)); P.aim('upperarm_'+s,el-sh); P.aim('lowerarm_'+s,(sh+u*d)-L.head)
        want=(M3@Vector((0,.35*(1-c),-1))).normalized(); P.aim('hand_'+s,hd); lat=(B['index_01_'+s].head-B['pinky_01_'+s].head).normalized(); pn=lat.cross(hd)*(1 if s=='r' else -1); pn=(pn-hd*pn.dot(hd)).normalized(); wn=(want-hd*want.dot(hd)).normalized(); an=math.atan2(pn.cross(wn).dot(hd),pn.dot(wn)); P.turn('lowerarm_'+s,Quaternion((B['lowerarm_'+s].tail-B['lowerarm_'+s].head).normalized(),an*.5)); P.aim('hand_'+s,hd); lat=(B['index_01_'+s].head-B['pinky_01_'+s].head).normalized(); pn=lat.cross(hd)*(1 if s=='r' else -1); an=math.atan2(pn.cross(wn).dot(hd),pn.dot(wn)); P.turn('hand_'+s,Quaternion(hd,an)); P.curl(s,float(grip[s](t))+3*math.sin(t*23+x))

prev={}
for f in range(0,N+2):
    frame((f-1)/FPS); rig.rotation_mode='QUATERNION'; rig.keyframe_insert('location',frame=f); rig.keyframe_insert('rotation_quaternion',frame=f)
    for b in B:
        if b.name in prev and prev[b.name].dot(b.rotation_quaternion)<0: b.rotation_quaternion.negate()
        prev[b.name]=b.rotation_quaternion.copy(); b.keyframe_insert('rotation_quaternion',frame=f)
[setattr(x,'show_viewport',v) for x,v in vis]; print('@ baked',N+2,'frames, longest reach',round(worst,2),'of the arm')
for i in D.images:
    if i.source=='FILE' and i.has_data and not i.packed_file: i.pack()
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/body.blend')
