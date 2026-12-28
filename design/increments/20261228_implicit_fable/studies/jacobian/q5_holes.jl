include("models.jl"); include("jac.jl")
strip(x) = ForwardDiff.value(x)
# x' = -λ x through each kind of hole, beside the same law with none
struct Direct <: AbstractComponent; λ::Float64; end
x_init(::Direct) = (x = 1.0,); u_types(::Direct) = (;); y_types(::Direct) = (y = Float64,)
y_state(::Direct, (; x)) = (y = x.x,); x_deriv(c::Direct, (; x)) = (x = -c.λ * x.x,)
struct Fed <: AbstractComponent; λ::Float64; end          # x' = -λ u, u = x by a wire
x_init(::Fed) = (x = 1.0,); u_types(::Fed) = (u = Float64,); y_types(::Fed) = (y = Float64,)
y_state(::Fed, (; x)) = (y = x.x,); x_deriv(c::Fed, (; u)) = (x = -c.λ * u.u,)
struct Mid <: AbstractComponent; λ::Float64; end          # half the law behind a mid-expression `value`
x_init(::Mid) = (x = 1.0,); u_types(::Mid) = (;); y_types(::Mid) = (y = Float64,)
y_state(::Mid, (; x)) = (y = x.x,); x_deriv(c::Mid, (; x)) = (x = -c.λ / 2 * x.x - c.λ / 2 * strip(x.x),)
struct PinnedOut <: AbstractComponent end                 # a pinned output that follows the state
x_init(::PinnedOut) = (x = 1.0,); u_types(::PinnedOut) = (u = Float64,); y_types(::PinnedOut) = (y = Pinned{Float64},)
y_state(::PinnedOut, (; x)) = (y = strip(x.x),); x_deriv(::PinnedOut, (; u)) = (x = -1000.0 * u.u,)
struct Sqrt <: AbstractComponent end                      # an infinite or indeterminate partial
x_init(::Sqrt) = (v = SVector(0.0, 0.0),); u_types(::Sqrt) = (;); y_types(::Sqrt) = (y = Float64,)
y_state(::Sqrt, (; x)) = (y = x.v[1],); x_deriv(::Sqrt, (; x)) = (v = -norm(x.v) * x.v - x.v,)
struct Kink <: AbstractComponent end                      # at the kink itself
x_init(::Kink) = (a = 0.0, b = 1.0); u_types(::Kink) = (;); y_types(::Kink) = (y = Float64,)
y_state(::Kink, (; x)) = (y = x.a,); x_deriv(::Kink, (; x)) = (a = -abs(x.a), b = -clamp(x.b, 0.0, 1.0) * 100)
struct Table <: AbstractComponent end                     # a stepwise lookup: the index hides the slope
x_init(::Table) = (x = 0.55,); u_types(::Table) = (;); y_types(::Table) = (y = Float64,)
y_state(::Table, (; x)) = (y = x.x,)
x_deriv(::Table, (; x)) = (x = -10 * round(Int, 100 * strip(x.x)) / 100,)
wired(c, y = "c/y") = Group((; c); local_wires = (y => "c/u",))
cases = ["direct" => Direct(1000.0), "wired" => wired(Fed(1000.0)),
    "Freeze" => Group((; c = Fed(1000.0), f = Freeze{Float64}()); local_wires = ("c/y" => "f/u", "f/y" => "c/u")),
    "Fn to Pinned" => Group((; c = Fed(1000.0), f = Fn{Float64, Pinned{Float64}}(strip)); local_wires = ("c/y" => "f/u", "f/y" => "c/u")),
    "Pinned y" => wired(PinnedOut()), "mid value" => Mid(1000.0), "norm at 0" => Sqrt(), "kinks" => Kink(), "table index" => Table()]
for (name, root) in cases
    model = Model(build(root; activations = ACT); h_max = 1//100000)
    init!(model); step!(model)
    name in ("norm at 0", "kinks") && init!(model)     # at the point itself
    n = length(model.executor.xbuf); A, Bf, Bc, x₀, f₀ = zeros(n, n), zeros(n, n), zeros(n, n), zeros(n), zeros(n)
    jacobian_a!(A, LiftPlan(model)); jacobian_fwd!(Bf, model, x₀, f₀); jacobian_ctr!(Bc, model, x₀, f₀)
    println(rpad(name, 14), " A = ", A, "  linearize = ", reference_A(model), "  B fwd = ", round.(Bf; sigdigits = 7), "  B ctr = ", round.(Bc; sigdigits = 7))
end
# what a zero in A does to a linearly implicit Euler step on x' = -1000 x, h = 0.01, 20 steps
for (name, J) in ("exact" => -1000.0, "B" => -1000.0000003, "A through Freeze" => 0.0, "A through mid value" => -500.0)
    x = 1.0
    for _ in 1:20; x += 0.01 * (-1000x) / (1 - 0.01 * J); end
    println("linearly implicit Euler with J from ", rpad(name, 20), " x(0.2) = ", x)
end
