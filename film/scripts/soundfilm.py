# Sound of the whole film. Avenue and collision mixes come in as they are; everything around them is new. Times are film seconds.
import os,sys; H=os.path.dirname(os.path.abspath(__file__)); s4=open(H+'/sound4.py').read(); src=open(H+'/sound.py').read(); LEN=1846/60
exec(src[:src.index('# 1 the air')].replace('Z=1.3; N=int(SR*6.517)','Z=1.0; N=int(SR*%f)'%LEN))
exec(s4[s4.index('def rec('):s4.index('# the fall: air')].replace("HIT=","HIT_=")); A,J,C=230/60,621/60,16.35
def stem(f,t,g,trim=.0):
    w=wave.open(ROOT+'/'+f); x=np.frombuffer(w.readframes(w.getnframes()),'<i2').reshape(-1,2).T/32768.; i=int(t*SR); x=x[:,:N-i]*g; n=int(.05*SR); x[:,:n]*=np.linspace(0,1,n); mix[:,i:i+x.shape[1]]+=x
stem('city-shot-2.wav',A,1.); stem('collision.wav',C,1.)
exec(s4[s4.index('# people: lowered')  :s4.index('def voice(')]); exec(s4[s4.index('def voice('):s4.index('for t,f,g,p in((.35,.78')])
tick=norm(rec('2816')); P1=peaks(tick,.12); bell=norm(rec('1569')); e=np.convolve(np.abs(bell),np.ones(2400)/2400,'same'); q=int(np.argmax(e>.35*e.max())); bell=bell[max(0,q-600):q+SR*3]; pend=norm(loud('3357',1.6)); wk=[norm(loud(i,1.2)) for i in('1674','2664')]
def tk(t,g,p,f=.45,send=.5): j=P1[int(t*7)%len(P1)]; c=tick[max(0,j-500):j+int(SR*.12)]; put(fade(slow(c/np.abs(c).max(),f),.002,.06),t,g,p,None,send)
def air(t0,t1,g,lo=70,hi=6000,shape=None):
    n=int((t1-t0)*SR); x=np.resize(np.concatenate([wind,wind[::-1]]),n); u=np.linspace(0,1,n); k=np.ones(n) if shape is None else np.interp(u,*shape); y=band(x,lo,hi)*k; put(fade(y,.08,.08),t0,g,-.4,.4,.05); put(fade(np.roll(y,SR//2),.08,.08),t0,g*.85,.6,-.6,.05)
def gears(t,d,g,p,o): m=int(d*SR); u=np.arange(m)/m; q=np.cumsum(.35+.8*np.sin(np.pi*u)**1.5)+SR*(o*1.7%8); put(fade(band(np.interp(q,np.arange(len(hoist)),hoist)*np.sin(np.pi*u)**.6,70,7000)),t,g,p,p*.2,.3)
# 1 the desktop: almost nothing, a clock; then it cracks, cracks again, bursts
for k in range(5): tk(.12+.45*k,.13+.03*k,.3,.8,.2)
put(fade(band(slow(boom,.35),20,120),.9,.2),.2,.16)
shard=norm(rec('0771',0,2.5))
for t,g,f in((1.08,.42,.9),(1.88,.62,.65)): put(fade(slow(shard,f),.002,.5),t,g,.2,None,.4); put(fade(band(slow(stone(0,.8),.8),60,5000),.002,.3),t,g*.7,.1,None,.3); put(fade(band(boom,20,150),.003,.8),t,g*.8)
for k in range(12): t=1.15+k*.105; j=int(R.random()*(len(shard)-SR*.2)); put(fade(shard[j:j+int(SR*.09)],.002,.05),t,.10+.015*k,R.uniform(-.8,.8),None,.3)
x=slow(burst,.8)[::-1]; x=x[-int(SR*.7):]; put(fade(norm(x)*np.linspace(0,1,len(x))**2,.1,.005),2.41-.7,.5)
put(fade(norm(rec('0148')),.001,.5),2.41,.95,.1,None,.5); put(fade(slow(burst,.5),.001,.6),2.43,.6,-.4,.4,.6); put(fade(band(boom,20,200),.002,1),2.41,1.0); put(fade(w1,.02,.3),2.40,.7,.6,-.7)
for k in range(16): t=2.55+R.random()*1.3; j=int(R.random()*(len(shard)-SR*.4)); put(fade(slow(shard[j:j+int(SR*.3)],.5+.4*R.random()),.002,.2),t,.16,R.uniform(-1,1),R.uniform(-1,1),.6)
air(2.4,A+.5,.16,shape=([0,.3,1],[.2,1,.7]))
# people on the avenue
for t,f,g,p in((A+.9,.80,.16,-.8),(A+1.6,.70,.18,.8),(A+2.9,.76,.16,-.7),(A+4.4,.68,.16,.6)): voice(t,f,g,p,-p,1)
# 2 the crossing opens: rings of stone turn against each other, sink, stand up, and you go through
air(J-.05,C+.4,.42,shape=([0,.25,.6,1],[.8,.55,.6,1])); put(fade(w2,.03,.4),J+.25,.6,-.8,.8,.3)
x=slow(tomb,.36); x=np.resize(x,int(SR*5)); put(fade(band(norm(x),32,1300)*np.interp(np.linspace(0,1,len(x)),[0,.25,.7,1],[.2,.8,1,.4]),.5,.4),J+1.3,.62,-.5,.5,.3)
x=slow(fac,.32); x=np.resize(x,int(SR*5.6)); put(fade(band(norm(x),28,260),1.2,.4),J+.6,.50,0,None,.1)
for k in range(9): t=C-4.02+.15*k+.012*k*k; put(fade(band(slow(stone(k%6,.8),.55),30,3500),.003,.35),t,.42+.02*k,(-1)**k*.6,None,.4); put(fade(slow(gate,.5+.03*k),.004,.25),t+.03,.18,(-1)**k*-.5,None,.5)
for k,(t,d,p) in enumerate(((C-3.8,1.5,-.8),(C-3.4,1.6,.8),(C-2.6,1.7,-.5),(C-2.0,1.6,.6))): gears(t,d,.36,p,k); put(fade(slow(wk[k%2],.5),.02,.25),t+.1,.34,-p,p*.2,.3)
for k in range(24): t=C-3.35+.09*k; put(fade(band(slow(stone((k*3)%7,.4),.7+.3*R.random()),60,5000),.002,.2),t,.24,R.uniform(-1,1),None,.35)
for t,g in((C-3.35,.8),(C-2.45,1.0)): put(fade(band(boom,20,170),.003,1),t,g); put(fade(slow(bell,.40),.002,1.4),t+.02,.5*g,0,None,.7)
for t,f,g,p in((C-3.0,.80,.32,-.9),(C-2.6,.70,.40,.8),(C-2.3,.75,.42,-.6),(C-1.6,.67,.40,.9),(C-1.1,.82,.36,-.9)): voice(t,f,g,p,-p)
for k in range(18): voice(C-4+R.random()*3.6,.62+R.random()*.28,.13,R.uniform(-1,1),R.uniform(-1,1),1)
t=C-4.4
while t<C: tk(t,.36,-.5 if int(t*9)%2 else .5); t+=.27
put(fade(w1,.03,.3),C-1.75,.8,-.8,.8); x=slow(burst,.9)[::-1][-int(SR*.8):]; put(fade(norm(x)*np.linspace(0,1,len(x))**2),C-.8,.3)
# 3 mirrors slam shut around you, then the whole city ticks at once
air(C+6.45,C+11.7,.30,shape=([0,.3,.9,1],[1,.6,.45,.05]))
for k in range(26): t=C+7.0+1.25*(k/26)**1.1+R.random()*.05; j=int((k*.31%1)*(len(shard)-SR*.5)); p=(-1)**k*(.3+.7*R.random()); put(fade(slow(shard[j:j+int(SR*.35)],.42+.25*R.random()),.002,.25),t,.30,p,None,.7); put(fade(slow(gate[:int(SR*.5)],.75+.4*R.random()),.002,.2),t,.16,p,None,.6)
put(fade(band(boom,20,160),.003,1),C+8.35,.9); put(fade(slow(burst,.45),.002,.8),C+8.35,.4,-.7,.7,.8)
x=np.resize(slow(fac,.25),int(SR*4)); put(fade(band(norm(x),28,300),1,.3),C+7.8,.50,0,None,.2)
for n,(st,f,g,p) in enumerate(((.50,.42,.44,-.4),(.375,.55,.30,.8),(.30,.7,.22,-.9),(.25,.9,.16,.9))):
    t=C+7.6+n*.55
    while t<C+11.35: tk(t,g,p,f,.8); p=-p; t+=st*(1-.35*(t-C-7.6)/3.8)
for k,(t,f) in enumerate(((8.4,.42),(9.2,.5),(9.95,.56),(10.6,.63),(11.05,.75))): put(fade(slow(bell,f),.004,1.2),C+t,.42,(-1)**k*.5,None,.9)
for k in range(4): gears(C+8.2+k*.75,1.5,.24,(-1)**k*.8,k+3)
for k in range(10): voice(C+7.4+R.random()*3.6,.6+R.random()*.25,.10,R.uniform(-1,1),R.uniform(-1,1),1)
# 4 one breath of nothing, then yanked out backwards; the glass comes back together
Y=C+11.78; x=slow(boom,.9)[::-1][-int(SR*1.2):]; put(fade(norm(x)*np.linspace(0,1,len(x))**1.5,.2,.005),Y-1.25,.6)
put(fade(band(boom,20,180),.003,1),Y,1.1); put(fade(w1,.01,.3),Y-.05,.95,-.3,.3); put(fade(w2,.01,.3),Y+.45,.7,.8,-.8); air(Y,C+13.55,.66,shape=([0,.2,.85,1],[.5,.9,1.2,.6])); x=np.resize(slow(tomb,.6),int(SR*1.7)); put(fade(norm(x),.1,.05),Y+.05,.5,.6,-.6)
x=norm(rec('0148'))[::-1]; x=x[-int(SR*1.3):]; e=C+13.40; put(fade(x*np.linspace(.05,1,len(x))**1.4,.2,.004),e-len(x)/SR,.9,-.6,0,.3)
for k in range(12): t=e-.9+.85*(k/12)**.8; j=int(R.random()*(len(shard)-SR*.2)); put(fade(shard[j:j+int(SR*.12)][::-1],.05,.004),t,.2,R.uniform(-.9,.9),None,.2)
put(fade(band(boom,20,120),.002,.7),e,.7); put(fade(slow(door[:int(SR*.5)],.6),.002,.2),e,.3)
for t in(e+.42,e+.85): tk(t,.12,.3,.8,.1)
b=src[src.index('# one big space'):].replace('2**20','2**21').replace('city-shot-2.wav','film.wav'); i=b.index('want=np.interp'); j=b.index('; o*=want',i)
env="want=np.interp(np.arange(N)/SR,[0,1,1.9,2.3,2.5,A,A+2,J-.3,J+1,C-3,C-.5,C+1.3,C+4,C+6.5,C+7.5,C+9,C+11.3,C+11.72,C+11.8,C+13.3,C+13.5,C+13.8,C+14.4],[.10,.14,.4,.4,1.2,.8,1.05,1.3,.8,1.15,1.1,1.2,1.35,1.45,1.1,1.1,1.0,.12,1.6,1.6,.5,.12,.05])"
exec(b[:i]+env+b[j:].replace('/SR*.02','/SR*.02'))
