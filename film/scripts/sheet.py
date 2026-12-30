import glob,sys; from PIL import Image,ImageDraw
d,o,c,w=sys.argv[1],sys.argv[2],int(sys.argv[3]),int(sys.argv[4]); L=sorted(glob.glob(d+'/*.[pj][np]g')); h=w*9//16; s=Image.new('RGB',((w+4)*c,(h+4)*((len(L)+c-1)//c)))
for i,p in enumerate(L): s.paste(Image.open(p).convert('RGB').resize((w,h),Image.LANCZOS),(i%c*(w+4),i//c*(h+4))); ImageDraw.Draw(s).text((i%c*(w+4)+6,i//c*(h+4)+4),p[-8:-4],fill=(255,255,0))
s.save(o)
