# a still camera on the gears, two moments, to see that teeth mesh
import sys; sys.path.insert(0,'scripts'); from base import *; S=gpu(32,960,540,.05); S.render.use_motion_blur=False; S.view_settings.exposure=1.0; o=[x for x in S.objects if x.name.startswith('giant')]
import math
for f in(20,28,34):
    S.frame_set(f); a=min(o,key=lambda x:abs(x.matrix_world.translation.y-22)+(0 if len(x.data.polygons)>300 else 1)); p=a.matrix_world.translation; cam((p.x*.35,p.y-11,p.z-6),(p.x*.8,p.y,p.z-2),24); shoot(ROOT+f'/look/tk/9{f:03d}.png')
