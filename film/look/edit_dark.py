import shutil; shutil.copy('scripts/take.py','look/take_puzzle.py')
def edit(p):
    global t,path; path=p; t=open(p).read()
def r(a,b,c=1):
    global t; assert t.count(a)==c,(path,t.count(a),a[:80]); t=t.replace(a,b)
def save(): open(path,'w').write(t)
edit('scripts/nyc.py')
r("me.update(calc_edges=True); me.validate()","at=me.attributes.new('bld','FLOAT','FACE'); at.data.foreach_set('value',np.concatenate([wb,tb,bx[:,6].astype(int).repeat(5)]).astype('f')); me.update(calc_edges=True); me.validate()"); save()
edit('scripts/take.py')
r("me.attributes['who'].data.foreach_get('value',who)","me.attributes['bld'].data.foreach_get('value',who)")
r("kill=ins|(np.isin(who,np.unique(who[ins&(mi!=3)]))&(mi!=3))","kill=ins|np.isin(who,np.unique(who[ins]))")
r("# ================= the slab that lifts you","""def solid(me):      # pieces that never bend still need to know where their own stone and tarmac sit
    co=np.empty(len(me.vertices)*3,'f'); me.vertices.foreach_get('co',co); a=me.attributes.get('rest') or me.attributes.new('rest','FLOAT_VECTOR','POINT'); a.data.foreach_set('vector',co); return me
# ================= the slab that lifts you""")
r("o=D.objects.new('slab',SL_)","solid(SL_); o=D.objects.new('slab',SL_)")
r("def glide(o,M,frm,t0,d):","solid(RG)\ndef glide(o,M,frm,t0,d):")
r("for i in range(54):      #","[solid(m) for m in CH.values()]\nfor i in range(54):      #")
r("def ride(name,me,x,y,z,rot,v=0,fix=None): o=D.objects.new(name,me); C.objects.link(o); animate(o,lambda t:FM(y+v*t,t)@Tr((x,0,z))@(Ro(rot,'Z') if fix is None else fix)); return o","""def ride(name,me,x,y,z,rot,v=0,fix=None):
    o=D.objects.new(name,me); C.objects.link(o); W_=Y1-Y0; at_=lambda t:Y0+(y+v*t-Y0)%W_; animate(o,lambda t:FM(at_(t),t)@Tr((x,0,z))@(Ro(rot,'Z') if fix is None else fix))
    if v:      # driving round again: unseen for the instant it goes from one end to the other
        for i in range(1,len(TT)):
            if abs(at_(TT[i])-at_(TT[i-1]))>W_/2:
                for f,h_ in((i-2,False),(i-1,True),(i,True),(i+1,False)):
                    if f>=0: o.hide_render=h_; o.keyframe_insert('hide_render',frame=f)
    return o""")
r("[v*1.25 for v in FO.AIR]","[v*.95 for v in FO.AIR]")
r("h+2.8,14.,17.5,28.]","h+2.8,14.,16.,18.5,28.]"); r("1.25,.75,.10,.05]","1.25,.55,-.35,-.85,-.95]")
i=t.index("58,6,-46,-12,10,2,6,14])"); r("58,6,-46,-12,10,2,6,14])","58,6,-46,-12,8,-2,1,4])"); save(); print('ok')
