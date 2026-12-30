# Turns the downloaded scans and cars into clean, ready-to-place meshes: real/kit.blend. Front faces -Y, pavement at z=.15, wall at y=0, centred on x.
import sys,os,math; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; import numpy as np; from mathutils import Matrix,Vector; D=bpy.data
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene; M=ROOT+'/real/models/'
#      file, name, scale, biggest texture kept, pavement in front of the wall that is kept (0 = the scan has none)
B=[('aldersgate_corner_buildings','alder',1.12,8192,3.9),('sclater_street_corner_building','sclater',.66,8192,3.6),('smithfield_corner_building','smith',.52,4096,3.4),('carlton_cinema_essex_road','cinema',1.45,8192,3.6),('royal_doulton_building','doulton',.34,8192,3.0),('facade_skrivanova_8_brno','skriv',1.0,8192,0),('facade_stankova_3_brno','stank',1.1,4096,0)]
def grab(f):
    old=set(D.objects); bpy.ops.import_scene.gltf(filepath=M+f+'.glb'); bpy.context.view_layer.update(); new=[o for o in D.objects if o not in old]; ms=[o for o in new if o.type=='MESH']
    for o in ms: me=o.data; me.transform(o.matrix_world); o.parent=None; o.matrix_world=Matrix()
    if len(ms)>1:
        with bpy.context.temp_override(active_object=ms[0],object=ms[0],selected_objects=ms,selected_editable_objects=ms): bpy.ops.object.join()
    me=ms[0].data; me.use_fake_user=True; [D.objects.remove(o) for o in list(D.objects)]; return me
def co(me): a=np.empty(len(me.vertices)*3,'f'); me.vertices.foreach_get('co',a); return a.reshape(-1,3)
def keep(me,ok):        # drops every face that touches a vertex marked False
    import bmesh; b=bmesh.new(); b.from_mesh(me); b.verts.ensure_lookup_table(); bmesh.ops.delete(b,geom=[b.verts[i] for i in np.nonzero(~ok)[0]],context='VERTS'); b.to_mesh(me); b.free()
for f,n,sc,px,pave in B:
    me=grab(f); me.name=n; v=co(me)*sc; top=v[:,2].max(); h=top-v[:,2].min(); up=v[v[:,2]>v[:,2].min()+h*(.45 if n!='cinema' else .55)]; xs=up[:,0]
    wall=np.percentile(up[:,1],2.5) if n in('skriv','stank') else np.percentile(up[np.abs(xs-np.median(xs))<np.ptp(xs)*.3][:,1],4)
    if pave: q=v[(v[:,1]<wall-1.2)&(v[:,2]<v[:,2].min()+h*.35)]; hist,e=np.histogram(q[:,2],120); g=e[hist.argmax()]+.0
    else: g=v[:,2].min()+.12
    v[:,1]-=wall; v[:,2]+=.17-g; lo,hi=np.percentile(v[:,0],[.3,99.7]); v[:,0]-=(lo+hi)/2
    me.vertices.foreach_set('co',v.astype('f').ravel()); me.update()
    keep(me,(v[:,2]>-.12)&(v[:,1]>(-pave if pave else -2.5)))
    for s in me.materials:
        N=s.node_tree; im=[x for x in N.nodes if x.type=='TEX_IMAGE' and x.image]; col=[x for x in im if x.image.colorspace_settings.name=='sRGB']; nor=[x for x in im if any(l.to_node.type=='NORMAL_MAP' for l in x.outputs[0].links)]; I=col[0].image if col else None; J=nor[0].image if nor else None
        for i in(I,J):
            if i and max(i.size)>px: i.scale(px,px*i.size[1]//i.size[0]); i.pack()
        N.nodes.clear(); a=N.nodes.new; L=N.links.new; o=a('ShaderNodeOutputMaterial'); p=a('ShaderNodeBsdfPrincipled'); L(p.outputs[0],o.inputs[0]); t=a('ShaderNodeTexImage'); t.image=I; hs=a('ShaderNodeHueSaturation'); hs.inputs['Saturation'].default_value=.86; hs.inputs['Value'].default_value=.78; L(t.outputs[0],hs.inputs['Color']); L(hs.outputs[0],p.inputs['Base Color'])
        # dark, bluish photo pixels are mostly window glass: make them shine a little. Everything else stays rough stone.
        bw=a('ShaderNodeRGBToBW'); L(t.outputs[0],bw.inputs[0]); r=a('ShaderNodeMapRange'); r.inputs[1].default_value=.012; r.inputs[2].default_value=.09; r.inputs[3].default_value=.32; r.inputs[4].default_value=.88; L(bw.outputs[0],r.inputs[0]); L(r.outputs[0],p.inputs['Roughness'])
        if J: tn=a('ShaderNodeTexImage'); tn.image=J; nm=a('ShaderNodeNormalMap'); L(tn.outputs[0],nm.inputs[1]); L(nm.outputs[0],p.inputs['Normal'])
        else: bu=a('ShaderNodeBump'); bu.inputs['Strength'].default_value=.35; bu.inputs['Distance'].default_value=.02; L(bw.outputs[0],bu.inputs['Height']); L(bu.outputs[0],p.inputs['Normal'])
    w=co(me); print('@',n,'wide',round(float(np.ptp(w[:,0])),1),'deep',round(float(np.ptp(w[:,1])),1),'tall',round(float(w[:,2].max()),1),'faces',len(me.polygons),flush=True)
for f,n,sc,rot in(('1997_mercedes_c-class_w202','merc',.01,0),('2009_skoda_superb','skoda',.9,90)):
    me=grab(f); me.name=n; me.transform(Matrix.Rotation(math.radians(rot),4,'Z')@Matrix.Scale(sc,4)); v=co(me); v-=np.array([(v[:,0].min()+v[:,0].max())/2,(v[:,1].min()+v[:,1].max())/2,v[:,2].min()]); me.vertices.foreach_set('co',v.ravel()); me.update()
    mi=np.empty(len(me.polygons),'i'); me.polygons.foreach_get('material_index',mi); ar=np.empty(len(me.polygons),'f'); me.polygons.foreach_get('area',ar)
    print('@',n,[round(float(x),2) for x in np.ptp(v,axis=0)],'front half taller?',[round(float(v[(v[:,0]>1.2)][:,2].max()),2),round(float(v[(v[:,0]<-1.2)][:,2].max()),2)],[(m.name,round(float(ar[mi==i].sum()),1)) for i,m in enumerate(me.materials)],flush=True)
bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/kit.blend',compress=False)
