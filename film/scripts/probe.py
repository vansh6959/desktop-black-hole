import bpy,sys,os
p=os.path.abspath(sys.argv[-1]); s=bpy.context.scene; q=s.sequence_editor_create()
m=q.strips.new_movie('m',p,1,1); print('PROBE video',m.frame_duration,m.fps,m.elements[0].orig_width,m.elements[0].orig_height)
a=q.strips.new_sound('a',p,2,1); print('PROBE audio frames at',s.render.fps,'fps:',a.frame_duration,a.sound.samplerate,a.sound.channels)
