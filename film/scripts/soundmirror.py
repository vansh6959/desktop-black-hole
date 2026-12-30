# Soundtrack of the 20 second mirror film: only the recordings in film/sounds. Times are film seconds. Writes mirror.wav
import os; HERE=os.path.dirname(os.path.abspath(__file__)); s4=open(HERE+'/sound4.py').read(); src=open(HERE+'/sound.py').read(); a=src.index('# 1 the air'); b=src.index('# one big space'); __file__=os.path.join(HERE,'sound.py')
exec(src[:a].replace('Z=1.3','Z=1.0').replace('6.517','20.0')); exec(s4[s4.index('def rec('):s4.index('R=np.random')]); exec(s4[s4.index('def peaks('):s4.index('# the fall')]); R=np.random.default_rng(5); T=np.arange(N)/SR
def loop(x,n):      # a recording made long enough, overlapped so no seam is heard
    w=SR//2; r=np.sqrt(np.linspace(0,1,w)); o=x.copy()
    while len(o)<n: y=x.copy(); y[:w]*=r; o[-w:]*=r[::-1]; o=np.concatenate([o[:-w],o[-w:]+y[:w],y[w:]])
    return o[:n]
air=np.interp(T,[0,.5,1.3,1.6,2.1,3,4.5,6.5,7.5,9.5,12,13,14.5,16.5,16.72,17.1,17.45,17.6,20],[.04,.10,.35,.25,.55,.8,.8,.85,.8,.95,1,.85,1,1.15,.25,1,1.5,.05,.035]); y=band(loop(wind,N),70,6500); put(y*air,0,.42,-.3,.3,.05); put(np.roll(y,SR*3//4)*air,0,.36,.5,-.5,.05)
deep=np.interp(T,[0,.5,1,3,7.5,11,13,16.6,17.4,17.55,20],[.05,.3,.6,.7,.8,1.1,.9,1.2,.9,0,0]); put(band(norm(loop(slow(fac,.30),N)),28,260)*deep,0,.50,0,None,.1); put(band(norm(loop(slow(tomb,.36),N)),35,1200)*deep,0,.42,-.4,.4,.2)
city=np.interp(T,[0,1,2,3,17.45,17.8,19.4,20],[.5,.7,.5,.2,.0,.22,.22,.0]); put(band(loop(norm(rec('2981',2,9)),N),150,1500)*city,0,.20,-.3,.3,.4)
bell=norm(rec('1569')); e=np.convolve(np.abs(bell),np.ones(2400)/2400,'same'); s=int(np.argmax(e>.35*e.max())); bell=bell[max(0,s-600):s+SR*3]
def slam(t,g,k,ring=1):
    put(fade(band(boom,20,170),.003,1),t,1.0*g); put(fade(band(slow(boom,.7),25,420),.003,1),t+.02,.6*g,.3); put(fade(band(slow(stone(k%4*2,1.2),.55),30,3000),.003,.5),t,.85*g,-.6+.3*(k%5),None,.4); put(fade(slow(gate,.40+.03*(k%5)),.003,.5),t+.03,.40*g,.6-.3*(k%5),None,.6)
    if ring: put(fade(slow(bell,.42),.002,1.4),t+.02,.5*g,0,None,.7)
def drag(t,d,g,k,p): x=tomb[int(SR*(.2+k%4*1.0)):][:int(SR*d*.75)]; put(fade(norm(slow(x,.75)),min(.25,d/3),min(.2,d/3)),t,g,p,-p)
# the street tips: jolt, the road hits you, hands scrape, it lets go
put(fade(slow(boom,.5),.005,.8),.50,.6,0,None,.4); slam(1.42,.9,1,0); put(fade(norm(slow(grind[SR//2:][:int(SR*.5)],.8)),.02,.2),1.52,.42,.3,.1); put(fade(norm(slow(grind[SR*2:][:int(SR*.3)],.85)),.02,.12),1.9,.36,-.4,-.1); drag(.6,1.1,.45,0,-.6); put(fade(w1,.05,.3),2.0,.8,0,-.6); [put(fade(slow(glass,.8+.1*i)),2.2+.3*i,.20,(-1)**i*.7,None,.5) for i in range(2)]; put(fade(slow(gate,.5),.01,.5),2.35,.4,.7,-.3,.5)
# fronts telescope up in steps while the crossing turns
for i in range(9): t=3.3+i*.47; drag(t-.05,.42,.5,i,(-1)**i*.8); slam(t+.33,.42+.03*i,i,i in(3,7))
for i in range(6): t=3.7+i*.62; n=int(.46*SR); u=np.arange(n)/n; q=np.cumsum(.3+.8*np.sin(np.pi*u))+SR*(i*1.7%8); put(fade(band(np.interp(q,np.arange(len(hoist)),hoist),70,7000)),t,.36,-.2,.3,.3)
put(fade(w2,.05,.3),7.2,.7,.8,-.8)
# the street rolls over like a wave
x=norm(band(slow(door,.36),40,1500))[:int(SR*4.2)]; put(fade(x,1.0,.8),7.8,.85,-.5,.5,.5); drag(8.2,2.0,.55,1,-.8); drag(10.2,2.2,.6,2,.8); [slam(t,g,k) for t,g,k in((8.8,.75,0),(9.9,.9,3),(11.1,1.0,2),(12.1,1.0,4))]; put(fade(burst,.003,.6),9.95,.18,-.5,None,.6); put(fade(w1,.05,.3),12.7,.8,-.8,.8)
# the ring: clockwork, level against level
for i in range(7): t=13.05+i*.52; n=int(.4*SR); u=np.arange(n)/n; q=np.cumsum(.35+.7*np.sin(np.pi*u))+SR*(i*1.3%8); put(fade(band(np.interp(q,np.arange(len(hoist)),hoist),70,7000)),t,.40,(-1)**i*.8,None,.3); put(fade(band(slow(stone(i%4*2,.9),.6),40,2600),.003,.3),t+.38,.45,(-1)**i*.6,None,.5)
[slam(t,g,k) for t,g,k in((14.5,.8,1),(15.25,.95,3),(16.0,1.05,0))]
x=slow(boom,.9)[::-1][-int(SR*1.0):]; put(fade(norm(x)*np.linspace(0,1,len(x))**1.4,.2,.01),16.5,.9); put(fade(w2[::-1],.1,.02),17.46-len(w2)/SR,.9,.6,-.6); put(fade(slow(bell,.42)[::-1][-int(SR*.9):],.3,.01),16.56,.6)
tick=norm(rec('2816')); P1=peaks(tick,.12); t=3.2; i=0
def tk(t,g,p,f=.42): j=P1[i%len(P1)]; c=tick[max(0,j-500):j+int(SR*.12)]; put(fade(slow(c/np.abs(c).max(),f),.002,.06),t,g,p,None,.5)
while t<16.6: tk(t,.42,-.5 if i%2 else .5); t+=max(.13,.50-.03*(t-3)); i+=1
for t in(.05,1.05): tk(t,.16,.4,.6); i+=1
# people
V=[norm(loud(q,min(2.2,len(rec(q))/SR-.05))) for q in('1148','1149','1150')]; exec(s4[s4.index('def voice('):s4.index('for t,f,g,p in((.35')])
for t,f,g,p in((1.05,.78,.30,-.8),(2.3,.70,.36,.8),(3.5,.80,.26,-.6),(5.2,.72,.28,.8),(7.9,.76,.34,-.9),(9.0,.70,.40,.9),(10.3,.82,.32,-.7),(11.5,.72,.40,.8),(13.3,.78,.40,-.9),(14.2,.70,.38,.7),(15.3,.80,.42,-.6)): voice(t,f,g,p,-p)
for k in range(34): voice(float(R.uniform(.8,15.6)),.62+R.random()*.28,.12,R.uniform(-1,1),R.uniform(-1,1),1)
# home: a hush, then one last click runs down the street
mix[:,int(17.50*SR):int(17.62*SR)]*=np.linspace(1,.0,int(17.62*SR)-int(17.50*SR)); mix[:,int(17.62*SR):]*=0; wet[:,int(17.62*SR):]*=0
put(band(loop(wind,int(2.38*SR)),70,1800)*np.interp(np.arange(int(2.38*SR))/SR,[0,.3,2,2.38],[0,1,1,.6]),17.62,.05); put(fade(band(loop(norm(rec('2981',2,9)),int(2.38*SR)),150,1300),.4,.1),17.62,.045,-.3,.3,.4)
for t in(17.8,18.45,19.1): put(fade(band(slow(boom,1.5),30,110),.01,.25)[:int(.35*SR)],t,.16); put(fade(band(slow(boom,1.5),30,110),.01,.25)[:int(.3*SR)],t+.2,.10)
i=0; [tk(t,.12,.4,.6) for t in(17.95,18.95)]
for k in range(10): t=19.5+k*.035; put(fade(band(slow(stone(k%4*2,.4),.7),50,3500),.003,.2),t+.12,.30*(.9**k),.7-.12*k,None,.6)
put(fade(band(boom,20,170),.003,.5),19.62,.9); put(fade(slow(bell,.42),.002,.3)[:int(SR*.36)],19.63,.5)
tail=src[b:].replace('city-shot-2.wav','mirror.wav').replace('2**20','2**21'); i=tail.index('want=np.interp'); j=tail.index('; o*=want',i); exec(tail[:i]+'want=np.interp(T,[0,.5,1.4,2,3,7.5,9,12.8,14.5,16.4,16.72,17.4,17.6,19.4,19.62,20],[.25,.55,.95,.9,.95,1.0,1.05,1.15,1.15,1.3,.8,1.45,.30,.32,1.25,.95])'+tail[j:].replace('**-.55','**-.5',1))
