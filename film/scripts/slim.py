# Makes real/kit.blend light enough for 16 GB: fewer triangles, 4K photos, 4K sky -> real/kit_slim.blend
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; D=bpy.data
bpy.ops.wm.open_mainfile(filepath=ROOT+'/real/kit.blend'); C=bpy.context.scene.collection
for n,k in dict(alder=230e3,sclater=260e3,smith=160e3,cinema=170e3,doulton=280e3,merc=330e3,skoda=280e3).items():
    me=D.meshes[n]; o=D.objects.new('t',me); C.objects.link(o); m=o.modifiers.new('d','DECIMATE'); m.ratio=min(1,k/len(me.polygons)); g=bpy.context.evaluated_depsgraph_get(); new=D.meshes.new_from_object(o.evaluated_get(g),depsgraph=g); D.objects.remove(o); D.meshes.remove(me); new.name=n; new.use_fake_user=True; print('@',n,len(new.polygons),flush=True)
for i in D.images:
    if i.size[0]>4096: i.scale(4096,4096*i.size[1]//i.size[0]); i.pack()
s=D.images.load(ROOT+'/real/sky/urban_street_04_8k.hdr'); s.scale(4096,2048); s.filepath_raw=ROOT+'/real/sky/sky4k.hdr'; s.file_format='HDR'; s.save(); D.images.remove(s)
bpy.ops.outliner.orphans_purge(do_recursive=True); bpy.ops.wm.save_as_mainfile(filepath=ROOT+'/real/kit_slim.blend'); print('@ images',[(i.name[:18],i.size[0]) for i in D.images if i.size[0]>2048])
