import shutil; shutil.copy('scripts/take.py','look/take_dark.py')
def edit(p):
    global t,path; path=p; t=open(p).read()
def r(a,b,c=1):
    global t; assert t.count(a)==c,(path,t.count(a),a[:80]); t=t.replace(a,b)
def save(): open(path,'w').write(t)
edit('scripts/fold.py'); r("col=AIR,st=.92","col=AIR,st=.42"); save()
edit('scripts/take.py')
r("LIFT=(12.75,12.6,330.)","LIFT=(12.75,14.2,275.)")
r("[v*.95 for v in FO.AIR]","[v*.55 for v in FO.AIR]")
r("(.80,-.10,.60),7.5,(1,.86,.68),.16)","(.80,-.10,.60),4.6,(1,.84,.64),.16)"); r("(.75,-.25,-.55),5.0,(1,.90,.76),.22)","(.75,-.25,-.55),3.4,(1,.88,.72),.22)"); r("(.75,-.55,.30),4.6,(1,.90,.78),.25)","(.75,-.55,.30),3.0,(1,.88,.74),.25)")
r("(.80,-.10,.60),7.0,.012,","(.80,-.10,.60),3.8,.012,"); r("(-.4,.1,.7),1.2,2.2,","(-.4,.1,.7),.6,2.2,")
r("-95,95,-1.1,0,0,Z)]","-95,95,-1.1,0,0,Z)]")
# cabs stay on their own street the whole time
r("        q=-90+rr.uniform(0,6)\n        while q<90:","        far_=92-abs(v)*.35*9; q=-far_+rr.uniform(0,6)\n        while q<far_:")
# whole buildings with carved windows on all four sides
i=t.index("CH={k:boxmesh('chunk '+k"); j=t.index("[solid(m) for m in CH.values()]"); t=t[:i]+"""ROOF_=D.materials['city roof']; CH={k:boxmesh('chunk '+k,[(-W[k]/2+.9,W[k]/2-.9,.9,W[k]-.9,.3,H[k]-.6,1,Z),(-W[k]/2+.15,W[k]/2-.15,.15,W[k]-.15,.05,.5,1,Z),(-W[k]/2+.3,W[k]/2-.3,.3,W[k]-.3,H[k]-1.2,H[k]-.75,1,Z)]+[(-W[k]/2+a*W[k],-W[k]/2+a*W[k]+w_,b*W[k],b*W[k]+w_*1.3,H[k]-.8,H[k]+h_,0,Z) for a,b,w_,h_ in((.2,.25,1.6,1.5),(.62,.5,2.4,2.2),(.35,.7,.9,.7))],[SOOT,ROOF_]) for k in KIT}
"""+t[j:]
r("for i in range(54):      #","for i in range(38):      #"); r("d=rr.uniform(21,62)","d=rr.uniform(27,66)")
r("    for me in(KIT[k],CH[k]): o=D.objects.new('piece',me); LY.objects.link(o); o.parent=e; late(o,13.2)","""    for q_ in range(5):
        o=D.objects.new('piece',KIT[k] if q_<4 else CH[k]); LY.objects.link(o); o.parent=e; late(o,13.2)
        if q_<4: o.matrix_local=Tr((0,W[k]/2,0))@Ro(90*q_,'Z')@Tr((0,-W[k]/2,0))""")
save(); print('ok')
