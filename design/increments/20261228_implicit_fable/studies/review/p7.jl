include("pre.jl")
for hm in (1//10,1,10,100), a in (BS3(),Rodas5P(),Rodas5P(reltol=1e-6,abstol=1e-9)), amp in (1.0,100.0)
 m=Model(single(Fl((t,x)->-x + (t<=0 ? 0.0 : amp),0.0));algorithm=C(a),h_max=hm); init!(m)
 step!(m); x1=m.executor.xbuf[1]; t1=m.executor.clock.t; ex=amp*(1-exp(-t1)); n1=m.stepper.n
 while m.executor.clock.t<2; step!(m;land_at=2.0); end
 println(hm," ",rpad(string(a),44)," amp $amp first t ",round(t1,sigdigits=3)," x ",x1," exact ",ex," att ",n1," end err ",m.executor.xbuf[1]-amp*(1-exp(-2))," ",kinds(m.step_diag.batch))
end
