import sys; from PIL import Image
pre=sys.argv[1]; F=[int(x) for x in sys.argv[3].split(',')]; s=Image.new('RGB',(1600,450*((len(F)+1)//2)))
for i,f in enumerate(F):
    try: s.paste(Image.open(f'{pre}{f}.png').convert('RGB').resize((800,450)),(i%2*800,i//2*450))
    except Exception as e: print(e)
s.save(sys.argv[2],quality=93)
