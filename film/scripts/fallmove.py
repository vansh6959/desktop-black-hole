# The movement of the 3 second test, shared by the body bake and the shot. t in seconds. Change the tables to change the motion.
import numpy as np, math
FPS=24; N=72
def curve(T,V):     # smooth curve through the points, without overshooting wildly
    T=np.array(T,float); V=np.array(V,float); d=np.diff(V,axis=0)/np.diff(T).reshape((-1,)+(1,)*(V.ndim-1)); m=np.concatenate([d[:1],np.where(d[1:]*d[:-1]>0,2*d[1:]*d[:-1]/np.where(d[1:]+d[:-1]==0,1,d[1:]+d[:-1]),0),d[-1:]])
    def f(t):
        t=min(max(t,T[0]),T[-1]); i=min(int(np.searchsorted(T,t,'right'))-1,len(T)-2); h=T[i+1]-T[i]; u=(t-T[i])/h; return (2*u**3-3*u*u+1)*V[i]+(u**3-2*u*u+u)*h*m[i]+(-2*u**3+3*u*u)*V[i+1]+(u**3-u*u)*h*m[i+1]
    return f
K=[-.1,.45,.8,1.15,1.45,2.0,2.45,3.15]
eye=curve(K,[(-1,-.1,1.62),(-1,.45,1.63),(-.92,1.0,1.5),(-.62,1.9,.95),(-.4,2.75,.42),(.0,4.7,.40),(.4,8.0,1.05),(1.0,19.5,2.9)])
body=curve(K,[3,4,16,48,80,85,88,80])            # how far the body has tipped forward, degrees
down=curve(K,[3,15,9,33,27,15,6,-3])             # how far the eyes look down
roll=curve(K,[0,-2,9,24,38,52,66,82]); yaw=curve(K,[0,4,-5,4,2,-4,0,5])
def shake(t):       # breathing, footsteps, then the hit on the road
    a=.35+1.6*math.exp(-abs(t-.55)*7)+(4.2*math.exp(-(t-1.42)*6) if t>1.42 else 0)+(1.1 if 1.45<t<2.1 else 0)+(.8 if t>2.1 else 0)
    n=lambda s: sum(math.sin(t*f+s*p)/k for f,p,k in((7.1,1.3,1),(17.3,2.1,1.7),(31.7,.7,3.2),(53,1.9,5))); return np.array([n(1),n(2.3),n(4.1)])*a*.55
rel={ # where each hand is, from the eyes: right, forward, up. After the road lets go they turn with your head (see turn)
 'r':curve([-.1,.35,.75,1.1,1.38,1.7,1.82,2.02,2.3,2.7,3.15],[(.28,.12,-.50),(.27,.26,-.42),(.40,.42,-.12),(.22,.52,-.28),(.13,.56,-.3),(.17,.36,-.3),(.11,.56,-.28),(.17,.42,-.3),(.25,.52,-.12),(.17,.60,-.02),(.31,.50,-.16)]),
 'l':curve([-.1,.35,.75,1.18,1.46,1.88,2.0,2.15,2.4,2.8,3.15],[(-.28,.26,-.44),(-.28,.10,-.50),(-.38,.42,-.04),(-.22,.54,-.26),(-.13,.55,-.3),(-.16,.34,-.3),(-.10,.55,-.28),(-.17,.44,-.3),(-.27,.52,-.10),(-.18,.58,-.17),(-.32,.48,-.02)])}
def turn(t): u=float(np.clip((t-2.05)/.3,0,1)); return u*u*(3-2*u)
touch={'r':[(1.38,1.70),(1.84,2.04)],'l':[(1.46,1.88),(2.02,2.12)]}
grip={'r':curve([0,.7,1.1,1.36,1.5,1.72,1.82,2.02,2.3,3.15],[24,12,8,3,26,46,8,44,8,16]),'l':curve([0,.7,1.1,1.44,1.6,1.88,2.0,2.14,2.4,3.15],[22,10,8,3,28,48,8,42,6,18])}
def on(s,t,w=.07): return max(float(np.clip(min((t-a)/w+1,(b-t)/w+1),0,1)) for a,b in touch[s])
