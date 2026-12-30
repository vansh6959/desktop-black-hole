import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); from throw import *
c=City(); w=City.world; T=[2.45+i/60 for i in(-1,0,1)]; A=[c.at(t)[0] for t in T]; City.world=lambda s,P,R,t:(P,R); L=[c.at(t)[0] for t in T]; City.world=w
acc=np.linalg.norm(A[2]-2*A[1]+A[0],axis=1); e=eye(2.45)[:3]; acc[np.linalg.norm(A[1]-e,axis=1)>60]=0
for i in np.argsort(-acc)[:4]: print('@',round(acc[i],2),c.o[i].data.name if c.o[i].data else '',"rest",c.P[i].round(1),'before the curl',[x[i].round(2).tolist() for x in L],'after',[x[i].round(1).tolist() for x in A],'eye',e.round(1))
