# Does a read that overlaps an advance return wrong values silently? The truth, boundary => (t, y), comes from
# an undisturbed twin. A raced series is wrong if its stamps are out of order or a value differs from the twin's.
include(joinpath(@__DIR__, "setup.jl"))
const ROWS = parse(Int, ENV["LOGMAX"]); const PRE = parse(Int, ENV["PRE"]); const POST = parse(Int, ENV["POST"])
const read_y = reads(y = get_output("c", :y))
sim_for() = Simulation(fed(Plant(), "u"); Δt_frame = 1//10)
twin = sim_for(); init!(twin, set(u = (in = 1.0,)); log_max = Inf); step!(twin; frames = PRE + POST)
ref = series(twin, read_y); const TRUTH = Dict(zip(ref.boundary, zip(ref.t, ref.y)))
println("distinct y in the twin: ", length(unique(ref.y)), " of ", length(ref.y))
function race(sim, seconds)
    counts = Dict{Symbol,Int}(); bump(k) = (counts[k] = get(counts, k, 0) + 1); sample = nothing
    t0 = time()
    while time() - t0 < seconds
        init!(sim, set(u = (in = 1.0,)); log_max = ROWS); step!(sim; frames = PRE)
        started = Threads.Atomic{Bool}(false)
        task = Threads.@spawn begin
            started[] = true
            try series(sim, read_y) catch err; err end
        end
        while !started[] end
        ENV["CONTROL"] == "1" && wait(task)
        wait_ns = rand(0:parse(Int, ENV["DELAY"])); t1 = time_ns(); while time_ns() - t1 < wait_ns end
        overlapped = !istaskdone(task)
        step!(sim; frames = POST)
        got = fetch(task)
        got isa Exception || overlapped || (bump(:finished_before_the_advance); ENV["CONTROL"] == "1" || continue)
        if got isa Exception
            bump(got isa DiagnosticError ? :refused : nameof(typeof(got)))
        else
            order = issorted(got.boundary; lt = <=)
            bad = findfirst(i -> !isequal(get(TRUTH, got.boundary[i], nothing), (got.t[i], got.y[i])), eachindex(got.y))
            bump(bad !== nothing ? :wrong_value : !order ? :out_of_order : :correct)
            if bad !== nothing && sample === nothing
                b = got.boundary[bad]; sample = (boundary = b, returned = got.y[bad], truth = get(TRUTH, b, nothing))
            end
        end
    end
    counts, sample
end
sim = sim_for(); race(sim, 1.0)
println("log_max=$ROWS pre=$PRE post=$POST ", race(sim, 15.0))
