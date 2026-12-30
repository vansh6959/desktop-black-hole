# what is under a pixel: -- frame x y [x y ...] (0..1 across, down)
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from throw import *
from mathutils import Vector
a=[float(v) for v in sys.argv[sys.argv.index('--')+1:]]; setup(960,540,1,1); r=Rig(); r.pose(a[0]/FPS*SPEED); dg=bpy.context.evaluated_depsgraph_get(); D.objects['air'].hide_viewport=True; dg.update(); C=S.camera; fr=[C.matrix_world@v for v in C.data.view_frame(scene=S)]; o=C.matrix_world.translation
for x,y in zip(a[1::2],a[2::2]):
    p=fr[3].lerp(fr[0],x).lerp(fr[2].lerp(fr[1],x),y); at=o.copy(); d=(p-o).normalized()
    for _ in range(2):
        hit,loc,n,i,ob,M=S.ray_cast(dg,at,d)
        if not hit: print('@',x,y,'sky'); break
        me=ob.data; ln=(M.inverted().to_3x3()@n).normalized(); L=M.inverted()@loc; k=r.c.o.index(ob.original) if ob.original in r.c.o else -1; print('@',x,y,me.name,me.materials[me.polygons[i].material_index].name,'dist',round((loc-o).length),'own normal',[round(v,1) for v in ln],'own point',[round(v,1) for v in L],'rest',r.c.P[k].round(0) if k>=0 else '','floor',ob.original.get('f'),'bulk',ob.original.get('bulk')); at=loc+d*.05
