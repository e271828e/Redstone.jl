# Independent pure-Python Rodas5P from the numbers in src/implicit.jl, for mid-step accuracy and wrong Jacobians.
import re,math,sys
S=open('/Users/miguel/.julia/dev/Redstone.jl-worktrees/implicit_opus/src/implicit.jl').read()
def mat(name):
    i=S.index('const '+name); i=S.index('[',i); j=S.index(']',i)
    return [[float(x) for x in r.split()] for r in S[i+1:j].split(';')]
def tup(name):
    i=S.index('const '+name); i=S.index('(',i); j=S.index(')',i)
    return [float(x) for x in S[i+1:j].split(',')]
A,C,D=mat('RODAS5P_STATE'),mat('RODAS5P_COUPLING'),mat('RODAS5P_DENSE'); c,d=tup('RODAS5P_NODES'),tup('RODAS5P_TIME'); g=0.21193756319429014
def lu(W):
    n=len(W); W=[r[:] for r in W]; p=list(range(n))
    for k in range(n):
        q=max(range(k,n),key=lambda i:abs(W[i][k])); W[k],W[q]=W[q],W[k]; p[k],p[q]=p[q],p[k]
        for i in range(k+1,n):
            W[i][k]/=W[k][k]
            for j in range(k+1,n): W[i][j]-=W[i][k]*W[k][j]
    return W,p
def solve(L,b):
    W,p=L; n=len(W); y=[b[i] for i in p]
    for i in range(n):
        for j in range(i): y[i]-=W[i][j]*y[j]
    for i in reversed(range(n)):
        for j in range(i+1,n): y[i]-=W[i][j]*y[j]
        y[i]/=W[i][i]
    return y
def step(f,J,ft,t,x,h):
    n=len(x); Jm=J(t,x); T=ft(t,x); L=lu([[ (1/(h*g) if i==j else 0)-Jm[i][j] for j in range(n)] for i in range(n)]); U=[]
    for s in range(8):
        xs=[x[i]+sum(A[s][j]*U[j][i] for j in range(s)) for i in range(n)]
        F=f(t+c[s]*h,xs); U.append(solve(L,[F[i]+d[s]*h*T[i]+sum(C[s][j]*U[j][i] for j in range(s))/h for i in range(n)]))
    return xs,[xs[i]+U[7][i] for i in range(n)],U
def dense(x,x1,U,th):
    out=[]
    for i in range(len(x)):
        b=0
        for pw in (2,1,0): b=th*b+sum(D[pw][s]*U[s][i] for s in range(8))
        out.append((1-th)*x[i]+th*(x1[i]+(1-th)*b))
    return out
def hermite(f,t,x,x1,h,th):
    a,b=f(t,x),f(t+h,x1); t2,t3=th*th,th**3
    return [(2*t3-3*t2+1)*x[i]+(t3-2*t2+th)*h*a[i]+(3*t2-2*t3)*x1[i]+(t3-t2)*h*b[i] for i in range(len(x))]
def run(f,J,ft,x,t0,t1,rt,at,h=1e-6,hmax=1e9,cb=None):
    t=t0;mem=0;nacc=nrej=0
    while t<t1:
        hh=min(h,t1-t,hmax); _,x1,U=step(f,J,ft,t,x,hh)
        e=max(abs(U[7][i])/(at+rt*max(abs(x[i]),abs(x1[i]))) for i in range(len(x)))
        if not e<=1: h=hh*max(.2,.9*e**-.2) if math.isfinite(e) else .2*hh; nrej+=1; continue
        e=max(e,1e-30); fac=.9*e**-.2 if mem==0 else .9*e**-.14*mem**.08
        h=hh*min(10,max(.2,fac)); mem=max(e,1e-4)
        if cb: cb(t,x,x1,U,hh)
        t=t+hh if t+hh<t1-1e-14 else t1; x=x1; nacc+=1
    return x,nacc,nrej
