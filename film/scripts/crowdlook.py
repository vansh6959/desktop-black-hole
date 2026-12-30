# How the street people look and move in the take: worn cloth with folds, living skin, and for the ones near you a smooth stride that matches the ground they cover
import bpy,os,json,math; import numpy as np; D=bpy.data; ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); from realbody import K
INFO=json.load(open(ROOT+'/people/run.json')) if os.path.exists(ROOT+'/people/run.json') else {}
SKIN=('caucasian','asian','african','body'); HAIR=('hair','bob','braid','short0','long0','ponytail','afro','eyebrow','eyelash'); DARK={'male_worksuit01':(.30,.30),'male_casualsuit03':(.55,.50),'male_casualsuit06':(.5,.5),'cortu_cargo':(.5,.55),'toigo_basic':(.35,.45),'toigo_female_suit_2':(.4,.5)}
def looks(meshes):
    done=set()
    for me in meshes:
        for m in me.materials:
            if not m or m.name in done or not m.use_nodes: continue
            done.add(m.name); k=K(m); n=m.name.lower(); L=k.p.inputs['Base Color'].links; v=k.n('ShaderNodeTexCoord').outputs['UV']
            if any(h in n for h in HAIR): k.p.inputs['Roughness'].default_value=.55; k.p.inputs['Specular IOR Level'].default_value=.3; continue
            if 'low-poly' in n or 'eye' in n: k.p.inputs['Roughness'].default_value=.12; continue
            if not L: continue
            b=L[0].from_socket; hs=k.n('ShaderNodeHueSaturation'); k.t.links.new(b,hs.inputs['Color']); c=hs.outputs[0]
            if n.endswith('.body') or n.split('.')[-1].startswith('body'):
                hs.inputs['Saturation'].default_value=.80; hs.inputs['Value'].default_value=.66; c=k.mix(k.rng(k.noise(v,34,6),.42,.72,0,.4),c,(.90,.55,.47),'MULTIPLY'); k.t.links.new(c,k.p.inputs['Base Color']); k.t.links.new(k.rng(k.noise(v,60,5),.3,.7,.38,.60),k.p.inputs['Roughness']); k.p.inputs['Subsurface Weight'].default_value=.15; k.p.inputs['Subsurface Radius'].default_value=(1,.32,.16); k.p.inputs['Subsurface Scale'].default_value=.006; k.t.links.new(k.bump(k.rng(k.cells(v,420),0,.15),.0004,.5),k.p.inputs['Normal'])
            else:
                s_,v_=next((x for a,x in DARK.items() if a in n),(.62,.62)); hs.inputs['Saturation'].default_value=s_; hs.inputs['Value'].default_value=v_; c=k.mix(k.rng(k.noise(v,6,9,.72),.46,.72,0,.55),c,(.42,.40,.38),'MULTIPLY'); k.t.links.new(c,k.p.inputs['Base Color'])
                shoe='shoe' in n or 'boot' in n; k.p.inputs['Roughness'].default_value=.45 if shoe else .88; k.p.inputs['Specular IOR Level'].default_value=.4 if shoe else .2
                if not shoe:
                    k.p.inputs['Sheen Weight'].default_value=.2; w=k.n('ShaderNodeTexNoise'); k.t.links.new(v,w.inputs['Vector']); w.inputs['Scale'].default_value=9; w.inputs['Detail'].default_value=3; w.inputs['Distortion'].default_value=2.2; rid=k.f('SUBTRACT',1.,k.f('ABSOLUTE',k.f('MULTIPLY',k.f('SUBTRACT',w.outputs[0],.5),5.)),clamp=True); old=k.p.inputs['Normal'].links; n_=k.bump(rid,.014,.75,old[0].from_socket if old else None); k.t.links.new(n_,k.p.inputs['Normal'])
    print('@ people materials',len(done),flush=True)
def smooth(o,n,freq,ph,f0,N,fps):      # this person's own stride, continuous between frames so that limbs blur
    c=o.modifiers.new('stride','MESH_CACHE'); c.cache_format='PC2'; c.filepath=f'{ROOT}/people/run_{n}.pc2'; c.interpolation='LINEAR'; c.play_mode='CUSTOM'; c.time_mode='FRAME'; c.deform_mode='OVERWRITE'; pts=[]; u=lambda f:((f-1)/fps*freq+ph)*48
    base=math.floor(u(f0)/48)*48.
    for f in range(f0,N+1):
        a=u(f)-base
        if a>=48: base+=48; pts+=[(f-.56,u(f-.56)-base+48),(f-.55,u(f-.55)-base)]
    pts=[(f0,u(f0)-math.floor(u(f0)/48)*48)]+pts+[(N,u(N)-base)]; act=o.animation_data.action; fc=act.fcurve_ensure_for_datablock(o,'modifiers["stride"].eval_frame'); fc.keyframe_points.add(len(pts)); z=np.array([(f,max(0,a)) for f,a in pts],'f').ravel(); fc.keyframe_points.foreach_set('co',z); fc.keyframe_points.foreach_set('interpolation',np.ones(len(pts),'i')); fc.update()
