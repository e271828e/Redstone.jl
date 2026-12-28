# A nominal model that is itself at a `Dual`: the values' Jacobian from a `ServiceDual` scratch fed values, the solve with a `Dual`
# right-hand side, and what the partials of an implicit step then are.
include("models.jl"); include("jac.jl"); include("lu.jl")
using BenchmarkTools
struct UserTag end
const U = ForwardDiff.Dual{UserTag,Float64,2}
val(x) = Redstone._drop_partials(x)
"""A `ServiceDual` scratch in step with a model at any scalar, by the package's own dictionaries: values alone."""
function scratch_of(model)
    b = model.deployment.build; s = _scratch(model, D8); src = model.executor
    Redstone._write_stores!(s.executor, Redstone._held_values(src))
    for face in b.structure.root_inputs
        a, c = s.executor.act.layout.addr[("", face)], src.act.layout.addr[("", face)]
        v = Redstone.gather_cell(src.table, c)
        Redstone.scatter_cell!(s.executor.table, a, Redstone._embed(_port_type(a), v, x -> D8(val(x))))
    end
    Redstone._establish_frozen!(s.executor, src, b)
    s.executor
end
function jac_values!(J, ex, src)
    for i in eachindex(src.xbuf); ex.xbuf[i] = D8(val(src.xbuf[i]), NOSEED); end
    ex.clock.t = D8(val(src.clock.t), NOSEED)
    n = length(src.xbuf)
    for lo in 1:8:n
        hi = min(lo + 7, n)
        for k in lo:hi; ex.xbuf[k] = D8(ForwardDiff.value(ex.xbuf[k]), SEEDS[k-lo+1]); end
        evaluate!(ex)
        for k in lo:hi, i in 1:n; J[i, k] = ForwardDiff.partials(ex.ẋbuf[i])[k-lo+1]; end
        for k in lo:hi; ex.xbuf[k] = D8(ForwardDiff.value(ex.xbuf[k]), NOSEED); end
    end
    J
end
"""Linearly implicit Euler, or backward Euler by a simplified Newton whose test reads values alone and then takes `extra` iterations."""
function run_implicit(model::Model{T}, h, steps; newton = false, extra = 0) where {T}
    ex, s = model.executor, scratch_of(model); n = length(ex.xbuf); J, W, p = zeros(n, n), zeros(n, n), zeros(Int, n); iters = 0
    for _ in 1:steps
        x₀, t = copy(ex.xbuf), ex.clock.t
        jac_values!(J, s, ex); W .= -h .* J; for i in 1:n; W[i, i] += 1; end; @assert plain_lu!(W, p) == 0
        if newton
            left = -1
            ex.clock.t = t + h
            while left != 0
                evaluate!(ex); r = ex.xbuf .- x₀ .- h .* ex.ẋbuf; plain_solve!(W, p, r); ex.xbuf .-= r; iters += 1
                left < 0 ? (maximum(abs ∘ val, r) < 1e-9 && (left = extra)) : (left -= 1)
            end
        else
            evaluate!(ex); k = copy(ex.ẋbuf); plain_solve!(W, p, k); ex.xbuf .= x₀ .+ h .* k; ex.clock.t = t + h
        end
    end
    copy(ex.xbuf), iters / steps
end
at_a(T, a) = (m = Model(chain(4), T; h_max = 1//100); init!(m, set(u = (a = a, b = -0.2))); m)
for (name, kw) in ("linearly implicit Euler" => (;), "backward Euler, test on values" => (newton = true,), "  one more iteration" => (newton = true, extra = 1), "  two more" => (newton = true, extra = 2))
    h, N = 0.05, 20
    xf, it = run_implicit(at_a(Float64, 0.5), h, N; kw...)
    xd, _ = run_implicit(at_a(U, U(0.5, ForwardDiff.Partials((1.0, 0.0)))), h, N; kw...)
    δ = 1e-5
    fd = (run_implicit(at_a(Float64, 0.5 + δ), h, N; kw..., extra = 6)[1] .- run_implicit(at_a(Float64, 0.5 - δ), h, N; kw..., extra = 6)[1]) ./ 2δ
    dx = [ForwardDiff.partials(v, 1) for v in xd]
    println(rpad(name, 32), " values bitwise as at Float64: ", val.(xd) == xf, "  iterations a step ", it, "  partials' largest error ", maximum(abs, dx .- fd), " of ", maximum(abs, fd))
end
# J itself, from the same point at the two scalars, with the held cells, stores and inputs of a `Dual` model
m64, mU = at_a(Float64, 0.5), at_a(U, U(0.5, ForwardDiff.Partials((1.0, 0.0)))); J1, J2 = zeros(8, 8), zeros(8, 8)
jac_values!(J1, scratch_of(m64), m64.executor); jac_values!(J2, scratch_of(mU), mU.executor); println("J from Float64 and from Dual nominal bitwise: ", J1 == J2)
r = Model(rig(); h_max = 1//200); init!(r, rig_init()); rU = Model(rig(), U; h_max = 1//200); init!(rU, set(u = (gain = 0.4, cmd = 1.0, ref = 1.0, wind = U(0.1, ForwardDiff.Partials((1.0, 0.0))))))
K1, K2 = zeros(14, 14), zeros(14, 14); jac_values!(K1, scratch_of(r), r.executor); jac_values!(K2, scratch_of(rU), rU.executor); println("the rig likewise at boundary zero: ", K1 == K2)
# the nested scratch, whose Jacobian carries partials
Nest = ForwardDiff.Dual{Redstone.ServiceTag,U,8}
for (name, root) in ("chain4" => chain(4), "Freeze" => Group((; i = FirstOrderLag(τ = 1.0), f = Freeze{Float64}()); local_wires = ("i/y" => "f/u", "f/y" => "i/u")))
    println("a scratch at Dual{ServiceTag,Dual{User,Float64,2},8} on ", name, ": ", try
        m = Model(root, Nest; h_max = 1//100); e64 = Model(root; h_max = 1//100).executor
        string("builds, evaluate! ", minimum(@benchmark evaluate!($(m.executor))).time, " ns against ", minimum(@benchmark evaluate!($e64)).time)
    catch err; first(split(sprint(showerror, err), "\n"), 2) end)
end
