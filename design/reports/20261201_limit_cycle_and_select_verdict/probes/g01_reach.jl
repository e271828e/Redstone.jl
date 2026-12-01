# Finding 2: how far the verdict reaches. One loop per component that picks an input by a value
# the tracer cannot tag, each built with the selector at the arm outside the loop and at the arm
# inside it. Run from the worktree: julia --startup-file=no --project=test ../tutorial_4_inv_probes/g01_reach.jl
const WT = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_4_inv"
include(joinpath(WT, "test/repl.jl"))
import Redstone.Library: Constant, UnitDelay

@enum Who PILOT AUTO

# A user selector on a `Bool` input, by a branch.
struct BoolPick <: AbstractComponent end
x_init(::BoolPick) = nothing
u_types(::BoolPick) = (a = Float64, b = Float64, flag = Bool)
y_types(::BoolPick) = (y = Float64,)
y_direct(::BoolPick, (; u)) = (y = u.flag ? u.a : u.b,)

# The same by `ifelse`.
struct BoolPickBranchFree <: AbstractComponent end
x_init(::BoolPickBranchFree) = nothing
u_types(::BoolPickBranchFree) = (a = Float64, b = Float64, flag = Bool)
y_types(::BoolPickBranchFree) = (y = Float64,)
y_direct(::BoolPickBranchFree, (; u)) = (y = ifelse(u.flag, u.a, u.b),)

# A user selector on its own mode.
struct ModePick{E} <: AbstractComponent end
x_init(::ModePick) = nothing
m_init(::ModePick{E}) where {E} = (engaged = E,)
u_types(::ModePick) = (a = Float64, b = Float64)
y_types(::ModePick) = (y = Float64,)
y_direct(::ModePick, (; m, u)) = (y = m.engaged ? u.a : u.b,)

# A user selector on the sign of a `Float64` input fed from outside the loop.
struct SignPick <: AbstractComponent end
x_init(::SignPick) = nothing
u_types(::SignPick) = (a = Float64, b = Float64, k = Float64)
y_types(::SignPick) = (y = Float64,)
y_direct(::SignPick, (; u)) = (y = u.k > 0 ? u.a : u.b,)

half() = Fn{Float64}(v -> 0.5v)
half_pair() = Fn{SVector{2, Float64}}(v -> 0.5v)

# Each loop runs picker → gain → the picker's arm `a` (`in1`, `AUTO`), and the other arm is a root input.
loops = [
    "Select{Float64, Who}" => start -> Group((; k = Constant(start ? AUTO : PILOT), s = Select{Float64, Who}(), g = half());
        input_wires = ("pilot" => "s/PILOT",), local_wires = ("k/y" => "s/select", "g/y" => "s/AUTO", "s/y" => "g/u")),
    "Select behind a latch" => start -> Group((; k = UnitDelay(start ? AUTO : PILOT), s = Select{Float64, Who}(), g = half());
        input_wires = ("pilot" => "s/PILOT", "mode" => "k/u"), local_wires = ("k/y" => "s/select", "g/y" => "s/AUTO", "s/y" => "g/u")),
    "Switch{Float64}" => start -> Group((; k = Constant(start), s = Switch{Float64}(), g = half());
        input_wires = ("pilot" => "s/in2",), local_wires = ("k/y" => "s/select", "g/y" => "s/in1", "s/y" => "g/u")),
    "Switch{SVector{2, Float64}}" => start -> Group((; k = Constant(start), s = Switch{SVector{2, Float64}}(), g = half_pair());
        input_wires = ("pilot" => "s/in2",), local_wires = ("k/y" => "s/select", "g/y" => "s/in1", "s/y" => "g/u")),
    "user, branch on a Bool input" => start -> Group((; k = Constant(start), s = BoolPick(), g = half());
        input_wires = ("pilot" => "s/b",), local_wires = ("k/y" => "s/flag", "g/y" => "s/a", "s/y" => "g/u")),
    "user, ifelse on a Bool input" => start -> Group((; k = Constant(start), s = BoolPickBranchFree(), g = half());
        input_wires = ("pilot" => "s/b",), local_wires = ("k/y" => "s/flag", "g/y" => "s/a", "s/y" => "g/u")),
    "user, branch on its own mode" => start -> Group((; s = ModePick{start}(), g = half());
        input_wires = ("pilot" => "s/b",), local_wires = ("g/y" => "s/a", "s/y" => "g/u")),
    "user, branch on an outside Float64" => start -> Group((; k = Constant(start ? 1.0 : -1.0), s = SignPick(), g = half());
        input_wires = ("pilot" => "s/b",), local_wires = ("k/y" => "s/k", "g/y" => "s/a", "s/y" => "g/u")),
]

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end

for (label, loop_at) in loops, start in (false, true)
    d = refusal(loop_at(start))
    println(rpad(label, 36), start ? "selector at the loop's arm:  " : "selector at the other arm:   ",
            d === nothing ? "BUILDS" : "$(d.classification), dead $(d.dead), traced $(d.traced)")
end
println()
println(message(refusal(loops[1].second(false))))
println(message(refusal(loops[1].second(true))))
