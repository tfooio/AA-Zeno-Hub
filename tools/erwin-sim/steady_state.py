import itertools
def strength(b,lv): return min(1.0,(1+b)**(lv+1)-1)
def run(offs,b,CD,DUR=30,periods=8,dt=0.5):
    n=len(offs)
    ev=sorted((o+CD*k,i) for k in range(periods) for i,o in enumerate(offs))
    buf=[None]*n; dps=None; segs=[]
    cur=lambda x,t: x if x and x[1]>t else None
    for t,i in ev:
        x=cur(buf[i],t); lv=x[0] if x else 0
        for j in range(n):
            if j!=i and not cur(buf[j],t): buf[j]=(lv+1,t+DUR)
        if not cur(dps,t): dps=(lv,t+DUR); segs.append((t,t+DUR,strength(b,lv)))
    a=(periods-3)*CD; z=(periods-2)*CD; tot=0; x=a
    while x<z:
        s=0
        for t0,t1,v in segs:
            if t0<=x<t1: s=v
        tot+=s*dt; x+=dt
    return tot/(z-a)
def best(n,b,CD,step=2):
    bv=(0,None); rng=range(0,int(CD),step)
    for rest in itertools.product(rng,repeat=n-1):
        o=(0,)+rest; v=run(o,b,CD)
        if v>bv[0]: bv=(v,o)
    return bv
for name,b,ns in [("Erwin",0.25,[2,3,4]),("Wendy",0.30,[2,3,4]),("Elfy",0.50,[2,3,4])]:
    for n in ns:
        v,o=best(n,b,60,step=2 if n==4 else 1); print(f"{name} x{n} CD60: avg {v:.0%} offs {o}")
print("Erwin x4, cooldown sweep (+SPA lengthens / blessing shortens):")
for CD in [50,54,58,60,62,66,70,80]:
    v,o=best(4,0.25,CD,step=2); print(f"  CD{CD}: avg {v:.0%} offs {o}")
