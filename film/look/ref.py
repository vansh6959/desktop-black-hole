import bpy,os,sys
R=os.getcwd(); V=sys.argv[sys.argv.index('--')+1:]; s=bpy.context.scene
for k,v in enumerate(V):
    c=bpy.data.movieclips.load(v); n=c.frame_duration; print('@',k,c.size[:],n,'frames',round(c.fps,2),'fps')
    if s.sequence_editor: s.sequence_editor_clear()
    s.sequence_editor_create().strips.new_movie('m',v,1,1)
    r=s.render; r.resolution_x,r.resolution_y,r.resolution_percentage=480,270,100; r.use_sequencer=True; s.view_settings.view_transform='Standard'; r.image_settings.file_format='JPEG'
    for i in range(30):
        s.frame_set(1+int(i*(n-1)/29)); r.filepath=os.path.join(R,'look','ref','%d_%02d.jpg'%(k,i)); bpy.ops.render.render(write_still=True)
