# Whole districts of the city as rigid plates. Used by the final scene and by a still test: -b real/nyc.blend -P scripts/fold.py -- still out.png width samples
import sys,os,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; D=bpy.data; from mathutils import Matrix,Vector; Tr=Matrix.Translation
AIR=(.52,.62,.66)
def haze(m,far,col=AIR,st=.42):
    n=m.node_tree; o=next(x for x in n.nodes if x.type=='OUTPUT_MATERIAL'); s=o.inputs[0].links[0].from_socket; N=n.nodes.new; L=n.links.new; cd=N('ShaderNodeCameraData'); a=N('ShaderNodeMath'); a.operation='DIVIDE'; a.inputs[1].default_value=-far; L(cd.outputs['View Distance'],a.inputs[0]); b=N('ShaderNodeMath'); b.operation='EXPONENT'; L(a.outputs[0],b.inputs[0]); c=N('ShaderNodeMath'); c.operation='SUBTRACT'; c.inputs[0].default_value=1; L(b.outputs[0],c.inputs[1]); lp=N('ShaderNodeLightPath'); d=N('ShaderNodeMath'); d.operation='MULTIPLY'; L(c.outputs[0],d.inputs[0]); L(lp.outputs['Is Camera Ray'],d.inputs[1]); e=N('ShaderNodeEmission'); e.inputs[0].default_value=(*col,1); e.inputs[1].default_value=st; x=N('ShaderNodeMixShader'); x.name='cityhaze'; L(d.outputs[0],x.inputs[0]); L(s,x.inputs[1]); L(e.outputs[0],x.inputs[2]); L(x.outputs[0],o.inputs[0])
def materials(far=12500):
    m=D.materials.new('river'); m.use_nodes=True; n=m.node_tree; p=n.nodes['Principled BSDF']; p.inputs['Base Color'].default_value=(.045,.065,.07,1); p.inputs['Roughness'].default_value=.16; t=n.nodes.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value=.05; t.inputs['Detail'].default_value=9; o=n.nodes.new('ShaderNodeTexCoord'); n.links.new(o.outputs['Object'],t.inputs['Vector']); b=n.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.35; b.inputs['Distance'].default_value=2; n.links.new(t.outputs[0],b.inputs['Height']); n.links.new(b.outputs[0],p.inputs['Normal'])
    for x in('city wall','city roof','city ground','roof things','river'): haze(D.materials[x],far)
def slab(name,x0,x1,y0,y1,z,mat): me=D.meshes.new(name); me.from_pydata([(x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)],[],[(0,1,2,3)]); me.materials.append(D.materials[mat]); return me
def plate(col,name,cols,rows,x0,y0,river=9000,hero=(1,0)):      # one rigid sheet of city: an empty that carries districts, land and water
    e=D.objects.new(name,None); col.objects.link(e); W,H=1318.,3582.; mid=D.meshes['midtown']
    def add(me,M): o=D.objects.new(name+' '+me.name,me); col.objects.link(o); o.parent=e; o.matrix_local=M; return o
    for i in range(cols):
        for j in range(rows):
            fx,fy=(-1 if (i+j)%2 else 1),(-1 if (i*2+j)%3==1 else 1); add(mid if (i,j)==hero else D.meshes['midtown low'],Tr((x0+(i+.5)*W,y0+(j+.5)*H,0))@Matrix.Diagonal((fx,fy,1,1))@Tr((-194.5,-622,0)))
    add(slab('land',x0-25,x0+cols*W+25,y0-25,y0+rows*H+25,-.3,'city ground'),Matrix()); add(slab('water',-river,river,-river,river*1.6,-6,'river'),Matrix()); return e
def frame(at,up,fwd): u=Vector(up).normalized(); f=Vector(fwd); f=(f-u*f.dot(u)).normalized(); r=f.cross(u); return Matrix(((r.x,f.x,u.x,at[0]),(r.y,f.y,u.y,at[1]),(r.z,f.z,u.z,at[2]),(0,0,0,1)))
def lights(C,groups):      # each plate gets its own sun, shaded only by itself, or the city overhead would put everything in the dark
    out=[]
    for k,(objs,frm,power,col,soft) in enumerate(groups):
        g=D.collections.new('lit %d'%k); [g.objects.link(o) for e in objs for o in e.children if o.type=='MESH']
        for nm,f,p_,a,c in(('sun',frm,power,.012,col),('air',(-frm[0]*.6,-frm[1]*.4,frm[2]),power*soft,2.2,(.74,.88,1))):
            l=D.lights.new(nm,'SUN'); l.energy=p_; l.angle=a; l.color=c; s=D.objects.new('city '+nm,l); C.objects.link(s); s.rotation_euler=Vector(f).to_track_quat('Z','Y').to_euler(); s.light_linking.receiver_collection=g; s.light_linking.blocker_collection=g; out.append(s)
    return out
if 'still' in sys.argv:
    A=sys.argv[sys.argv.index('--')+1:]; S=gpu(int(A[3]),int(A[2]),int(A[2])*9//16,.03); C=S.collection; [D.objects.remove(o) for o in list(C.objects)]; materials(); S.cycles.max_bounces=4
    a=plate(C,'below',3,3,-1500,-2400); b=plate(C,'above',4,3,-2600,-2000); c=plate(C,'left',3,3,-1900,-2500)
    b.matrix_world=frame((900,300,1750),(-.20,.13,-1),(0,1,-.13)); c.matrix_world=frame((-2350,900,1100),(1,-.10,-.42),(.22,1,-.05))
    W=S.world or D.worlds.new('w'); S.world=W; W.use_nodes=True; g=W.node_tree.nodes.get('Background') or W.node_tree.nodes.new('ShaderNodeBackground'); g.inputs[0].default_value=(*AIR,1); g.inputs[1].default_value=.95
    lights(C,[([a],(.80,-.10,.60),7.5,(1,.86,.68),.16),([b],(.75,-.25,-.55),5.0,(1,.90,.76),.22),([c],(.75,-.55,.30),4.6,(1,.90,.78),.25)])
    cam((120,-1500,560),(-60,1500,330),22).data.clip_end=30000; S.camera.data.clip_start=1; S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=-.1; import time; q=time.time(); shoot(ROOT+'/'+A[1]); print('@ still',round(time.time()-q,1),'s')
