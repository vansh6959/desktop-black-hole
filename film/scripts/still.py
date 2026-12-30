import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); import bpy; from base import *
gpu(160,1920,1080,0.015); sky(math.radians(float(os.environ.get('SKY','115'))),float(os.environ.get('SUN','1')))
S=bpy.context.scene; S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=float(os.environ.get('EXP','0.3'))
V={'street':((0.6,-2,1.7),(-0.4,40,5.2),24,0.02),'wall':((3.0,10,3.4),(-10.5,17,7.5),28,0.1),'up':((-2,4,1.6),(3,22,17),18,-0.12)}
for k in sys.argv[sys.argv.index('--')+1:]: a,t,l,r=V[k]; cam(a,t,l,r); shoot(ROOT+'/look/'+k+'.png')
