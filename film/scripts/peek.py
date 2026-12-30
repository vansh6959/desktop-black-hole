import bpy,os,sys
a=sys.argv[sys.argv.index('--')+1:]; c=bpy.data.movieclips.load(os.path.abspath(a[0])); print('@ video',tuple(c.size),'frames',c.frame_duration,'fps',round(c.fps,2))
s=bpy.context.scene; q=s.sequence_editor_create(); q.strips.new_movie('v',os.path.abspath(a[0]),1,1); s.view_settings.view_transform='Standard'; r=s.render; r.resolution_x,r.resolution_y,r.resolution_percentage=1920,1080,100; r.image_settings.file_format='PNG'
for f in (1,150,301): s.frame_set(f); r.filepath=os.path.abspath(os.path.join(a[1],'v%d.png'%f)); bpy.ops.render.render(write_still=True)
