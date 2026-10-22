import random
B=0.25; CD=60; DUR=30; H=240
def st(lv): return min(1.0,(1+B)**(lv+1)-1)
def evaluate(P,D,pd,detail=False):
    n=4; casts=[]
    for i in range(n):
        t=P[i]
        for d in D[i]:
            t+=d
            if t>=H: break
            casts.append((t,i)); t+=CD
    ev=[(P[i],0,i) for i in range(n)]+[(pd,0,9)]+[(t,1,i) for t,i in casts]
    ev.sort()
    buf=[None]*n; dps=None; segs=[]; log=[]; dp_in=False
    cur=lambda x,t: x if x and x[1]>t else None
    for t,kind,i in ev:
        if kind==0:
            if i==9: dp_in=True
            else: buf[i]=None
            continue
        x=cur(buf[i],t); lv=x[0] if x else 0
        got=[]
        for j in range(n):
            if j!=i and P[j]<=t and not cur(buf[j],t): buf[j]=(lv+1,t+DUR); got.append(j+1)
        d=""
        if dp_in and not cur(dps,t): dps=(lv,t+DUR); segs.append((t,min(H,t+DUR),st(lv))); d=f"DPS {st(lv):.0%}"
        log.append(f"t={t:6.1f} E{i+1} cast {st(lv):.0%} -> {got} {d}")
    tot=0;x=0.0
    while x<H:
        if x>=pd:
            s=0
            for a,b,v in segs:
                if a<=x<b: s=v
            tot+=(1+s)*0.5
        x+=0.5
    sc=tot/H
    return (sc,log) if detail else sc
def show(name,P,D,pd):
    s,log=evaluate(P,D,pd,True); print(f"{name}: score {s:.3f} (1.0 = DPS present all game, unbuffed)")
    return s,log
base=([0,0,0,0],[[0,0,0,0],[2,0,0,0],[30,0,0,0],[32,0,0,0]],0)
show("baseline (all at once, DPS at 0)",*base)
random.seed(2)
def mutate(P,D,pd):
    P=P[:];D=[d[:] for d in D]
    r=random.random()
    if r<0.2: pd=max(0,pd+random.choice([-5,-2,-1,-0.5,0.5,1,2,5]))
    elif r<0.5:
        i=random.randrange(4); P[i]=max(0,P[i]+random.choice([-5,-2,-1,-0.5,0.5,1,2,5]))
    else:
        i=random.randrange(4); k=random.randrange(4); D[i][k]=max(0,D[i][k]+random.choice([-10,-5,-2,-1,-0.5,0.5,1,2,5,10]))
    return P,D,pd
best=(0,None)
for r in range(40):
    P=[x+random.uniform(0,6) for x in base[0]]
    D=[[max(0,x+random.uniform(-3,8)) for x in d] for d in base[1]]; pd=random.uniform(0,10)
    s=evaluate(P,D,pd)
    for it in range(4000):
        P2,D2,pd2=mutate(P,D,pd); s2=evaluate(P2,D2,pd2)
        if s2>=s: P,D,pd,s=P2,D2,pd2,s2
    if s>best[0]: best=(s,(P,D,pd))
s,(P,D,pd)=best
sc,log=show("best found",P,D,pd)
print("placements",[round(p,1) for p in P],"DPS placed at",round(pd,1))
print("\n".join(log[:12]))
