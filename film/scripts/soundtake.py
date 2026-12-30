# Sound of the one take, heard from inside your head: few sounds, big contrast. Recordings from film/sounds plus a low score made from scratch. Writes take.wav
import os; HERE=os.path.dirname(os.path.abspath(__file__)); s4=open(HERE+'/sound4.py').read(); src=open(HERE+'/sound.py').read(); __file__=os.path.join(HERE,'sound.py'); import json,re; PRE=2.; LEN=27.54; H=9.66; SLIP=4.65
exec(src[:src.index('# 1 the air')].replace('Z=1.3','Z=1.0').replace('6.517',str(LEN+PRE))); exec(s4[s4.index('def rec('):s4.index('R=np.random')]); exec(s4[s4.index('def peaks('):s4.index('# the fall')]); R=np.random.default_rng(7); T=np.arange(N)/SR-PRE; put_=put
def put(x,t,*a,**k): return put_(x,t+PRE,*a,**k)
def loop(x,n):
    w=SR//2; r=np.sqrt(np.linspace(0,1,w)); o=x.copy()
    while len(o)<n: y=x.copy(); y[:w]*=r; o[-w:]*=r[::-1]; o=np.concatenate([o[:-w],o[-w:]+y[:w],y[w:]])
    return o[:n]
I=lambda x,y:np.interp(T,x,y)
# --- the street before anything happens, and wind that follows how fast you really move
put(band(loop(norm(rec('2981',2,9)),N),160,1400)*I([-2,-1.6,1.5,2.6,5],[0,.8,.8,.3,0]),-PRE,.05,-.4,.4,.5)
speed=I([0,1.8,3.6,4.6,5,6,7,8,9,H-.05,H,H+.3,12.8,16,20,24,LEN],[.16,.18,.07,.08,.16,.32,.55,.8,.98,1,.05,.06,.07,.24,.42,.36,.30]); y=loop(wind,N); put(band(y,120,900)*speed**.8,-PRE,.34,-.3,.2,.05); put(np.roll(band(y,700,5200),SR*2)*speed**2,-PRE,.38,.4,-.3,.05)
# --- your feet, your breath, your heart
sv=lambda t:np.interp(t,[0,1.8,2.8,3.6,4.3,4.7],[3.8,4.3,2.7,1.1,.9,1.5]); ph=0; k=0
for i in range(int(6.6*200)):
    t=i/200-PRE; ph+=(1.35+.38*sv(t))/200
    if ph>k: k+=1; g=.35+.13*sv(t); s=stone((k*3)%8,.35); j=int(np.argmax(np.abs(s))); s=s[max(0,j-60):][:int(.13*SR)]; put(fade(band(norm(s),350,5200),.001,.09),t,.17*g,.12*(-1)**k,None,.18); put(fade(band(norm(boom[:int(.2*SR)]),50,190),.004,.15),t,.34*g,.1*(-1)**k,None,.05)
def breath(t,d,g,out,rough=0):
    n=int(d*SR); u=np.arange(n)/n; e=(np.sin(np.pi*u**(.55 if out else .8)))**1.5; x=R.standard_normal(n); lo=(420,1150,2500) if out else (700,1700,3300); y=sum(band(x,c*.82,c*1.18)*a for c,a in zip(lo,(1,.55,.28))); y=norm(y)*e
    if rough: q=np.cumsum(rough*(1.1-.35*u))/SR; y=y*.55+.6*e*band(((q%1)*2-1)*(1+.15*x),200,1900)
    put(fade(y,.02,.05),t,g,0,None,.03)
t=-1.7
while t<4.2: breath(t,.26,.050,0); breath(t+.31,.30,.065,1); t+=.70 if t<2.6 else .95
breath(4.50,.18,.13,0); breath(4.72,.34,.12,1,165)               # you slip: gasp and grunt
for a,g in((5.7,.06),(6.6,.07),(7.5,.08),(8.4,.09)): breath(a,.24,g,0); breath(a+.3,.36,g,1,0)
breath(9.35,.22,.13,0); breath(H+.02,.22,.17,1,120)
for a in(H+.95,H+1.85,H+2.8,H+3.75): breath(a,.45,.10,0); breath(a+.5,.42,.11,1)
for a in(14.6,16.4,18.6,21.2,24.0): breath(a,.55,.075,0); breath(a+.62,.55,.075,1)
def beat(t,g): b=lambda f,d:np.sin(2*np.pi*np.cumsum(f*np.exp(-np.arange(int(d*SR))/SR*9)+32)/SR)*np.exp(-np.arange(int(d*SR))/SR*17); put(b(48,.3),t,g,0,None,.02); put(b(40,.26),t+.17,g*.65,0,None,.02)
t=2.4
while t<4.5: beat(t,.16+.05*(t-2.4)); t+=.62
t=H+.55
while t<LEN-.5: beat(t,.42*np.exp(-(t-H)*.12)); t+=.66
# --- the street bending: one enormous slow groan that rises in pitch as the curve closes, not a pile of effects
def bent(x,rate): q=np.cumsum(rate); q=q[q<len(x)-1]; return np.interp(q,np.arange(len(x)),x)
n=int(8.2*SR); u=np.arange(n)/n; g_=norm(loop(band(door,60,2600),n)); x=bent(g_,.20+.22*u); put(fade(band(norm(x),30,900)*np.interp(np.linspace(0,1,len(x)),[0,.12,.45,.8,1],[0,.45,.8,1,.2]),.6,.5),1.45,.34,-.3,.3,.45)
n=int(8.0*SR); x=bent(loop(tomb,n),np.linspace(.32,.5,n)); put(fade(band(norm(x),28,700)*np.interp(np.linspace(0,1,len(x)),[0,.3,1],[.1,.6,1]),.8,.3),1.7,.26,.4,-.4,.3)
_e=np.convolve(np.abs(boom),np.ones(480)/480,'same'); hitb=boom[max(0,int(np.argmax(_e>.45*_e.max()))-200):]; crack=norm(band(norm(stone(2,.6)),160,6000)); crack=crack[max(0,int(np.argmax(np.abs(crack)))-150):]
# --- the machine: everything moves on the half second and locks .31 s later, exactly as in the picture
chunk=[]
for a_ in(0,2.1,4.4,6.0): s=stone(a_,.9); q=int(np.argmax(np.abs(s))); chunk.append(norm(s[max(0,q-300):][:int(.5*SR)]))
clank=norm(gate); clank=clank[max(0,int(np.argmax(np.abs(clank)))-300):][:int(.6*SR)]
LOCK=.78      # the picture's clock: one move a second, stopping dead here
for b in range(-1,int(LEN)):
    t=float(b)
    if H-1.0<t<H+.9: continue
    g=np.interp(t,[1,2.5,5,8.5,H+1,H+2.5,14,17,LEN],[.3,.6,.85,1.0,.6,1.0,.8,.5,.4]); n=int(LOCK*SR); u=np.arange(n)/n; q=np.cumsum(.30+.55*np.sin(np.pi*u))+SR*(b*1.37%8); pn=(-1)**b*.5
    put(fade(band(np.interp(q,np.arange(len(hoist)),hoist),160,6000)*np.sin(np.pi*u)**.6,.03,.05),t,.13*g,pn,-pn*.3,.3)                                   # gears whirr while parts move
    put(fade(slow(chunk[b%4],.55),.001,.35),t+LOCK,.40*g,-pn*.5,None,.4); put(fade(band(hitb[:int(.4*SR)],32,170),.002,.3),t+LOCK,.42*g,0,None,.15)      # and lock
    if b%3==0: put(fade(slow(clank,.5),.001,.6),t+LOCK,.17*g,pn,None,.7)
    for k_ in range(2): put(fade(band(slow(chunk[(b+k_)%4],.7),110,1800/(1+k_)),.002,.25),t+LOCK+.12+.16*k_,.11*g/(1+k_),pn*(1 if k_%2 else -1),None,.8)      # the same lock heard further down the street
# --- the wall blocks nearest to you: stone slides out, a clock winder turns it, stone slides home, one clunk. Times and places come from the picture
wind_=[norm(rec(q)) for q in('1674','2664')]; EY=lambda t:np.interp(t,[0,2,4.6,H],[14,22,27,51]); ev=[]
for t1,s_,y_,z_ in json.load(open(ROOT+'/look/blocks.json')):
    for c_ in range(3):
        a=t1+c_*2.6; d=np.sqrt(9.5**2+(y_-EY(a+1.2))**2+(z_-1.6)**2)
        if -1.5<a<9: ev.append((d,a,s_,y_))
ev.sort(); used=[]
for d,a,s_,y_ in ev:
    if len(used)>=20 or any(abs(a-b_)<.33 for b_ in used): continue
    used.append(a); g=min(1,(10.5/d))**1.4; pn=s_*min(.85,.45+4/d); far=np.interp(d,[9,30],[6500,1800]); w=wind_[len(used)%2]
    n=int(.62*SR); x=loop(band(tomb,140,3400),n+SR)[int(.3*SR):][:n]; e=np.sin(np.pi*np.linspace(0,1,n))**.7; put(norm(x)*e,a,.24*g,pn,None,.25); put(norm(x[::-1].copy())*e,a+2.0,.24*g,pn,None,.25)
    n=int(1.22*SR); x=loop(w,n+SR)[:n]; put(fade(band(x,240,far)*np.sin(np.pi*np.linspace(0,1,n))**.35,.02,.03),a+.70,.30*g,pn,None,.25)
    put(fade(slow(chunk[len(used)%4],.8),.001,.2),a+1.93,.22*g,pn,None,.3); put(fade(slow(chunk[(len(used)+1)%4],.6),.001,.35),a+2.58,.55*g,pn,None,.45); put(fade(band(hitb[:int(.35*SR)],40,200),.002,.25),a+2.58,.45*g,pn*.4,None,.2)
print('@ wall blocks heard',len(used),'at',[round(x,1) for x in sorted(used)])
# --- the slab lifts you: iron and stone under load, then each street slides in and stops with a deep lock; at the end the city itself closes
n=int(12.4*SR); u=np.arange(n)/n; x=bent(loop(tomb,n),np.linspace(.30,.46,n)); put(fade(band(norm(x),26,620)*np.interp(np.linspace(0,1,len(x)),[0,.12,.5,1],[.3,1,.8,.35]),.5,1.),12.75,.36,.2,-.2,.3)
x=bent(loop(band(door,60,2200),n),.16+.10*u); put(fade(band(norm(x),40,900)*np.interp(np.linspace(0,1,len(x)),[0,.2,.7,1],[.2,1,.6,.2]),.8,1.),13.0,.17,-.4,.4,.5)
for i in range(8):
    a=13.2+i*.45; p_=.7*(-1)**i; put(fade(slow(norm(rec('0572' if i%2 else '0573')),.38),.5,.6),a+.6,.10,p_,-p_*.4,.4); put(fade(slow(chunk[i%4],.4),.001,.5),a+4.6,.34,p_*.6,None,.7); put(fade(band(hitb,26,150),.002,.6),a+4.6,.34,p_*.3,None,.3)
for a,g in((23.2,.7),(24.6,.6),(26.95,1.15)): put(fade(slow(clank,.32),.002,1.0),a,.24*g,.3*(-1)**int(a),None,.9); put(fade(band(slow(boom,.5),20,160),.004,1.8),a,.85*g,0,None,.4)
bell=norm(rec('1569')); bell=bell[max(0,int(np.argmax(np.abs(bell)))-200):][:int(2.4*SR)]; put(fade(slow(bell,.6),.001,1.5),26.95,.30,0,None,.7)
# --- sliding: cloth and heels on wet tarmac, following speed
n=int((H-4.95)*SR); v=np.linspace(.15,1,n); x=loop(norm(band(loop(norm(rec('0683',6,6)),SR*7)*.4+loop(tomb,SR*7),260,3600)),n+SR); x=bent(np.concatenate([x,x]),.55+.6*v)[:n]; put(fade(norm(x)*v**1.1,.12,.01),4.95,.36,-.15,.15,.08)
# --- two moments: you go down, and you hit the car
def blow(t,g): put(fade(np.tanh(2.2*norm(band(hitb,25,900))),.001,1.0),t,1.5*g,0,None,.2); put(fade(crack,.0005,.25),t,1.0*g,0,None,.3); put(fade(band(boom,18,130),.002,.9),t,1.1*g,0,None,.15); put(fade(band(slow(boom,.6),22,300),.002,1.2),t,.55*g,0,None,.35)
blow(5.02,.42); put(fade(band(norm(stone(2,.4)),200,3000),.001,.2),5.02,.22,0,None,.15)
blow(H,1.0); put(fade(slow(norm(gate),.75),.001,.4),H,.42,.1,None,.25); put(fade(slow(norm(burst),.9),.001,.4),H+.02,.16,.3,None,.4)
# --- the wave running through the road: it comes from ahead, passes under you, and goes on behind
for t0,g in((4.62,.9),(7.35,.5),(H+2.5,.95)):
    n=int(3.0*SR); u=np.arange(n)/SR-2.2; e=1/(1+(u*3.2)**2); x=band(loop(norm(slow(tomb,.42)),n),24,900)+.6*band(loop(norm(slow(stone(0,6),.4)),n),60,1600); put(fade(norm(x)*e,.2,.3),t0-2.2,.55*g,0,None,.3); put(fade(np.tanh(2*norm(band(hitb,22,200))),.02,.7),t0-.02,.6*g,0,None,.15)
# --- walls leaning in: timber and iron straining, slowly, left then right
for t,p_,f,g in((2.6,-.8,.42,.16),(3.9,.8,.36,.18),(5.9,-.7,.40,.14),(8.0,.7,.34,.15),(15.5,-.7,.30,.16),(19.0,.7,.27,.16),(H+1.5,-.8,.33,.22),(H+3.0,.8,.30,.22)): x=slow(rec('0616',(t*7)%60,1.1),f); put(fade(band(norm(x),70,2200),.35,.7),t,g,p_,p_*.3,.55)
# --- people, only a few, placed in the street
V=[norm(loud(q,min(2.2,len(rec(q))/SR-.05))) for q in('1148','1149','1150')]; exec(s4[s4.index('def voice('):s4.index('for t,f,g,p in((.35')])
for t,f,g,p,q in((2.05,.64,.10,-.7,-.4),(3.3,.70,.12,.6,.9),(4.85,.62,.20,.8,.95),(6.5,.66,.13,-.9,-.4),(8.1,.60,.12,.5,.9)): voice(t,f,g,p,q,1 if g<.18 else 0)
# --- the score: low brass-like chords made from detuned waves, swelling; a clock tick that gives it its pulse
def brass(t,d,f,g,bright):
    n=int(d*SR); u=np.arange(n)/n; tt=np.arange(n)/SR; e=np.interp(u,[0,.16,.55,1],[0,1,.8,0])**1.3; out=np.zeros((2,n))
    for h,a in((1,1),(1.5,.45),(2,.55),(3,.16)):
        for c in(-1,1):
            for d_ in(.0021,.0047): ph=f*h*(1+c*d_)*tt+R.random()+.0009*np.sin(2*np.pi*4.6*tt+R.random()*6)*f*h/4; out[(c+1)//2]+=a*(2*(ph%1)-1)
    out=np.stack([band(x,26,f*3)*(1-e*.7)+band(x,26,bright)*e*.7 for x in out])*e; out/=np.abs(out).max(); put(out[0],t,g,-.55,None,.4); put(out[1],t,g,.55,None,.4)
brass(1.5,3.6,36.7,.20,300); brass(3.2,2.2,43.65,.16,480); brass(5.1,3.0,36.7,.20,560); brass(7.2,2.45,34.65,.30,1100); brass(H+1.15,3.8,36.7,.27,800); brass(H+1.2,3.7,55.0,.12,600)
brass(14.2,4.6,36.7,.20,420); brass(17.8,4.4,43.65,.24,700); brass(21.0,6.4,36.7,.34,1300); brass(21.2,6.2,73.4,.14,1500)
tick=norm(rec('2816')); P1=peaks(tick,.12); t=1.5; i=0
while t<H-.45: j=P1[i%len(P1)]; c=tick[max(0,j-400):j+int(SR*.1)]; put(fade(slow(c/np.abs(c).max(),.5),.002,.05),t,.075+.012*(t-1.5),-.35 if i%2 else .35,None,.5); t+=.5; i+=1
# --- silence is part of it: a breath of nothing before the crash, muffled ears after it
hush=np.interp(np.arange(mix.shape[1])/SR-PRE,[0,H-.42,H-.30,H-.02,H,LEN+3],[1,1,.22,.18,1,1]); mix*=hush; wet*=hush
L=int(SR*2.6); g=np.random.default_rng(3); k=np.exp(-np.arange(L)/SR*2.4); NF=2**21; rv=np.stack([band(np.fft.irfft(np.fft.rfft(wet[c],NF)*np.fft.rfft(g.standard_normal(L)*k,NF),NF)[:wet.shape[1]],110,3200) for c in(0,1)]); rv*=.55*np.sqrt((mix**2).mean()/(rv**2).mean())
for dl,ga in((.061,.16),(.097,.11)): rv[:,int(dl*SR):]+=wet[::-1,:-int(dl*SR)]*ga      # the walls of the street answer
o=(mix+rv)[:,:N]; dull=np.stack([band(c,20,420) for c in o]); w_=I([H+.28,H+.6,H+1.3,H+2.6],[0,.92,.85,0]); o=o*(1-w_)+dull*w_*1.25; tt=T-H; o+=.018*np.sin(2*np.pi*3150*T)*np.where(tt>.1,np.exp(-np.maximum(tt,0)*1.5),0)      # ringing ears
o=np.stack([band(c,28,17000)+.7*band(c,1200,9000) for c in o]); o/=np.percentile(np.abs(o),99.6)/.62; o=np.tanh(o*1.1)*.90; f_=int(SR*.35); o[:,-f_:]*=np.linspace(1,0,f_)**1.5; o[:,:2400]*=np.linspace(0,1,2400)
w=wave.open(ROOT+'/take.wav','wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(o,-1,1).T*32767).astype('<i2').tobytes()); w.close()
print('@ loudness each half second',[round(20*np.log10(np.sqrt((o[:,i:i+SR//2]**2).mean())+1e-9)) for i in range(0,N-SR//4,SR//2)],'peak',round(float(np.abs(o).max()),2)); X=np.abs(np.fft.rfft(o.mean(0)))**2; f=np.fft.rfftfreq(N,1/SR); print('@ share of energy <60',round(X[f<60].sum()/X.sum(),2),'60-250',round(X[(f>=60)&(f<250)].sum()/X.sum(),2),'250-2k',round(X[(f>=250)&(f<2000)].sum()/X.sum(),2),'>2k',round(X[f>=2000].sum()/X.sum(),2))
