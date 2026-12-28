# the held copy where much is held: 60 delays each feeding a limited integrator, 60 modes and 60 frozen cells
include("models.jl"); include("jac.jl")
using BenchmarkTools
ns(b) = minimum(b).time
N = 60
kids = (; (Symbol(:d, i) => UnitDelay(0.1i) for i in 1:N)..., (Symbol(:l, i) => LimitedIntegrator(lower = -1.0, upper = 1.0) for i in 1:N)...)
root = Group(kids; local_wires = (("d$i/y" => "l$i/u" for i in 1:N)..., ("l$i/out" => "d$i/u" for i in 1:N)...), sample_times = (; (Symbol(:d, i) => Absolute(1//50) for i in 1:N)...))
m = Model(build(root; activations = ACT); h_max = 1//200); init!(m); for _ in 1:101; step!(m); end
p = LiftPlan(m); J = zeros(N, N)
println("plain ", length(p.plain), " lifted ", length(p.lifted), " mode groups ", length(p.modes), " stores ", sum(g -> length(g.dst), p.modes), " A == ref ", jacobian_a!(J, p) == reference_A(m))
println("evaluate! f64 ", ns(@benchmark evaluate!($(m.executor))), " dual ", ns(@benchmark evaluate!($(p.dual))), " held copy ", ns(@benchmark refresh_held!($p)), " all ", ns(@benchmark refresh!($p)), " J ", ns(@benchmark jacobian_a!($J, $p)), " alloc ", allocated_bytes(jacobian_a!, J, p))
ex, d, b = m.executor, _scratch(m, D8).executor, m.deployment.build
function dictionary_lift!(d, ex, b)      # `_lifted`'s body over a scratch that exists
    copyto!(d.xbuf, ex.xbuf); Redstone._write_stores!(d, Redstone._held_values(ex))
    for face in b.structure.root_inputs; Redstone._copy_cell!(d, ex, ("", face)); end
    Redstone._establish_frozen!(d, ex, b); d.clock.t = ex.clock.t; nothing
end
dictionary_lift!(d, ex, b); println("the package's own copies, by dictionary: ", ns(@benchmark dictionary_lift!($d, $ex, $b)), " ns, ", allocated_bytes(dictionary_lift!, d, ex, b), " bytes; the whole `_lifted`: ", ns(@benchmark _lifted($m)), " ns")
