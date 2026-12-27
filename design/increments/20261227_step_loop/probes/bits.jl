# The models and the hashing hooks of the probes that include it, on either tree. It is not
# run by itself. ENV["TREE"] is the tree, whose suite gives the imports and the fixtures.
using Redstone, StaticArrays, LinearAlgebra, ForwardDiff, Random, Test
const Rs = Redstone
let text = read(joinpath(ENV["TREE"], "test", "imports.jl"), String)
    text = replace(text, r"#.*" => "")
    for (head, mod) in (("import Redstone:", Redstone), ("import Redstone.Library:", Redstone.Library))
        body = split(split(text, head)[2], "import ")[1]
        for name in Symbol.(filter(!isempty, strip.(split(body, ','))))
            isdefined(mod, name) && (mod === Redstone ? Core.eval(Main, :(import Redstone: $name)) :
                                     Core.eval(Main, :(import Redstone.Library: $name)))
        end
    end
end
include(joinpath(ENV["TREE"], "test", "fixtures.jl"))
const OLD = isdefined(Rs, :frame!)
const Hooks = OLD ? Rs.FrameHooks : Rs.StepHooks
mutable struct H <: Hooks; h::UInt; n::Int; model::Any; end
OLD ? (@eval Rs.frame_top!(::H) = false) : (@eval Rs.step_start!(::H) = false)
mix(h, v::Float64) = hash(reinterpret(UInt64, v), h)
stores(e) = string([s === nothing ? nothing : s[] for s in e.sstores], [s === nothing ? nothing : s[] for s in e.mstores])
function Rs.settled!(k::H)
    e = k.model.exec
    k.h = hash(stores(e), foldl(mix, e.xbuf; init = mix(k.h, e.clock.t)))
    k.n += 1; false
end
plant(p) = Group((; c = Plant(), a = TickCounter()); input_wires = ("in" => "c/u",), sample_times = (; a = Absolute(p)))
saw(p) = Group((; c = Sawtooth(1.0), a = TickCounter()); sample_times = (; a = Absolute(p)))
stamps(p) = Group((; src = Sawtooth(1.0), s1 = Stamper(0.31), s2 = Stamper(0.335), s3 = Stamper(0.36)); local_wires = ("src/q" => "s1/sig", "src/q" => "s2/sig", "src/q" => "s3/sig"))
bounce(p) = Group((; b = Bouncer(1.0, 0.07), a = TickCounter()); sample_times = (; a = Absolute(p)))
# a fast oscillator under a relay: guards far from linear over a step, so the root-finding projects
osc(p) = Group((; f = TransferFunction(num = (1.0,), den = (0.02, 0.01, 1.0)), r = Relay(lower = -0.4, upper = 0.55), a = TickCounter());
               input_wires = ("in" => "f/u",), local_wires = ("f/y" => "r/u",), sample_times = (; a = Absolute(p)))
