# Film finish: glow around bright light, colour, darker corners, grain. Run with Blender's Python: -I post.py indir outdir
import sys,os,numpy as np,OpenImageIO as O; from concurrent.futures import ThreadPoolExecutor as P
a,b=sys.argv[1:3]; os.makedirs(b,exist_ok=True)
def blur(im,s): B=O.ImageBuf(im.astype('f')); r=O.ImageBufAlgo.resample(B,interpolate=True,roi=O.ROI(0,im.shape[1]//8,0,im.shape[0]//8,0,1,0,3)); r=O.ImageBufAlgo.convolve(r,O.ImageBufAlgo.make_kernel('gaussian',s,s)); return O.ImageBufAlgo.resize(r,'triangle',roi=O.ROI(0,im.shape[1],0,im.shape[0],0,1,0,3)).get_pixels(O.FLOAT)
def one(f):
    x=O.ImageBuf(a+'/'+f).get_pixels(O.FLOAT)[...,:3]; h,w=x.shape[:2]; l=x**2.2; hi=np.clip(l-.62,0,None); l=l+blur(hi,9*w/1920+2)*.35+blur(hi,33*w/1920+3)*.45; x=np.clip(l,0,None)**(1/2.2); y=x.mean(2,keepdims=True); x=y+(x-y)*1.08
    x=x+np.array([-.012,.002,.014])*(1-np.clip(y*2.2,0,1))+np.array([.022,.006,-.018])*np.clip(y*1.6-.6,0,1); x=np.clip(x,0,1.2); x=np.where(x<.5,.5*(2*np.clip(x,0,None))**1.12,1-.5*(2*np.clip(1-x,0,None))**1.12)
    Y,X=np.mgrid[-1:1:h*1j,-1:1:w*1j]; x=x*(1-.24*np.clip((X*X+Y*Y*.8)/1.8,0,1)[...,None]**1.4); r=np.random.default_rng(int(''.join(c for c in f if c.isdigit()))); g=r.normal(0,.017,(h,w,1))+r.normal(0,.005,(h,w,3)); x=x+g*(1-.55*x)
    o=O.ImageOutput.create('x.jpg'); s=O.ImageSpec(w,h,3,'uint8'); s.attribute('CompressionQuality',96); o.open(b+'/'+f[:-4]+'.jpg',s); o.write_image((np.clip(x,0,1)*255+.5).astype('u1')); o.close()
with P(4) as p: list(p.map(one,sorted(f for f in os.listdir(a) if f.endswith('.png'))))
print('@ finished',len(os.listdir(b)))
