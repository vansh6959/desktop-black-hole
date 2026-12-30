import bpy
D=bpy.data
for o in D.objects:
    if o.type=='MESH': print('@',o.name,'faces',len(o.data.polygons),[ (m.name,[ (n.type, (n.image.name,tuple(n.image.size)) if n.type=='TEX_IMAGE' and n.image else '') for n in m.node_tree.nodes][:9]) for m in o.data.materials if m],[x.type for x in o.modifiers])
