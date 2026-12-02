# Compile cost of one model in a fresh process, against a variant installed as a
# package: the compiler's own time from the root to the second frame.
#     MODEL=forty julia --startup-file=no -t 1 --project=bench/pkgs/<v>/test -L bench/pkgs/<v>/test/repl.jl bench/compile_bench.jl
import Redstone: Model, frame!
const MODEL = get(ENV, "MODEL", "chain")
wide = zero(SVector{100, Float64})
root, initial, kw =
    MODEL == "chain" ? (let N = 64, names = Tuple(Symbol(:g, i) for i in 1:N)
        Group(NamedTuple{(:plant, names...)}((Plant(), (Gain(1.0) for _ in 1:N)...));
              local_wires = (("plant/y" => "g1/e"), (("g$i/out" => "g$(i+1)/e") for i in 1:N-1)...),
              input_wires = ("in" => "plant/u",)) end, set(u = (in = 1.0,)), (;)) :
    MODEL == "forty" ? (Group(NamedTuple{ntuple(i -> Symbol(:m, i), 40)}(ntuple(_ -> feedback_model(), 40));
                              input_wires = ("ref" => ntuple(i -> "m$(i)/ref", 40),)),
                        set(u = (ref = 0.5,)), (;)) :
    # forty rotors with a projection and forty sawtooths with an event: the event set's walks
    MODEL == "rotors" ? (Group(NamedTuple{ntuple(i -> Symbol(:p, i), 40)}(
                             ntuple(_ -> Group((; rot = Rotor(), saw = Sawtooth(1.0))), 40))),
                         set(), (;)) :
    # a 100-wide update entry and a 100-wide handler: the bodies whose compile
    # time the gather barrier guards (test_executor.jl)
    MODEL == "delay" ? (Group((; k = Constant(wide), d = UnitDelay(wide)); local_wires = ("k/y" => "d/u",)),
                        set(), (; Δt_base = 1//100)) :
    (Group((; k = Constant(wide), r = Constant(false), d = Integrator(x0 = wide, reset = true));
           local_wires = ("k/y" => "d/u", "r/y" => "d/reset")), set(), (;))
Base.cumulative_compile_timing(true)
c0 = Base.cumulative_compile_time_ns()[1]
t0 = time_ns()
model = Model(root; Δt_frame = 1//100, kw...)
init!(model, initial)
frame!(model, 1); frame!(model, 2)
wall = (time_ns() - t0) / 1e9
compile_s = (Base.cumulative_compile_time_ns()[1] - c0) / 1e9
println("COMPILE ", basename(dirname(dirname(Base.active_project()))), " ", MODEL, " compile ",
        round(compile_s; digits = 3), " s  wall ", round(wall; digits = 3), " s")
