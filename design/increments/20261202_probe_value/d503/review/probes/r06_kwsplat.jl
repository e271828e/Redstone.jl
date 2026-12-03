# A keyword splat on the unparameterized name: not vararg, so the chain calls it.
struct KVP{T}; a::T; b::T; end
KVP(; kw...) = KVP(values(kw)...)
struct PV{P} <: AbstractComponent end
x_init(::PV) = nothing
u_types(::PV{P}) where {P} = (q = P,)
y_types(::PV) = (s = Float64,)
y_feedthrough(::PV, _) = (s = 1.0,)
println("isva: ", which(KVP, Tuple{}).isva)
r = try build(Group((; c = PV{KVP{Float64}}()); input_wires = ("in" => "c/q",))); "built" catch err; "threw " * string(typeof(err)) * ": " * first(split(sprint(showerror, err), '\n')) end
println(r)
for i in 1:2
    r = try build(Group((; c = PV{KVP{Float64}}()); input_wires = ("in" => "c/q",))); "built" catch err; "threw " * first(split(sprint(showerror, err), '\n')) * " | cause " * string(typeof(err.carried.cause)) end
    println("rerun $i: ", r)
end
