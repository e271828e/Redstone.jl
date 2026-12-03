# The first build of a fleet under four spellings of the root's input wires.
#     FLEET=n WIRES=closure|loop|single|nospecialize|pairs julia --trace-compile=stderr --trace-compile-timing ... first_build_wires.jl
#   closure       the cursor report's: a closure over a generator and `Iterators.flatten`
#   loop          a closure with a plain loop
#   single        a closure with one `input_passthrough` call, the idiom of `Group`'s docstring
#   nospecialize  a callable that takes the group unspecialized
#   pairs         plain pairs, no function of the group
include(joinpath(@__DIR__, "common.jl"))
mark(name) = (println(stderr, "MARK ", name); flush(stderr))

const FACES = ("h_ref", "V_ref", "δe_pilot", "δt_pilot", "mode")
struct Wires{N} <: Function
    names::N
end
(w::Wires)(@nospecialize(g)) = Tuple(Iterators.flatten(
    input_passthrough(g, string(name); prefix = string(name, "_")) for name in w.names))

function looped(names)
    function (g)
        out = Pair{String,String}[]
        for name in names
            append!(out, input_passthrough(g, string(name); prefix = string(name, "_")))
        end
        Tuple(out)
    end
end

# The documented idiom: one `input_passthrough` call in a closure, the other
# aircraft's wires as plain pairs beside it.
function single(names)
    rest = Tuple(string(name, "_.", face) => string(name, "/", face) for name in names[2:end] for face in FACES)
    g -> (input_passthrough(g, "a1"; prefix = "a1_")..., rest...)
end

function root_of(n, wires)
    names = Tuple(Symbol(:a, i) for i in 1:n)
    children = NamedTuple{names}(Tuple(one_aircraft() for _ in 1:n))
    input_wires = wires == "closure" ? (g -> Tuple(Iterators.flatten(
                      input_passthrough(g, string(name); prefix = string(name, "_")) for name in names))) :
                  wires == "loop" ? looped(names) :
                  wires == "nospecialize" ? Wires(names) :
                  wires == "single" ? single(names) :
                  Tuple(string(name, "_.", face) => string(name, "/", face) for name in names for face in FACES)
    Group(children; input_wires)
end

n = parse(Int, get(ENV, "FLEET", "10"))
wires = get(ENV, "WIRES", "closure")
one_aircraft()
root_of(1, wires)
mark("root")
t0 = @elapsed (root = root_of(n, wires))
mark("first")
t1 = @elapsed (b = R.build(root; activations = ACTS))
mark("second")
t2 = @elapsed R.build(root; activations = ACTS)
mark("end")
@printf("WIRES %-12s fleet %3d root %6.3f s first build %7.3f s second %6.3f s root inputs %d type %d chars\n",
        wires, n, t0, t1, t2, length(b.structure.root_inputs), length(string(typeof(root))))
