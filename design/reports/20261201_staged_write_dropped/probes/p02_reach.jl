# The reach: one root primitive with a face per type, each mismatch sent down both write paths.
module Reach
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, u_types, y_types, y_direct, Simulation, init!, step!, run!, stage!,
    latest, set, override, gather, get_input_face

@enum Mode OFF ON
module Foreign; @enum Mode OFF ON; end

struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (flag = Bool, gain = Float64, count = Int, single = Float32, vec = SVector{3,Float64},
                   mode = Mode, pair = @NamedTuple{a::Float64, b::Float64})
y_types(::Sink) = (out = Float64,)
y_direct(::Sink, (; u)) = (out = u.gain,)
Redstone.probe_value(::Type{@NamedTuple{a::Float64, b::Float64}}) = (a = 0.0, b = 0.0)

base() = set(u = (flag = false, gain = 0.0, count = 0, single = 0.0f0, vec = SVector(0.0, 0.0, 0.0), mode = OFF,
                  pair = (a = 0.0, b = 0.0)))

harness(sim) = only(w for w in latest(sim).status.writers if w.who == "harness")

function staged(face, value)
    sim = Simulation(Sink(); Δt_frame = 1//10)
    init!(sim, base())
    returned = try
        repr(stage!(sim, String(face) => value))
    catch err
        return "THROWS to the caller: " * first(split(sprint(showerror, err), '\n'))
    end
    step!(sim)
    record = harness(sim)
    now = gather(latest(sim), get_input_face(face in (:flag, :gain, :count, :single, :vec, :mode, :pair) ? face : :gain))
    isempty(record.recent) ? "applied, face reads $(repr(now))" :
        "returns $returned, DROPPED, face reads $(repr(now)); status: " * join((nameof(typeof(d)) for d in record.recent), ", ")
end

function conditioned(face, value)
    sim = Simulation(Sink(); Δt_frame = 1//10)
    try
        init!(sim, override(base(), set(u = NamedTuple{(face,)}((value,)))))
        "accepted, face reads $(repr(gather(latest(sim), get_input_face(face))))"
    catch err
        "REFUSED: " * replace(sprint(showerror, err), r"\s*\n\s*" => " ")
    end
end

cases = [
    ("foreign enum for an enum", :mode, Foreign.ON),
    ("the model's own enum", :mode, ON),
    ("an Int for an enum", :mode, 1),
    ("a Symbol for an enum", :mode, :ON),
    ("Float64 1.0 for a Bool", :flag, 1.0),
    ("Float64 0.5 for a Bool", :flag, 0.5),
    ("Int 1 for a Bool", :flag, 1),
    ("Int 2 for a Bool", :flag, 2),
    ("Int 2 for a Float64", :gain, 2),
    ("Bool true for a Float64", :gain, true),
    ("a String for a Float64", :gain, "2.0"),
    ("nothing for a Float64", :gain, nothing),
    ("NaN for a Float64", :gain, NaN),
    ("Int 2^53+1 for a Float64 (loss)", :gain, 2^53 + 1),
    ("Float64 2.5 for an Int (loss)", :count, 2.5),
    ("Float64 2.0 for an Int", :count, 2.0),
    ("Float64 0.1 for a Float32 (loss)", :single, 0.1),
    ("Float64 1e40 for a Float32 (overflow)", :single, 1e40),
    ("a Vector of length 2 for an SVector{3}", :vec, [1.0, 2.0]),
    ("a Vector of length 3 for an SVector{3}", :vec, [1.0, 2.0, 3.0]),
    ("a Tuple of length 3 for an SVector{3}", :vec, (1.0, 2.0, 3.0)),
    ("a scalar for an SVector{3}", :vec, 1.0),
    ("a NamedTuple in another order", :pair, (b = 1.0, a = 2.0)),
    ("a NamedTuple of Ints", :pair, (a = 1, b = 2)),
    ("a NamedTuple with a field missing", :pair, (a = 1.0,)),
    ("an unknown face", :mod, ON),
]

for (label, face, value) in cases
    println("## ", label, "  [", face, " <= ", repr(value), "]")
    println("   condition: ", conditioned(face, value))
    println("   staged:    ", staged(face, value))
end

println("## the key itself")
for key in (:gain, "gain", 1)
    sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
    stage!(sim, key => 3.0); step!(sim)
    println("   key ", repr(key), ": gain reads ", gather(latest(sim), get_input_face(:gain)), "; recent: ",
            [nameof(typeof(d)) for d in harness(sim).recent])
end
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
try stage!(sim, "gain", 3.0) catch err; println("   stage!(sim, \"gain\", 3.0): ", first(split(sprint(showerror, err), '\n'))) end
try stage!(sim, (gain = 3.0,)) catch err; println("   stage!(sim, (gain = 3.0,)): ", first(split(sprint(showerror, err), '\n'))) end

println("## a batch with one bad entry: the rest stands")
sim = Simulation(Sink(); Δt_frame = 1//10); init!(sim, base())
stage!(sim, "gain" => 4.0, "mode" => Foreign.ON, "count" => 7); step!(sim)
println("   gain ", gather(latest(sim), get_input_face(:gain)), ", count ", gather(latest(sim), get_input_face(:count)),
        ", mode ", gather(latest(sim), get_input_face(:mode)), "; recent: ", [nameof(typeof(d)) for d in harness(sim).recent])
end
