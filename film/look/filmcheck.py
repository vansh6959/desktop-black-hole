import glob
from PIL import Image,ImageChops,ImageStat
F=sorted(glob.glob('mirrorfull/*.jpg')); prev=None; D=[]; M=[]
W=Image.new('RGB',(6*320,5*180)); pick=[int(i*(len(F)-1)/29) for i in range(30)]
for i,f in enumerate(F):
    im=Image.open(f).convert('RGB').resize((320,180)); g=im.convert('L')
    M.append(ImageStat.Stat(g).mean[0])
    if prev: D.append((ImageStat.Stat(ImageChops.difference(g,prev)).mean[0],i))
    prev=g
    if i in pick:
        k=pick.index(i); W.paste(im,(k%6*320,k//6*180))
W.save('look/film2.jpg',quality=88)
print('frames',len(F),'biggest changes',[(i,round(d,1)) for d,i in sorted(D)[-14:]])
print('frozen',[i for d,i in D if d<.05][:20]); print('dark',[i for i,m in enumerate(M) if m<8])
