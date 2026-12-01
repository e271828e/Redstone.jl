# B1: the 64-combination cap. A picker routes `a` only when every flag holds and never routes
# `c`; its flags are `N` `Bool` leaves of one input, or `N` `Bool` modes. At 64 combinations
# the member is still traced; at 128 it traces structurally. Also an enum of 65 instances.
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b1_cap.jl
include(joinpath(pwd(), "test/repl.jl"))
import Redstone.Library: Constant

struct FlagsPick{N} <: AbstractComponent end
x_init(::FlagsPick) = nothing
u_types(::FlagsPick{N}) where {N} = (a = Float64, b = Float64, c = Float64, flags = SVector{N, Bool})
y_types(::FlagsPick) = (y = Float64,)
y_direct(::FlagsPick, (; u)) = (y = all(u.flags) ? u.a : u.b,)

struct ModesPick{N} <: AbstractComponent end
x_init(::ModesPick) = nothing
m_init(::ModesPick{N}) where {N} = NamedTuple{ntuple(i -> Symbol(:m, i), N)}(ntuple(_ -> false, N))
u_types(::ModesPick) = (a = Float64, b = Float64, c = Float64)
y_types(::ModesPick) = (y = Float64,)
y_direct(::ModesPick, (; m, u)) = (y = all(values(m)) ? u.a : u.b,)

# An enum of 65 instances, the last one routing `a`.
@eval @enum Wide $(Symbol.(:W, 1:65)...)
struct WidePick <: AbstractComponent end
x_init(::WidePick) = nothing
u_types(::WidePick) = (a = Float64, b = Float64, c = Float64, which = Wide)
y_types(::WidePick) = (y = Float64,)
y_direct(::WidePick, (; u)) = (y = u.which === W65 ? u.a : u.b,)

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end
show_verdict(label, d) = println(rpad(label, 46), d === nothing ? "BUILDS" :
    "$(d.classification), dead $(d.dead), traced $(d.traced)")

loop(picker, through; flags = nothing) = Group((; p = picker, g = Gain(1.0));
    local_wires = ("p/y" => "g/e", "g/out" => "p/$through"),
    input_wires = Tuple(["$face" => "p/$face" for face in keys(u_types(picker)) if face !== through]))

for N in (6, 7)
    for through in (:a, :c)
        show_verdict("FlagsPick{$N} (inputs), loop through $through", refusal(loop(FlagsPick{N}(), through)))
        show_verdict("ModesPick{$N} (modes), loop through $through", refusal(loop(ModesPick{N}(), through)))
    end
end
for through in (:a, :c)
    show_verdict("WidePick (65 instances), loop through $through", refusal(loop(WidePick(), through)))
end
println()
for N in (6, 7)
    d = refusal(loop(FlagsPick{N}(), :c))
    println("FlagsPick{$N} through c: ", message(d))
end
println()
# The cost of the enumeration at the cap: a refused build at 64 combinations against one.
refusal(loop(FlagsPick{1}(), :a)); refusal(loop(FlagsPick{6}(), :a))
for N in (1, 6)
    seconds = minimum(@elapsed(refusal(loop(FlagsPick{N}(), :a))) for _ in 1:5)
    println("FlagsPick{$N}: a refused build in ", round(1000seconds; digits = 1), " ms")
end
