import bpy,os,sys
a=sys.argv[sys.argv.index('--')+1:]; R=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); d=os.path.join(R,a[0]); F=sorted(f for f in os.listdir(d) if f.endswith(('.png','.jpg'))); s=bpy.context.scene
q=s.sequence_editor_create(); st=q.strips; i=st.new_image('shot',os.path.join(d,F[0]),1,1); [i.elements.append(f) for f in F[1:]]
s.frame_start,s.frame_end=1,len(F); r=s.render; r.fps=int(os.environ.get('FPS','60')); w,h=bpy.data.images.load(os.path.join(d,F[0])).size; r.resolution_x,r.resolution_y,r.resolution_percentage=w,h//2*2,100; s.view_settings.view_transform='Standard'; r.use_sequencer=True
if hasattr(r.image_settings,'media_type'): r.image_settings.media_type='VIDEO'
r.image_settings.file_format='FFMPEG'; r.ffmpeg.format='MPEG4'; r.ffmpeg.codec='H264'; r.ffmpeg.constant_rate_factor='MEDIUM'; r.ffmpeg.ffmpeg_preset='GOOD'; r.ffmpeg.gopsize=30; r.filepath=os.path.join(R,a[1]); (q.strips.new_sound('s',os.path.join(R,a[2]),2,1),setattr(r.ffmpeg,'audio_codec','AAC'),setattr(r.ffmpeg,'audio_bitrate',320),setattr(r.ffmpeg,'audio_mixrate',48000)) if len(a)>2 else 0; bpy.ops.render.render(animation=True); print('@ frames',len(F))
