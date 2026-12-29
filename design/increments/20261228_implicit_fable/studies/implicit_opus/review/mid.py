from ros import *
# prescribed smooth solution under a stiff relaxation, coupled: exact solution known on the slow manifold
for lam in (1e2,1e4,1e6):
    f=lambda t,x:[-lam*(x[0]-math.cos(t))-math.sin(t), x[0]*x[1]*0.5-0.3*x[1]]
    J=lambda t,x:[[-lam,0],[0.5*x[1],0.5*x[0]-0.3]]
    ft=lambda t,x:[-lam*math.sin(t)-math.cos(t),0]
    ex=lambda t:[math.cos(t),math.exp(0.5*math.sin(t)-0.3*t)]
    for tol in (1e-3,1e-5,1e-7):
        m={'end':0,'dense':0,'herm':0}
        def cb(t,x,x1,U,h):
            for th in (.2,.5,.8):
                m['dense']=max(m['dense'],max(abs(a-b) for a,b in zip(dense(x,x1,U,th),ex(t+th*h))))
                m['herm']=max(m['herm'],max(abs(a-b) for a,b in zip(hermite(f,t,x,x1,h,th),ex(t+th*h))))
            m['end']=max(m['end'],max(abs(a-b) for a,b in zip(x1,ex(t+h))))
        x,a,r=run(f,J,ft,[1.0,1.0],0,6.0,tol,tol,cb=cb,h=1e-3)
        print('lam %.0e tol %.0e acc %d rej %d end %.1e dense %.1e hermite %.1e'%(lam,tol,a,r,m['end'],m['dense'],m['herm']))
# wrong Jacobian: order and estimator
print('--- J zero on x\'=-2x and a nonlinear coupled pair')
f=lambda t,x:[x[0]*x[1]*math.cos(t)-x[0]**2, math.sin(3*t)*x[0]-2*x[1]**2]
J=lambda t,x:[[x[1]*math.cos(t)-2*x[0],x[0]*math.cos(t)],[math.sin(3*t),-4*x[1]]]
ft=lambda t,x:[-x[0]*x[1]*math.sin(t),3*math.cos(3*t)*x[0]]
Z=lambda t,x:[[0,0],[0,0]]; zt=lambda t,x:[0,0]
half=lambda t,x:[[J(t,x)[0][0],0],[0,J(t,x)[1][1]]]
for name,JJ,TT in (('exact',J,ft),('J=0',Z,ft),('offdiag=0',half,ft),('ft=0',J,zt),('both 0',Z,zt)):
    x0=[.5,.8]; row=[]
    for h in (.2,.1,.05,.025):
        ref=x0; n=64
        for k in range(n): ref=step(f,J,ft,.5+k*h/n,ref,h/n)[1]
        _,x1,U=step(f,JJ,TT,.5,x0,h); e=max(abs(a-b) for a,b in zip(x1,ref)); est=max(abs(u) for u in U[7]); row.append((e,est))
    print('%-10s'%name,' '.join('err %.1e est %.1e'%r for r in row),'orders err',['%.1f'%math.log2(row[i][0]/row[i+1][0]) for i in range(3)],'est',['%.1f'%math.log2(row[i][1]/row[i+1][1]) for i in range(3)])
