# order: the package's coefficients in BigFloat, equal steps, a smooth non-stiff nonlinear pair in t
using Redstone, ForwardDiff, LinearAlgebra
const R=Redstone; setprecision(256)
A=big.(R.RODAS5P_STATE);C=big.(R.RODAS5P_COUPLING);D=big.(R.RODAS5P_DENSE);c=big.(collect(R.RODAS5P_NODES));d=big.(collect(R.RODAS5P_TIME));γ=big(R.RODAS5P_GAMMA)
f(t,x)=[x[1]*x[2]*cos(t)-x[1]^2, sin(3t)*x[1]-2x[2]^2]
function step(t,x,h;pin=false)
    J=ForwardDiff.jacobian(x->f(t,x),x);T=ForwardDiff.derivative(t->f(t,x),t); pin && (J=0J)
    W=lu(I/(h*γ)-J);U=zeros(BigFloat,2,8);xs=x
    for s in 1:8; xs=s==1 ? x : x+U[:,1:s-1]*A[s,1:s-1]; U[:,s]=W\(f(t+c[s]*h,xs)+d[s]*h*T+(s==1 ? zero(x) : U[:,1:s-1]*C[s,1:s-1]/h)); end
    x1=xs+U[:,8]; θ=big"0.4"; b=U*D[1,:]+θ*(U*D[2,:]+θ*(U*D[3,:])); (x1,xs,(1-θ)*x+θ*(x1+(1-θ)*b))
end
function go(n;pin=false); x=big.([0.5,0.8]);h=big(2)/n;local e4=x; for k in 0:n-1; x=step(k*h,x,h;pin)[1]; end; x; end
ref=go(4096)
for pin in (false,true)
    e=[Float64(norm(go(n;pin)-ref)) for n in (8,16,32,64,128,256)]; println(pin ? "J=0  " : "exact","  global error ",e,"  orders ",round.(log2.(e[1:end-1]./e[2:end]);digits=2))
end
x0=big.([0.5,0.8]); fine(h)=(x=x0;m=400;for k in 0:m-1;x=step(k*h/m,x,h/m)[1];end;x)
hs=big.([1/8,1/16,1/32,1/64,1/128]); for (nm,i) in (("end",1),("embedded",2),("inside θ=0.4",3))
    e=[Float64(norm(step(big(0),x0,h)[i]-(i==3 ? fine(h*big"0.4") : fine(h)))) for h in hs]; println("one step, ",nm,"  ",e,"  slopes ",round.(log2.(e[1:end-1]./e[2:end]);digits=2)); end
