import bpy,os
R=os.getcwd(); v=os.path.join(R,'mirror-dimension-2.mp4'); s=bpy.context.scene; s.render.fps=24
c=bpy.data.movieclips.load(v); print('@ film',c.size[:],c.frame_duration,'frames',round(c.fps,2),'fps')
q=s.sequence_editor_create().strips; m=q.new_movie('m',v,1,1); a=q.new_sound('a',v,2,1); print('@ sound length',a.frame_final_duration)
s.frame_start,s.frame_end=1,480; r=s.render; r.resolution_x,r.resolution_y,r.resolution_percentage=1920,1080,100; r.use_sequencer=True; s.view_settings.view_transform='Standard'
if hasattr(r.image_settings,'media_type'): r.image_settings.media_type='VIDEO'
r.image_settings.file_format='FFMPEG'; f=r.ffmpeg; f.format='MPEG4'; f.codec='H264'; f.constant_rate_factor='NONE'; f.video_bitrate=9500; f.maxrate=12000; f.minrate=0; f.buffersize=16000; f.gopsize=48; f.audio_codec='AAC'; f.audio_bitrate=192; f.audio_mixrate=48000
r.filepath=os.path.join(R,'mirror-dimension-2-phone.mp4'); bpy.ops.render.render(animation=True); print('@ phone copy done')
