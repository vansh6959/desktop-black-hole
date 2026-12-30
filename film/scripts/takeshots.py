# Draws frames of the finished take. Run on real/take.blend: -- outdir width samples noise frames (1: or 1:350 or 1:350:2 or 4,20)
import sys,os,time; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from base import *; import extras; D=bpy.data
A=sys.argv[sys.argv.index('--')+1:]; S=gpu(int(A[2]),int(A[1]),int(A[1])*9//16//2*2,float(A[3])); S.cycles.max_bounces=5; S.cycles.sample_clamp_indirect=3; S.render.image_settings.file_format='PNG'; F0=int(S.get('F0',0)); N=S['N']-F0; PH=extras.PH_N
m={}; [m.setdefault((a.name.split()[0],a.name.split()[1]),{}).__setitem__(int(a.name.split()[2][:2]),a) for a in D.meshes if len(a.name.split())==3 and a.name.split()[1]=='run' and a.name.split()[2][:2].isdigit()]
ppl=[o for o in S.objects if 'ph' in o]; q=(A[4].split(':')+['1'])[:3] if ':' in A[4] else None; FR=range(int(q[0]),int(q[1] or N+1),int(q[2] or 1)) if q else [int(x) for x in A[4].split(',')]; out=os.path.join(ROOT,A[0]); os.makedirs(out,exist_ok=True)
for f in FR:
    p=f'{out}/{f:04d}.png'
    if f>N or os.path.exists(p): continue
    a=time.time(); f_=f+F0; S.frame_set(f_); t=(f_-1)/24; X,Y=list(S['expo']),list(S['expov']); i=max(0,min(len(X)-2,sum(x<=t for x in X)-1)); w=min(max((t-X[i])/(X[i+1]-X[i]),0),1); S.view_settings.exposure=Y[i]+(Y[i+1]-Y[i])*w*w*(3-2*w)
    for o in ppl: o.data=m[o['n'],'run'][int((((f_-1)/24*o['fr']+o['ph'])%1)*PH)%PH]
    shoot(p); print('@',f,round(time.time()-a,1),'s',flush=True)
