import sys; from PIL import Image
pre=sys.argv[1]; s=Image.new('RGB',(1800,900)); B=[(150,.73,.5,1,1),(205,.73,.5,1,1),(392,0,.45,.27,1),(392,.40,.60,.85,1),(600,.73,.6,1,1),(560,.73,.5,1,1)]
for i,(f,a,b,c,d) in enumerate(B):
    try: im=Image.open(f'{pre}{f}.png').convert('RGB')
    except Exception: continue
    w,h=im.size; q=im.crop((int(a*w),int(b*h),int(c*w),int(d*h))); k=min(595/q.width,445/q.height); q=q.resize((int(q.width*k),int(q.height*k)),3); s.paste(q,(i%3*600,i//3*450))
s.save(sys.argv[2],quality=93)
