# p6_convert.jl: a `convert` that returns another type than its target, staged
# through a handle. Run from review_base's root (the parent) and review_wt's (the tip):
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../review/p6_convert.jl
module P6
include(joinpath(pwd(), "test", "repl.jl"))
using Test
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, b = Float64, c = SVector{3,Float64})
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a + u.b + u.c[1],)
root() = Group((; s = Sink()); input_wires = ("a" => "s/a", "b" => "s/b", "c" => "s/c"))
cond() = set(u = (a = 0.0, b = 0.0, c = SVector(0.0, 0.0, 0.0)))
struct Narrow; x::Float64; end
struct Wide; x::Float64; end
struct Huge; x::Float64; end
Base.convert(::Type{Float64}, n::Narrow) = Float32(n.x)
Base.convert(::Type{Float64}, w::Wide) = (w.x, w.x, w.x)
Base.convert(::Type{Float64}, h::Huge) = ntuple(_ -> h.x, 64)    # 512 B into an 8 B slot
sim = Simulation(root(); Δt_frame = 1 // 1000)
handle = attach!(sim, Pad("p"), Enumerated("a", "b", "c"))
init!(sim, cond())
show_try(label, f) = println(label, ": ", try; f(); catch err; "threw " * string(typeof(err)); end)
show_try("Narrow(0.1) to a, stage!", () -> stage!(handle, "a" => Narrow(0.1)))
step!(sim); println("  a = ", signal(sim, "", :a), "  diagnostics ", length((@atomic handle.diag_cell.batch).ring))
stage!(handle, "b" => 7.0, "c" => SVector(1.0, 2.0, 3.0))
show_try("Wide(5.0) to a beside pending b and c, stage!", () -> stage!(handle, "a" => Wide(5.0)))
println("  pending b ", pending(handle, 2), " c ", pending(handle, 3))
step!(sim); println("  a = ", signal(sim, "", :a), " b = ", signal(sim, "", :b), " c = ", signal(sim, "", :c))
if get(ENV, "HUGE", "0") == "1"
    show_try("Huge(1.0) to a", () -> stage!(handle, "a" => Huge(1.0)))
    step!(sim); GC.gc(); println("  survived a = ", signal(sim, "", :a))
end
end
