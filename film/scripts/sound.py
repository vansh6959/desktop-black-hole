# The soundtrack: only the recordings in film/sounds, cut, slowed, filtered and placed on the picture's own events.
import numpy as np,wave,os,glob,sys
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__))); SR=48000; Z=1.3; N=int(SR*6.517)   # Z: film seconds per story second
def ss(x): x=np.clip(x,0,1); return x*x*x*(x*(6*x-15)+10)
RAW={}
def rec(i,a=0,d=None):
    if (i,a,d) in RAW: return RAW[i,a,d]
    w=wave.open(glob.glob(f'{ROOT}/sounds/*ID {i})*.wav')[0]); r,c=w.getframerate(),w.getnchannels(); w.setpos(int(a*r)); n=w.getnframes()-int(a*r); x=np.frombuffer(w.readframes(min(n,int(d*r)) if d else n),'<i2').reshape(-1,c).mean(1)/32768.; x=np.interp(np.arange(0,len(x)-1,r/SR),np.arange(len(x)),x); RAW[i,a,d]=x; return x
def loud(i,d,a=0,span=None):      # the d seconds of a recording with the most in them
    x=rec(i,a,span); k=int(d*SR); e=np.concatenate([[0],np.cumsum(x*x)]); 
    if len(x)<=k: return x
    s=int(np.argmax(e[k:]-e[:-k])); return x[max(0,s-400):s+k]
def slow(x,f): return np.interp(np.arange(0,len(x)-1,f),np.arange(len(x)),x)      # f<1: slower and deeper
def band(x,lo,hi):
    X=np.fft.rfft(x); f=np.fft.rfftfreq(len(x),1/SR); X*=1/np.sqrt(1+(lo/np.maximum(f,1))**6)/np.sqrt(1+(f/hi)**6); return np.fft.irfft(X,len(x))
def norm(x): return x/max(1e-6,np.abs(x).max())
def fade(x,a=.01,b=.08): x=x.copy(); n,m=min(len(x),int(a*SR)),min(len(x),int(b*SR)); x[:n]*=np.linspace(0,1,n); x[-m:]*=np.linspace(1,0,m)**2; return x
mix=np.zeros((2,N+SR*3)); wet=np.zeros_like(mix)
def put(x,t,g,pan=0,p1=None,send=.25):      # t in film seconds, pan -1..1 and optionally moving to p1
    i=int(t*SR); 
    if i<0: x=x[-i:]; i=0
    x=x[:mix.shape[1]-i]; p=(np.linspace(pan,pan if p1 is None else p1,len(x))+1)*np.pi/4; y=np.stack([np.cos(p),np.sin(p)])*x*g; mix[:,i:i+len(x)]+=y; wet[:,i:i+len(x)]+=y*send
boom=norm(rec('1023',0,4.4)); stone=lambda a,d: norm(loud('1022',d,a,8)); tomb=norm(loud('0580',6)); gate=norm(rec('0303')); grind=norm(loud('0683',4,12,12)); hoist=norm(rec('1133',2,14)); chain=norm(loud('0359',1.6)); door=norm(loud('0616',5)); burst=norm(rec('0148')); glass=norm(rec('0771',0,2.5))
fac=norm(loud('0749',9,60,40)); wind=norm(rec('0154',0,12)); w1=norm(loud('0572',1.3)); w2=norm(loud('0573',1.5))
T=np.arange(N)/SR/Z      # story time of every sample
# 1 the air: wind that follows how fast you are moving
go=.10+.9*ss((T-.35)/.7); x=wind[:N]; x=np.pad(x,(0,N-len(x))) if len(x)<N else x; y=band(x,60,900)*(1-go)+x*go; put(fade(y*go,.3,.02),0,.42,-.2,.3,.05); put(fade(np.roll(y,SR//3)*go,.3,.02),0,.36,.6,-.6,.05)
# 2 the city itself: a steel works slowed to a third, always underneath
x=slow(fac,.33)[:N]; put(fade(band(norm(x),28,260)*(.25+.75*ss((T[:len(x)]-.2)/2.2)),.5,.02),0,.55,0,None,.1)
x=slow(tomb,.38)[:N]; put(fade(band(norm(x),35,1200)*(.2+.8*ss((T[:len(x)]-.3)/1)),.4,.02),.1,.42,-.3,.4,.2)
# 3 the road heaves, then the yank
put(fade(slow(boom,.5),.005,.6),.16*Z,.55,0,None,.4); put(fade(band(boom,20,140),.005,1),.36*Z,1.0); put(fade(slow(burst,.7)),.37*Z,.33,.5,None,.6); put(fade(w1,.05,.3),.36*Z-.30,.75,0,-.5); put(fade(slow(stone(0,1.6),.7)),.38*Z,.6,-.3)
# 4 every time the floors shoot past each other: stone dragging, then the hard stop
for k in range(4):
    t=(.55+k*.95)*Z; s=-1 if k%2 else 1; g=(.75,.85,.9,1)[k]
    seg=tomb[int(SR*(.4+k*1.2)):][:int(SR*1.1)]; put(fade(norm(slow(seg,.82-.06*k)),.06,.2),t,.62*g,-.8*s,.8*s); put(fade(slow(grind[int(SR*(.2+k*.8)):][:int(SR*.7)],.7),.05,.2),t+.05,.30*g,.7*s,-.5*s)
    put(fade(slow(gate,.55),.004,.3),t+.60,.40*g,.5*s,None,.5); put(fade(band(slow(stone(k*5,1.0),.6),30,2500),.004,.4),t+.66,.75*g,-.4*s,None,.4); put(fade(band(slow(boom,.8),25,300),.004,.8),t+.66,.55*g)
# 5 gears: hoist ratchet speeding up and slowing with the turn, on the side it is on
for i,(sd,t0,T0) in enumerate(((1,.75,1.0),(-1,1.0,1.5),(1,1.5,1.3),(-1,1.7,1.4),(1,2.3,1.5),(-1,2.5,1.3),(-1,3.2,1.6),(1,3.3,1.4),(1,3.7,1.3))):
    n=int(T0*Z*SR); u=np.arange(n)/n; v=.35+.75*np.sin(np.pi*u)**1.5; q=np.cumsum(v)+SR*(i*1.3%8); x=np.interp(q,np.arange(len(hoist)),hoist)*np.sin(np.pi*u)**.6; put(fade(band(x,70,7000)),t0*Z,.38,sd*.75,sd*.3,.3); put(fade(slow(chain,.62),.02,.3),t0*Z-.12,.26,sd*.8,None,.4)
# 6 the walls close: a huge door, pitched far down
x=norm(band(slow(door,.36),40,1500))[:int(SR*2.6)]; put(fade(x,.7,.5),2.25*Z,.80,-.5,.5,.5); put(fade(w2,.05,.4),3.28*Z,.8,.8,-.8,.3); put(fade(band(boom,20,160),.004,1),3.05*Z,.8); put(fade(band(boom,20,160),.004,1),3.55*Z,.7); put(fade(glass),3.57*Z,.30,-.6,.4,.6)
# 7 upside down: the steel works opens up and the last breath in is the boom played backwards
x=slow(fac,.55)[-int(SR*2.2):]; put(fade(norm(x)*np.linspace(.1,1,len(x))**1.6,.2,.03),6.5-2.2,.5,0,None,.3); x=slow(boom,.9)[::-1]; x=x[-int(SR*1.9):]; put(fade(norm(x)*np.linspace(0,1,len(x))**1.2,.2,.01),6.5-1.9,.75); put(fade(w1[::-1],.1,.02),6.5-len(w1)/SR,.5,-.6,.6)
# one big space for all of it: a long tail made from the far explosion's own decay
g=np.random.default_rng(3); L=int(SR*1.9); k=np.exp(-np.arange(L)/SR*3.2); rv=np.stack([np.convolve(np.zeros(1),[0]) if 0 else np.fft.irfft(np.fft.rfft(wet[c],2**20)*np.fft.rfft(g.standard_normal(L)*k,2**20))[:wet.shape[1]] for c in(0,1)]); rv=np.stack([band(r,90,4200) for r in rv]); rv*=.45*np.sqrt((wet**2).mean()/max(1e-12,(rv**2).mean()))*2
o=(mix+rv)[:,:N]; o=np.stack([band(c,24,17000)+1.5*band(c,28,170)-.18*band(c,900,3500) for c in o])
e=np.sqrt(np.convolve((o**2).mean(0),np.hanning(int(SR*.7))/np.hanning(int(SR*.7)).sum(),'same')+1e-9); want=np.interp(np.arange(N)/SR,[0,.4,.9,2.5,4.2,5.2,6.5],[.35,.75,.8,.9,1.15,1.15,1.7]); o*=want*(e/np.median(e))**-.55
o/=np.percentile(np.abs(o),99.7)/.62; o=np.tanh(o*1.05)*.93; o[:,-int(SR*.02):]*=np.linspace(1,0,int(SR*.02))
w=wave.open(ROOT+'/city-shot-2.wav','wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(o,-1,1).T*32767).astype('<i2').tobytes()); w.close()
r=[round(20*np.log10(np.sqrt((o[:,i:i+SR//2]**2).mean())+1e-9)) for i in range(0,N-SR//4,SR//2)]; F=np.abs(np.fft.rfft(o.mean(0)))**2; f=np.fft.rfftfreq(N,1/SR); tot=F.sum()
print('loudness every half second (dB)',r,'| peak',round(float(np.abs(o).max()),2),'| squashed samples',f'{(np.abs(o)>.9).mean():.2%}'); print('energy: below 60 Hz',f'{F[f<60].sum()/tot:.0%}','60-250',f'{F[(f>=60)&(f<250)].sum()/tot:.0%}','250-2k',f'{F[(f>=250)&(f<2000)].sum()/tot:.0%}','above 2k',f'{F[f>=2000].sum()/tot:.0%}','| left/right',np.round(np.sqrt((o**2).mean(1)),3))
