# Joins opening + journey + landing into film/final, 1846 numbered frames, then reports sudden jumps between neighbours.
import os; from statistics import median; from PIL import Image,ImageChops,ImageStat; mean=lambda im: ImageStat.Stat(im).mean[0]
R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); out=R+'/final'; os.makedirs(out,exist_ok=True); L=[('opening',k) for k in range(770,1391)]+[('journey',k) for k in range(640,1835)]+[('journey',1834)]*30
op=lambda d,k: Image.open(f'{R}/{d}/{k:04d}.jpg').convert('RGB'); n=len(L); desk=Image.open(R+'/landing/1845.png').convert('RGB'); first=op('journey',640); J=[]; pr=None
for i,(d,k) in enumerate(L):
    p=f'{out}/{i:04d}.jpg'; g=1752+i-(n-94)
    if os.path.exists(p): os.remove(p)
    if g>=1752: a=op(d,k); s=Image.open(f'{R}/landing/{g:04d}.png').convert('RGBA'); a.paste(s,(0,0),s); a.save(p,quality=97,subsampling=0)
    elif i<36: u=i/36; Image.blend(desk,op(d,k),u*u*(3-2*u)).save(p,quality=97,subsampling=0)
    elif d=='opening' and k>=1382: Image.blend(op(d,k),first,((k-1381)/10)**1.5).save(p,quality=97,subsampling=0)
    else: os.link(f'{R}/{d}/{k:04d}.jpg',p)
    q=Image.open(p).convert('L').resize((96,54)); J.append((0 if pr is None else mean(ImageChops.difference(q,pr)),i,mean(q))); pr=q
v=[j[0] for j in J]; print('frames',n,'typical change',round(median(v),1)); print('stands out (change, frame, seconds):',[(round(v[i],1),i,round(i/60,2)) for i in range(2,n-2) if v[i]>2.2*median(v[max(1,i-6):i+7])+2][:25]); print('darkest',sorted((round(j[2]),j[1]) for j in J)[:3])
