# Keeps every floating street and building out of the way of the person riding the slab, at every moment. Used by take.py; alone it patches real/take.blend
import bpy,sys,math; from mathutils import Vector,Matrix; import numpy as np
def run(gap=6.5,fps=24):
    D=bpy.data; S=bpy.context.scene; cam=S.camera; N=S.frame_end if S.frame_end>300 else int(S['N']); fr=list(range(int(13*fps),N+1,2)); cf=[cam.animation_data.action.fcurve_ensure_for_datablock(cam,'location',index=j) for j in range(3)]; E=np.array([[f.evaluate(k) for f in cf] for k in fr]); worst=[]; moved=0
    for e in[o for o in D.objects if o.type=='EMPTY' and o.name.startswith(('stack ','piece '))]:
        ch=[o for o in e.children if o.name.startswith(('strip','piece'))]; P=np.array([tuple(o.matrix_local@Vector(c)) for o in ch for c in o.bound_box]); lo,hi=P.min(0),P.max(0); q=np.array(e.rotation_quaternion.to_matrix()); fc=[e.animation_data.action.fcurve_ensure_for_datablock(e,'location',index=j) for j in range(3)]; L=np.array([[f.evaluate(k) for f in fc] for k in fr]); end=L[-1].copy()
        def near(L): p=(E-L)@q; d=np.maximum(np.maximum(lo-p,p-hi),0); return float(np.sqrt((d**2).sum(1)).min())
        away=(q@((lo+hi)/2)+end-E[-1]); 
        if e.name.startswith('stack '): n=q[:,0].copy(); n*=1 if n@away>=0 else -1
        else: n=away.copy()
        n[2]=0; n/=np.linalg.norm(n)+1e-9; before=near(L); flip=1; push=0.
        if before<gap:
            for push in np.arange(0,60,1.5):
                a,b=[near(end+n*push+(L-end)*s) for s in(1,-1)]
                if max(a,b)>=gap: flip=1 if a>=gap else -1; break
            for j,f in enumerate(fc):
                k=f.keyframe_points; co=np.empty(len(k)*2,'f'); k.foreach_get('co',co); co[1::2]=end[j]+n[j]*push+(co[1::2]-end[j])*flip; k.foreach_set('co',co); f.update()
            moved+=1; L=end+n*push+(L-end)*flip
        worst.append((round(near(L),1),round(before,1),e.name))
    worst.sort(); print('@ clear path: moved',moved,'of',len(worst),'| closest now (m, before, what)',worst[:4],'| smallest before',min(w[1] for w in worst),flush=True)
if __name__=='__main__': run(); bpy.ops.wm.save_mainfile(compress=False); print('@ patched',flush=True)
