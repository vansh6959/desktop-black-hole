# Pulls N evenly spaced small stills out of a video: -- video outdir N width
import bpy,sys,os
v,o,n,w=sys.argv[sys.argv.index('--')+1:]; n=int(n); w=int(w); s=bpy.context.scene; q=s.sequence_editor_create(); m=q.strips.new_movie('m',v,1,1); e=m.elements[0]
print('@',os.path.basename(v),m.frame_duration,'frames',round(m.fps,2),'fps',e.orig_width,e.orig_height)
r=s.render; r.resolution_x=w; r.resolution_y=w*e.orig_height//e.orig_width; r.resolution_percentage=100; m.transform.scale_x=m.transform.scale_y=w/e.orig_width; s.view_settings.view_transform='Standard'; r.image_settings.file_format='JPEG'; r.image_settings.quality=90; s.frame_end=m.frame_duration
for k in range(n):
    f=1+int((k+.5)*m.frame_duration/n); s.frame_set(f); r.filepath=f'{o}/{int(f/m.fps*10):04d}.jpg'; bpy.ops.render.render(write_still=True)
