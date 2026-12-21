# pending_alloc.jl: bytes and objects of one `pending(handle, slot)`, for a
# Float64 face and an SVector{3,Float64} face, pending and not. From a tree's root:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no pending_alloc.jl
include(joinpath(pwd(), "test", "repl.jl"))
using Test; include(joinpath(pwd(), "test", "utils.jl"))
import Redstone: x_init, u_types, y_types, y_feedthrough

struct PendSink <: AbstractComponent end
x_init(::PendSink) = nothing
u_types(::PendSink) = (a = Float64, c = SVector{3,Float64})
y_types(::PendSink) = (y = Float64,)
y_feedthrough(::PendSink, (; u)) = (y = u.a + u.c[1],)

allocation_count(f::F, args::Vararg{Any,N}) where {F,N} = Base.@allocations keep_result(f, args...)

function figures(handle, slot)
    pending(handle, slot); pending(handle, slot)       # warm
    (allocated_bytes(pending, handle, slot), allocation_count(pending, handle, slot))
end

sim = Simulation(Group((; p = PendSink()); input_wires = ("a" => "p/a", "c" => "p/c")); Δt_frame = 1//10)
handle = attach!(sim, Pad("p"), Enumerated("a", "c"))
init!(sim, set(u = (a = 0.0, c = SVector(0.0, 0.0, 0.0))))
step!(sim)
for (slot, label) in ((1, "Float64"), (2, "SVector{3,Float64}"))
    @assert pending(handle, slot) === nothing
    bytes, objects = figures(handle, slot)
    println(label, " face, not pending: ", bytes, " B, ", objects, " objects")
end
stage!(handle, "a" => 1.5, "c" => SVector(1.0, 2.0, 3.0))
for (slot, label) in ((1, "Float64"), (2, "SVector{3,Float64}"))
    @assert pending(handle, slot) !== nothing
    bytes, objects = figures(handle, slot)
    println(label, " face, pending: ", bytes, " B, ", objects, " objects")
end
