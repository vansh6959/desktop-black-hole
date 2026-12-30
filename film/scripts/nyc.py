# Real Midtown (New York City's open 3D model, see city/CREDITS.txt) as one detailed mesh in metres: walls with a window grid, roofs with tanks, plant and parapets. Saves real/nyc.blend
import sys,os,struct; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; import numpy as np, random; D=bpy.data
bpy.ops.wm.read_factory_settings(use_empty=True)
b=open(os.path.dirname(ROOT)+'/city/midtown.bin','rb').read(); _,nb,nw,nv,ni=struct.unpack('<5I',b[:20]); o=32; FT=.3048
B=np.frombuffer(b,'<i2',nb*6,o).reshape(-1,6); o+=nb*12; W=np.frombuffer(b,'<i2',nw*8,o).reshape(-1,8); o+=nw*16; P=np.frombuffer(b,'<i2',nv*4,o).reshape(-1,4); o+=nv*8; I=np.frombuffer(b,'<u4',ni,o).reshape(-1,3); u=lambda a:a.astype('<u2').astype(float)
X=lambda y:(y*.2+48)*FT; Y=lambda x:(1700-x*.2)*FT; z=lambda a:u(a)*.05*FT
x0,y0,x1,y1=X(W[:,1]),Y(W[:,0]),X(W[:,3]),Y(W[:,2]); z0,z1=z(W[:,4]),z(W[:,5]); wb=u(W[:,6]).astype(int); L=np.hypot(x1-x0,y1-y0); ok=(L>.12)&(z1>z0+.05); x0,y0,x1,y1,z0,z1,wb,L=[a[ok] for a in(x0,y0,x1,y1,z0,z1,wb,L)]; n=len(L)
V=np.stack([np.stack([x0,y0,z0],1),np.stack([x1,y1,z0],1),np.stack([x1,y1,z1],1),np.stack([x0,y0,z1],1)],1).reshape(-1,3); FA=np.arange(n*4).reshape(-1,4); UV=np.stack([np.stack([0*L,z0],1),np.stack([L,z0],1),np.stack([L,z1],1),np.stack([0*L,z1],1)],1).reshape(-1,2)
PV=np.stack([X(P[:,1]),Y(P[:,0]),z(P[:,2])],1); pb=u(P[:,3]).astype(int); print('@ walls',n,'roof triangles',len(I),'size m',np.ptp(V,axis=0).round(),'from',V.min(0).round(),'| ground kinds',np.unique(pb[pb>=nb])[:9],flush=True)
r=np.random.default_rng(4); tri=PV[I]; tb=pb[I[:,0]]; nz=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])[:,2]; I=np.where((nz<0)[:,None],I[:,::-1],I); area=np.abs(nz)/2; roof=(tb<nb)&(tri[:,:,2].min(1)>5)
bx=[]      # things on roofs: (centre, half size, height, kind)
pick=r.choice(np.where(roof)[0],15000,p=area[roof]/area[roof].sum())
for q in pick:
    a,c=r.random(2); a,c=(1-a,1-c) if a+c>1 else (a,c); p=tri[q,0]+(tri[q,1]-tri[q,0])*a+(tri[q,2]-tri[q,0])*c; k=r.random(); s=(2.2,2.2,4.2) if k<.07 else (1.4,1.0,1.2) if k<.55 else (3.2,2.2,2.6) if k<.75 else (.5,.5,1.6) if k<.9 else (5,1.0,.9); bx.append((*p,s[0]*r.uniform(.7,1.3)/2,s[1]*r.uniform(.7,1.3)/2,s[2]*r.uniform(.7,1.2),tb[q]))
bx=np.array(bx); m=len(bx); cs=np.array([(-1,-1,0),(1,-1,0),(1,1,0),(-1,1,0),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)],float); BV=(bx[:,None,:3]+cs[None]*np.stack([bx[:,3],bx[:,4],bx[:,5]],1)[:,None]).reshape(-1,3); BF=(np.array([(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)])[None]+np.arange(m)[:,None,None]*8).reshape(-1,4)
o1,o2=len(V),len(V)+len(PV); AV=np.concatenate([V,PV,BV]); me=D.meshes.new('midtown'); me.vertices.add(len(AV)); me.vertices.foreach_set('co',AV.astype('f').ravel()); loops=np.concatenate([FA.ravel(),(I+o1).ravel(),(BF+o2).ravel()]); tot=np.concatenate([np.full(n,4),np.full(len(I),3),np.full(len(BF),4)]); me.loops.add(len(loops)); me.loops.foreach_set('vertex_index',loops.astype('i')); me.polygons.add(len(tot)); me.polygons.foreach_set('loop_start',np.concatenate([[0],np.cumsum(tot)[:-1]]).astype('i'))
kind=np.concatenate([np.zeros(n),np.where(tb<nb,np.where(roof,1,2),np.where(tb>=nb,2,2)),np.full(len(BF),3)]).astype('i'); me.polygons.foreach_set('material_index',kind); uv=me.uv_layers.new(name='UVMap'); U=np.zeros((len(loops),2)); U[:n*4]=UV; uv.data.foreach_set('uv',U.astype('f').ravel()); rb=r.random(70000); at=me.attributes.new('who','FLOAT','FACE'); at.data.foreach_set('value',np.concatenate([rb[wb],rb[tb],r.random(len(BF))]).astype('f')); ht=B[:,4].astype('<u2')*.05*FT; at=me.attributes.new('tall','FLOAT','FACE'); at.data.foreach_set('value',np.concatenate([ht[np.minimum(wb,nb-1)],np.zeros(len(I)+len(BF))]).astype('f')); at=me.attributes.new('bld','FLOAT','FACE'); at.data.foreach_set('value',np.concatenate([wb,tb,bx[:,6].astype(int).repeat(5)]).astype('f')); me.update(calc_edges=True); me.validate()
class K:      # small helper to write shader maths
    def __init__(s,name): s.m=D.materials.new(name); s.m.use_nodes=True; s.t=s.m.node_tree; s.p=s.t.nodes['Principled BSDF']
    def n(s,k,**kw): q=s.t.nodes.new(k); [setattr(q,a,v) for a,v in kw.items()]; return q
    def f(s,op,*a):
        q=s.n('ShaderNodeMath',operation=op)
        for i,v in enumerate(a): (setattr(q.inputs[i],'default_value',v) if isinstance(v,(int,float)) else s.t.links.new(v,q.inputs[i]))
        return q.outputs[0]
    def at(s,name): return s.n('ShaderNodeAttribute',attribute_name=name).outputs['Fac']
    def ramp(s,x,L,step=False):
        q=s.n('ShaderNodeValToRGB'); e=q.color_ramp.elements; q.color_ramp.interpolation='CONSTANT' if step else 'LINEAR'
        while len(e)<len(L): e.new(.5)
        for a,(p,c) in zip(e,L): a.position=p; a.color=(*c,1)
        s.t.links.new(x,q.inputs[0]); return q.outputs[0]
    def mix(s,f,a,b,ty='RGBA'): q=s.n('ShaderNodeMix',data_type=ty); i,j=(6,7) if ty=='RGBA' else (2,3); [s.t.links.new(v,q.inputs[k]) if not isinstance(v,(int,float,tuple)) else setattr(q.inputs[k],'default_value',(*v,1) if isinstance(v,tuple) else v) for k,v in((0,f),(i,a),(j,b))]; return q.outputs[2 if ty=='RGBA' else 0]
    def noise(s,sc,det=6,vec=None): q=s.n('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=sc; q.inputs['Detail'].default_value=det; s.t.links.new(vec or s.n('ShaderNodeTexCoord').outputs['Object'],q.inputs['Vector']); return q.outputs[0]
    def to(s,name,x): s.t.links.new(x,s.p.inputs[name])
w=K('city wall'); who=w.at('who'); tall=w.at('tall'); q=w.n('ShaderNodeSeparateXYZ'); w.t.links.new(w.n('ShaderNodeTexCoord').outputs['UV'],q.inputs[0]); ux,uz=q.outputs[0],q.outputs[1]; modern=w.f('GREATER_THAN',w.f('ADD',w.f('FRACT',w.f('MULTIPLY',who,7.3)),w.f('DIVIDE',tall,520.)),.86)
fw=w.mix(modern,w.mix(w.f('GREATER_THAN',w.f('FRACT',w.f('MULTIPLY',who,13.7)),.5),1.9,2.6,'FLOAT'),1.55,'FLOAT'); cx_,cz_=w.f('DIVIDE',ux,fw),w.f('DIVIDE',uz,3.7); gx,gz=w.f('ABSOLUTE',w.f('SUBTRACT',w.f('FRACT',cx_),.5)),w.f('ABSOLUTE',w.f('SUBTRACT',w.f('FRACT',cz_),.5)); win=w.f('MULTIPLY',w.f('LESS_THAN',gx,w.mix(modern,.27,.44,'FLOAT')),w.f('LESS_THAN',gz,w.mix(modern,.30,.40,'FLOAT')))
stone=w.ramp(w.f('FRACT',w.f('MULTIPLY',who,3.1)),[(0,(.30,.25,.19)),(.16,(.19,.105,.07)),(.32,(.36,.33,.28)),(.46,(.14,.085,.06)),(.58,(.42,.38,.31)),(.70,(.23,.22,.21)),(.84,(.31,.21,.14)),(.93,(.48,.46,.42))],True); stone=w.mix(modern,stone,w.ramp(w.f('FRACT',w.f('MULTIPLY',who,5.7)),[(0,(.055,.065,.07)),(.35,(.16,.18,.19)),(.6,(.035,.045,.045)),(.8,(.26,.27,.27))],True)); st=w.noise(.09,9); stone=w.mix(w.ramp(st,[(.35,(.55,.55,.55)),(.65,(0,0,0))]),stone,(.05,.045,.04))
cell=w.n('ShaderNodeCombineXYZ'); [w.t.links.new(v,cell.inputs[i]) for i,v in enumerate((w.f('FLOOR',cx_),w.f('FLOOR',cz_),w.f('MULTIPLY',who,91.)))]; wn=w.n('ShaderNodeTexWhiteNoise'); w.t.links.new(cell.outputs[0],wn.inputs[0]); rn=wn.outputs['Value']; glass=w.mix(rn,(.012,.017,.02),(.075,.09,.095)); w.to('Base Color',w.mix(win,stone,glass)); w.to('Roughness',w.mix(win,.82,w.mix(rn,.06,.22,'FLOAT'),'FLOAT')); w.p.inputs['Emission Color'].default_value=(1,.70,.40,1); w.to('Emission Strength',w.f('MULTIPLY',win,w.f('MULTIPLY',w.f('GREATER_THAN',rn,.985),.7))); bp=w.n('ShaderNodeBump'); bp.inputs['Distance'].default_value=.35; bp.inputs['Strength'].default_value=.8; w.t.links.new(w.f('SUBTRACT',1.,win),bp.inputs['Height']); w.to('Normal',bp.outputs[0])
f=K('city roof'); a=f.at('who'); f.to('Base Color',f.mix(f.noise(.13,8),f.ramp(f.f('FRACT',f.f('MULTIPLY',a,9.1)),[(0,(.05,.05,.05)),(.3,(.17,.16,.15)),(.55,(.085,.08,.075)),(.75,(.26,.25,.235)),(.92,(.12,.07,.05))],True),(.09,.085,.08))); f.p.inputs['Roughness'].default_value=.9
g=K('city ground'); g.to('Base Color',g.ramp(g.noise(.05,8),[(.3,(.055,.055,.055)),(.7,(.12,.12,.115))])); g.p.inputs['Roughness'].default_value=.75
c=K('roof things'); c.to('Base Color',c.ramp(c.at('who'),[(0,(.16,.10,.065)),(.2,(.30,.30,.29)),(.5,(.12,.12,.12)),(.8,(.40,.39,.37))],True)); c.p.inputs['Roughness'].default_value=.6
[me.materials.append(k.m) for k in(w,f,g,c)]; tb_=np.concatenate([ht[np.minimum(wb,nb-1)],ht[np.minimum(tb,nb-1)],ht[np.minimum(bx[:,6].astype(int),nb-1)].repeat(5)]); import bmesh; bm=bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm,geom=[bm.faces[i] for i in np.where(tb_>190)[0]],context='FACES'); m2=D.meshes.new('midtown low'); bm.to_mesh(m2); bm.free(); [m2.materials.append(k) for k in me.materials]; m2.use_fake_user=True      # the same district without its famous towers, for repeats
cx=B[:,1]*.2; bxw,byw=X(B[:,1].astype(float)),Y(B[:,0].astype(float)); lo,hi=V.min(0),V.max(0); C_=60.; gx,gy=int((hi[0]-lo[0])/C_)+1,int((hi[1]-lo[1])/C_)+1; oc=np.zeros((gx,gy),bool); q=V.reshape(-1,3); oc[((q[:,0]-lo[0])/C_).astype(int),((q[:,1]-lo[1])/C_).astype(int)]=True
def biggest(oc):
    best=(0,)
    for i in range(gx):
        for j in range(gy):
            if oc[i,j]: continue
            h=gy
            for k in range(i,gx):
                m_=0
                while j+m_<gy and not oc[k,j+m_] and m_<h: m_+=1
                h=m_
                if h==0: break
                if (k-i+1)*h>best[0]: best=((k-i+1)*h,i,j,k-i+1,h)
    return best
fills=[]
for _ in range(4):
    a_,i,j,wx,wy=biggest(oc)
    if a_<14: break
    c_=max(((oc[u_:u_+wx,v_:v_+wy].mean(),u_,v_) for u_ in range(gx-wx+1) for v_ in range(gy-wy+1))); print('@ empty',wx*C_,'x',wy*C_,'m, filled from a place',round(float(c_[0]),2),'full',flush=True); fills.append((i,j,wx,wy,c_[1],c_[2])); oc[i:i+wx,j:j+wy]=True
def filled(src):
    bm=bmesh.new(); bm.from_mesh(src); base=bmesh.new(); base.from_mesh(src); W_=base.faces.layers.float['who']; byb={}
    for f_ in base.faces: byb.setdefault(round(f_[W_],6),[]).append(f_)
    for i,j,wx,wy,u_,v_ in fills:
        tmp=bmesh.new(); tmp.from_mesh(src); w2=tmp.faces.layers.float['who']; x_,y_=lo[0]+u_*C_,lo[1]+v_*C_; keep_=set()
        box={}
        for f_ in tmp.faces:
            c=f_.calc_center_median(); b_=box.setdefault(round(f_[w2],6),[1e9,1e9,-1e9,-1e9]); b_[0]=min(b_[0],c.x); b_[1]=min(b_[1],c.y); b_[2]=max(b_[2],c.x); b_[3]=max(b_[3],c.y)
        ok_={k for k,b_ in box.items() if b_[0]>x_ and b_[2]<x_+wx*C_ and b_[1]>y_ and b_[3]<y_+wy*C_}; bmesh.ops.delete(tmp,geom=[f_ for f_ in tmp.faces if round(f_[w2],6) not in ok_],context='FACES'); bmesh.ops.translate(tmp,verts=tmp.verts[:],vec=((i-u_)*C_,(j-v_)*C_,0)); z_=D.meshes.new('t'); tmp.to_mesh(z_); tmp.free(); bm.from_mesh(z_); D.meshes.remove(z_)
    base.free(); bm.to_mesh(src); bm.free(); src.update()
filled(me); filled(m2)
ob=D.objects.new('midtown',me); bpy.context.scene.collection.objects.link(ob); me.use_fake_user=True; bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/nyc.blend',compress=False); print('@ polygons',len(me.polygons),'saved',flush=True)
