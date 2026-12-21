# p5_stress.jl: the cell under real concurrency. Four stagers through one handle,
# each writing its eight Float64 faces and one SVector{3} face to one level per
# call; two readers polling `pending` on every face; the loop stepping. Checks a
# torn drained batch, a torn pending SVector, a level that goes back, and the last
# levels landing. From review_wt's root, at any thread count:
#   JULIA_LOAD_PATH="@" julia -t auto --project=test --startup-file=no ../review/p5_stress.jl [frames]
module P5
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))

struct Many <: AbstractComponent end
x_init(::Many) = nothing
const FACES = [(Symbol("f", i, "_", j) for j in 1:8) for i in 1:4]
u_types(::Many) = NamedTuple(vcat([Symbol("f", i, "_", j) => Float64 for i in 1:4 for j in 1:8],
                                  [Symbol("v", i) => SVector{3,Float64} for i in 1:4]))
y_types(::Many) = (y = Float64,)
y_feedthrough(::Many, (; u)) = (y = u.f1_1,)
names_of(i) = vcat([Symbol("f", i, "_", j) for j in 1:8], [Symbol("v", i)])
root() = Group((; m = Many());
               input_wires = Tuple(String(n) => "m/" * String(n) for i in 1:4 for n in names_of(i)))
cond() = set(u = NamedTuple(vcat([Symbol("f", i, "_", j) => 0.0 for i in 1:4 for j in 1:8],
                                 [Symbol("v", i) => SVector(0.0, 0.0, 0.0) for i in 1:4])))

function stager(handle, i, stop, last)
    names = Tuple(String.(names_of(i)))
    k = 0
    while !stop[]
        k += 1
        x = Float64(k)
        stage!(handle, names[1] => x, names[2] => x, names[3] => x, names[4] => x,
               names[5] => x, names[6] => x, names[7] => x, names[8] => x,
               names[9] => SVector(x, x, x))
        k % 64 == 0 && yield()
    end
    last[i] = k
end

function reader(handle, stop, bad)
    seen = zeros(36)
    reads = 0
    while !stop[]
        for slot in 1:36
            p = pending(handle, slot)
            reads += 1
            p === nothing && continue
            v = something(p)
            level = v isa SVector ? v[1] : v
            v isa SVector && !(v[1] == v[2] == v[3]) && (bad[1] += 1)     # torn slot
            level < seen[slot] && (bad[2] += 1)                          # a pending level went back
            seen[slot] = level
        end
        yield()
    end
    reads
end

function run(frames)
    sim = Simulation(root(); Δt_frame = 1 // 1000)
    handle = attach!(sim, Pad("many"), Greedy())
    init!(sim, cond())
    # slot of each face in the handle's claim
    slots = [findfirst(==(n), handle.writer.faces) for i in 1:4 for n in names_of(i)]
    stop, rstop = Threads.Atomic{Bool}(false), Threads.Atomic{Bool}(false)
    last, bad = zeros(Int, 4), zeros(Int, 2)
    stagers = [Threads.@spawn(stager(handle, i, stop, last)) for i in 1:4]
    readers = [Threads.@spawn(reader(handle, rstop, bad)) for _ in 1:2]
    drained, torn, regressed, lost_frames = zeros(4), 0, 0, 0
    t0 = time()
    for frame in 1:frames
        # readers stop first, since a read in progress makes the drain skip (§11.7)
        frame == frames && (stop[] = true; foreach(wait, stagers); rstop[] = true; foreach(wait, readers))
        wrote = step!(sim)
        for i in 1:4
            levels = [signal(sim, "", n) for n in names_of(i)]
            flat = vcat(levels[1:8], collect(levels[9]))
            torn += !allequal(flat)
            regressed += flat[1] < drained[i]
            drained[i] = flat[1]
        end
        yield()
    end
    reads = sum(fetch.(readers))
    (; threads = Threads.nthreads(), frames, seconds = round(time() - t0, digits = 1),
     torn, regressed, landed = drained == Float64.(last), last, reads,
     torn_pending = bad[1], pending_back = bad[2])
end
frames = isempty(ARGS) ? 20_000 : parse(Int, ARGS[1])
run(200)   # compile
println(run(frames))
println(run(frames))
end
