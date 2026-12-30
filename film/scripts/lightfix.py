# Spreads the one-frame light change at film frame 837 over 24 frames each side. Always starts from the original render, so it is safe to rerun.
import os; from PIL import Image,ImageChops,ImageStat
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); C,W=837,24
src=lambda i: Image.open(f'{R}/journey/{i-621+640:04d}.jpg').convert('RGB'); m=lambda im: ImageStat.Stat(im.convert('L')).mean[0]
r=m(src(C))/m(src(C-1)); print('light step x',round(r,2)); small=[]
for i in range(C-W,C+W):
    u=(i-(C-W)+.5)/W if i<C else (C+W-i-.5)/W; u=u*u*(3-2*u); g=r**(.5*u) if i<C else r**(-.5*u)
    im=src(i).point([min(255,round(255*(1-(1-min(1,(v/255*g)))) )) for v in range(256)]*3)
    p=f'{R}/final/{i:04d}.jpg'; os.remove(p); im.save(p,quality=97,subsampling=0); small.append(im.convert('L').resize((96,54)))
d=[round(ImageStat.Stat(ImageChops.difference(a,b)).mean[0],1) for a,b in zip(small,small[1:])]; print('changes around the step',d[W-7:W+6])
