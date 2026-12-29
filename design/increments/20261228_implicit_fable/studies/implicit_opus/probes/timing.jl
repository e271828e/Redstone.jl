using Redstone, StaticArrays, LinearAlgebra, Printf
import Redstone: Model, Simulation, Group, init!, step!, run!, set, state, Rodas5P, DP5, BS3, RK4, AbstractComponent, x_init, x_deriv, y_state, y_types, u_types, evaluate!, Library, _factor!, _solve!, _evaluate_jacobian!
include(joinpath(@__DIR__, "behave_models.jl"))
best(f; n=2000) = (f(); minimum(@elapsed(for _ in 1:n; f(); end) for _ in 1:7)/n)
# heat: one node a component, wired in a chain, so the model has many components
struct Node <: AbstractComponent; k::Float64; end
Redstone.x_init(::Node)=300.0; Redstone.u_types(::Node)=(l=Float64,r=Float64); Redstone.y_types(::Node)=(T=Float64,)
Redstone.y_state(::Node,(;x))=(T=x,); Redstone.x_deriv(c::Node,(;x,u))=c.k*(u.l-2x+u.r)
function chain(n)
    names = [Symbol("n",i) for i in 1:n]
    Group(NamedTuple{(names...,:src)}((ntuple(_->Node(2000.0),n)..., Library.Constant(350.0)));
      local_wires=vcat(["src/y"=>"n1/l", "src/y"=>"n$n/r"], [i < n ? ["n$i/T"=>"n$(i+1)/l", "n$(i+1)/T"=>"n$i/r"] : Pair{String,String}[] for i in 1:n]...))
end
for (name, root) in (("motor loop 5 states", loop()), ("chain 20", chain(20)), ("chain 100", chain(100)))
    m = Model(root; h_max=1, algorithm=Rodas5P(), (name[1]=='m' ? (;) : (;))...)
    name[1]=='m' ? init!(m, set(u=(dist=0.0,))) : init!(m)
    n = length(m.executor.xbuf); st = m.stepper
    f = best(()->evaluate!(m.executor)); j = best(()->_evaluate_jacobian!(st.jacobian, m, st.control, 1e-3); n=300)
    A = 2000.0*I(n) - st.jacobian.by_state; W = copy(A); piv = zeros(Int,n)
    lu_ = best(()->(copyto!(W,A); _factor!(W,piv)); n=300); la = best(()->(copyto!(W,A); LAPACK.getrf!(W, piv)); n=300)
    sv = best(()->_solve!(st.U,1,W,piv))
    D = randn(n,n)+n*I; dl = best(()->(copyto!(W,D); _factor!(W,piv)); n=100); dla = best(()->(copyto!(W,D); LAPACK.getrf!(W,piv)); n=100)
    @printf("%-20s n=%3d  f %.2f us  J %.2f us = %.1f f (%d passes)  LU %.2f (lapack %.2f; dense %.2f vs %.2f)  solve %.2f us\n", name, n, 1e6f, 1e6j, j/f, cld(n+1,8), 1e6lu_, 1e6la, 1e6dl, 1e6dla, 1e6sv)
end
function timed(root, alg, h_max, t_end, c)
    s = Simulation(root; h_max, algorithm=alg); init!(s, c); run!(s; t_end); minimum((init!(s,c); @elapsed run!(s; t_end)) for _ in 1:3)
end
for (nm, root, c, te) in (("motor loop", loop(), set(u=(dist=0.0,)), 2.0), ("chain 100", chain(100), set(), 20.0))
    for (a, h) in ((Rodas5P(), 1), (Rodas5P(reltol=1e-6,abstol=1e-9), 1), (BS3(), 1), (DP5(), 1), (RK4(), nm[1]=='m' ? 1//30_000 : 1//3000))
        @printf("%-11s %-42s %.4f s\n", nm, a, timed(root, a, h, te, c))
    end
end
