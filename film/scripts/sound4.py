# Soundtrack of the collision: the same recordings and mixer as the avenue, plus clockwork and a crowd. Times are film seconds.
import os,sys; src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'sound.py')).read(); a=src.index('# 1 the air'); b=src.index('# one big space'); exec(src[:a].replace('Z=1.3','Z=1.0'))
def rec(i,a=0,d=None):      # also reads 24-bit files
    if (i,a,d) in RAW: return RAW[i,a,d]
    w=wave.open(glob.glob(f'{ROOT}/sounds/*ID {i})*.wav')[0]); r,c,b=w.getframerate(),w.getnchannels(),w.getsampwidth(); n=w.getnframes(); w.setpos(min(n-1,int(a*r))); raw=w.readframes(int(d*r) if d else n)
    if b==3: q=np.frombuffer(raw,np.uint8).reshape(-1,3).astype(np.int32); x=((q[:,0]<<8|q[:,1]<<16|q[:,2]<<24)>>8)/8388608.
    else: x=np.frombuffer(raw,'<i2')/32768.
    x=x.reshape(-1,c).mean(1); x=np.interp(np.arange(0,len(x)-1,r/SR),np.arange(len(x)),x); RAW[i,a,d]=x; return x
R=np.random.default_rng(5); T=np.arange(N)/SR; HIT=((1.25,.75),(2.75,.9),(4.15,1.0),(5.3,1.25))
def peaks(x,gap):      # where the single ticks are
    e=np.convolve(np.abs(x),np.ones(240)/240,'same'); out=[]
    for i in np.argsort(-e):
        if all(abs(i-j)>gap*SR for j in out): out.append(i)
        if len(out)>=12: break
    return out
# the fall: air rushing past, strongest while you drop
go=.35+.65*np.interp(T,[0,1,2.4,3.6,6.5],[.35,.9,1,.6,.7]); x=wind[:N]; x=np.pad(x,(0,max(0,N-len(x)))); y=band(x,70,6000); put(fade(y*go,.05,.02),0,.40,-.3,.4,.05); put(fade(np.roll(y,SR//2)*go,.05,.02),0,.34,.6,-.6,.05)
# steel and stone under everything, growing
x=slow(fac,.30)[:N]; put(fade(band(norm(x),28,260)*(.35+.65*ss(T[:len(x)]/4)),.05,.02),0,.50,0,None,.1); x=slow(tomb,.34)[:N]; put(fade(band(norm(x),35,1100)*(.3+.7*ss(T[:len(x)]/2)),.05,.02),0,.45,-.4,.4,.2)
# the four slams: stone, steel gate, far explosion, and a giant clock striking
bell=norm(rec('1569')); e=np.convolve(np.abs(bell),np.ones(2400)/2400,'same'); s=int(np.argmax(e>.35*e.max())); bell=bell[max(0,s-600):s+SR*3]
for k,(t,g) in enumerate(HIT):
    put(fade(band(boom,20,170),.003,1),t,1.0*g); put(fade(band(slow(boom,.7),25,420),.003,1),t+.02,.6*g,.3); put(fade(band(slow(stone(k*4,1.2),.55),30,3000),.003,.5),t,.85*g,-.5+.3*k,None,.4); put(fade(slow(gate,.42+.04*k),.003,.5),t+.03,.42*g,.6-.4*k,None,.6); put(fade(slow(bell,.42),.002,1.4),t+.02,.55*g,0,None,.7); put(fade(slow(burst,.6)),t+.05,.20*g,(-1)**k*.6,None,.6)
    seg=tomb[int(SR*(.3+k*1.1)):][:int(SR*1.3)]; put(fade(norm(slow(seg,.8-.06*k)),.25,.15),t-.95,.55*g,-.8*(-1)**k,.7*(-1)**k)
# clockwork: one real tick at a time, faster and faster, huge and close; the ratchet and the winding key turn the floors
tick=norm(rec('2816')); sw=norm(rec('2137')); pend=norm(rec('3357')); P1=peaks(tick,.12); t=.10; i=0
while t<6.4:
    j=P1[i%len(P1)]; c=tick[max(0,j-500):j+int(SR*.12)]; put(fade(slow(c/np.abs(c).max(),.45 if i%2 else .38),.002,.06),t,.46,-.5 if i%2 else .5,None,.5); t+=max(.10,.42-.055*t); i+=1
for t,g,p in((.0,.40,-.5),(1.5,.45,.6),(3.0,.5,-.6),(4.5,.55,.5)): x=norm(loud('3357',1.6)); put(fade(slow(x,.55),.03,.4),t,g,p,-p,.4)
for t,i_,f,g,p in((.3,'1674',.6,.36,.7),(1.55,'2664',.5,.40,-.7),(2.95,'1674',.45,.42,.6),(4.4,'2664',.55,.46,-.5)): put(fade(slow(norm(loud(i_,1.2)),f),.02,.25),t,g,p,p*.2,.3)
for n,(t,d,p) in enumerate(((.7,1.3,-.8),(1.9,1.4,.8),(3.2,1.5,-.7),(4.6,1.6,.7))):
    m=int(d*SR); u=np.arange(m)/m; q=np.cumsum(.35+.8*np.sin(np.pi*u)**1.5)+SR*(n*1.7%8); put(fade(band(np.interp(q,np.arange(len(hoist)),hoist)*np.sin(np.pi*u)**.6,70,7000)),t,.34,p,p*.2,.3)
put(fade(slow(norm(loud('3362',4)),.5),.05,1),4.15,.34,0,None,.8)
# people: lowered so they sound grown up, many voices, thrown past you, and louder with every slam
V=[norm(loud(i_,min(2.2,len(rec(i_))/SR-.05))) for i_ in('1148','1149','1150')]
def voice(t,f,g,p0,p1,far=0):
    x=slow(V[int(R.integers(3))],1)[int(R.random()*SR*.5):]; n=len(x); u=np.arange(n)/n; q=np.cumsum(f*(1.10-.22*ss((u-.35)/.4))); q=q[q<n-1]; x=np.interp(q,np.arange(n),x); x=band(x,180,2600 if far else 6500); put(fade(x*np.hanning(len(x))**.4,.04,.4),t,g,p0,p1,.9 if far else .45)
for t,f,g,p in((.35,.78,.34,-.9),(1.35,.70,.40,.9),(1.75,.84,.30,-.6),(2.85,.74,.44,-.9),(3.2,.66,.34,.8),(4.25,.80,.42,.9),(4.7,.71,.36,-.8),(5.35,.76,.42,.6)): voice(t,f,g,p,-p)
for k in range(26): t=float(np.clip(R.choice([.2,1.35,2.85,4.25,5.35],p=[.1,.2,.22,.24,.24])+R.random()*.8,0,5.9)); voice(t,.62+R.random()*.28,.10+.018*t,R.uniform(-1,1),R.uniform(-1,1),1)
x=norm(rec('2981',2,9))[:N]; put(fade(band(slow(x,.8)[:N],150,2400)*np.interp(np.arange(min(N,int(len(x)/.8)))/SR,[0,1.2,3,6.5],[.1,.35,.8,1])[:len(slow(x,.8)[:N])],.1,.05),0,.24,-.4,.4,.6)
x=norm(rec('3411',0,6)); x=slow(x,.82)[:int(SR*4.4)]; put(fade(band(x,300,1800),.8,.3),1.9,.085,.7,-.3,1.0)
# out: the whole machine drawn backwards into the next scene
x=slow(boom,.9)[::-1][-int(SR*1.6):]; put(fade(norm(x)*np.linspace(0,1,len(x))**1.3,.2,.01),6.5-1.6,.7); put(fade(w1[::-1],.1,.02),6.5-len(w1)/SR,.45,.6,-.6)
tail=src[b:].replace('city-shot-2.wav','collision.wav'); i=tail.index('want=np.interp'); j=tail.index('; o*=want',i); exec(tail[:i]+'want=np.interp(T,[0,.5,1.25,2.7,4.1,5.3,6.5],[.7,.7,.95,1.0,1.15,1.35,1.5])'+tail[j:])
