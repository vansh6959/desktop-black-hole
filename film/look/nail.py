import bpy,numpy as np
D=bpy.data; rig=D.objects['you']; B=rig.data.bones; me=D.objects['you.body'].data; n=len(me.vertices); co=np.empty(n*3); me.vertices.foreach_get('co',co); co=co.reshape(-1,3); print('@ body matrix',D.objects['you.body'].matrix_local.translation, 'verts',n)
G={g.index:g.name for g in D.objects['you.body'].vertex_groups}
for b in('index_03_r','middle_03_r','thumb_03_r'):
    a=np.array(B[b].head_local); d=np.array(B[b].tail_local)-a; L=np.linalg.norm(d); d/=L; gi=[k for k,v in G.items() if v==b][0]; I=[v.index for v in me.vertices if any(g.group==gi and g.weight>.6 for g in v.groups)]; r=co[I]-a; u=r@d; q=np.linalg.norm(r-np.outer(u,d),axis=1); print('@',b,'L',round(L,4),'verts',len(I),'u',u.min().round(4),u.max().round(4),'q',q.max().round(4))
