# Puts the finished moves in one numbered folder, with a blink of your eyes at every change. Run with Blender's Python: -I join.py outdir dir1 dir2 ...
import sys,os,shutil,numpy as np,OpenImageIO as O
o,*D=sys.argv[1:]; shutil.rmtree(o,ignore_errors=True); os.makedirs(o); n=0; w=0
def lids(x,c):      # c: 0 open .. 1 shut
    h,wd=x.shape[:2]; Y=np.linspace(-1,1,h)[:,None]; X=np.linspace(-1,1,wd)[None]; bow=.22*(1-X*X); top=-1.35+1.62*c+bow*(-1)*(1-c); bot=1.35-1.10*c+bow*(1-c); s=.10+.10*(1-c); a=np.clip((Y-top)/s,0,1)*np.clip((bot-Y)/s,0,1); a=a*a*(3-2*a); a=a*(1-.35*c) if c<1 else a*0; return x*a[...,None]+np.array([.020,.008,.006])*(1-a[...,None])
for k,d in enumerate(D):
    F=sorted(os.listdir(d)); L=len(F); C={}
    if k: C.update({0:1,1:.72,2:.36,3:.10})
    if k<len(D)-1: C.update({L-3:.25,L-2:.7,L-1:1})
    for i,f in enumerate(F):
        n+=1; p=f'{o}/{n:04d}.jpg'
        if i not in C: shutil.copy(f'{d}/{f}',p); continue
        x=O.ImageBuf(f'{d}/{f}').get_pixels(O.FLOAT)[...,:3]; y=lids(x,C[i]); q=O.ImageOutput.create('x.jpg'); s=O.ImageSpec(x.shape[1],x.shape[0],3,'uint8'); s.attribute('CompressionQuality',96); q.open(p,s); q.write_image((np.clip(y,0,1)*255+.5).astype('u1')); q.close()
print('@ joined',n,'frames')
