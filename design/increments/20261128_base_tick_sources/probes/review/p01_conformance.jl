# Conformance probe: run from the review worktree as
#   julia --project=test -L test/repl.jl <this file>
failure(f) = try f(); nothing catch err err end
function report(label, f)
    println("== ", label)
    result = try
        f()
    catch err
        err
    end
    if result isa DiagnosticError
        for d in diagnostics(result)
            println("  REFUSED ", typeof(d), " parameter=", getfield(d, :parameter), " reason=", getfield(d, :reason),
                    hasfield(typeof(d), :paths) ? " paths=$(d.paths)" : "",
                    " value=", repr(getfield(d, :value)), " related=", repr(getfield(d, :related)),
                    hasfield(typeof(d), :grid) ? " grid=$(d.grid === nothing ? nothing : d.grid.admissible)" : "")
            println("  MESSAGE: ", first(split(message(d), '\n')))
        end
    elseif result isa Deployment
        println("  Δt_base = ", repr(result.Δt_base), "  rows = ", [(r.path, r.D, r.Φ, r.Δt) for r in result.schedule.rows],
                "  scopes = ", [(s.path, s.D, s.Φ) for s in result.schedule.scopes], "  warnings = ", result.warnings)
        println("  compact: ", sprint(show, result))
        body = descriptor(result).deployment
        println("  descriptor keys: ", keys(body)[1:4], "  schedule: ", body.schedule)
    else
        println("  OTHER: ", result)
    end
end

unanchored = build(Group((; a = TickCounter()); sample_times = (; a = Relative(3))))
anchored = build(Group((; a = TickCounter(), b = TickCounter());
                       sample_times = (; a = Absolute(1//50), b = Absolute(1//30))))
neither = build(Plant())
anchor_over_continuous = build(Group((; s = Group((; g = Gain(1.0)); input_wires = ("in" => "g/e",)));
                                     input_wires = ("in" => "s/in",),
                                     sample_times = (; s = Absolute(1//10, 1//20))))
mixed = build(Group((; a = TickCounter(), b = TickCounter());
                    sample_times = (; a = Absolute(1//50))))

report("1 unanchored, no keyword, frame 1//10", () -> Deployment(unanchored; Δt_frame = 1//10))
report("1b unanchored, no keyword, unsound frame 1e-3", () -> Deployment(unanchored; Δt_frame = 1e-3))
report("1c mixed (one anchored, one unanchored), no keyword", () -> Deployment(mixed; Δt_frame = 1//10))
report("2 anchored 50/30 Hz, no keyword, frame 1//10", () -> Deployment(anchored; Δt_frame = 1//10))
report("2b anchored, no keyword, unsound frame 1e-3", () -> Deployment(anchored; Δt_frame = 1e-3))
report("2c anchored, no keyword, frame missing", () -> Deployment(anchored))
report("3 neither, no keyword", () -> Deployment(neither; Δt_frame = 1//10))
report("3b neither, unticked_scope, no keyword", () -> Deployment(build(unticked_scope()); Δt_frame = 1//10))
report("4a unanchored, given 1//20", () -> Deployment(unanchored; Δt_frame = 1//10, Δt_base = 1//20))
report("4b anchored, given 1//300", () -> Deployment(anchored; Δt_frame = 1//10, Δt_base = 1//300))
report("4c anchored, given 1//100 (inadmissible)", () -> Deployment(anchored; Δt_frame = 1//10, Δt_base = 1//100))
report("4d neither, given 1//7", () -> Deployment(neither; Δt_frame = 1//10, Δt_base = 1//7))
report("4e neither, given 0.1 (inexact)", () -> Deployment(neither; Δt_frame = 1//10, Δt_base = 0.1))
report("4f neither, given -1 (range)", () -> Deployment(neither; Δt_frame = 1//10, Δt_base = -1))
report("4g unanchored, given 2^70 (range)", () -> Deployment(unanchored; Δt_frame = 1//10, Δt_base = big(2)^70))
report("5 anchor over continuous only, no keyword", () -> Deployment(anchor_over_continuous; Δt_frame = 1//10))
report("5b anchor over continuous only, given 1//40", () -> Deployment(anchor_over_continuous; Δt_frame = 1//10, Δt_base = 1//40))
report("5c anchor over continuous only, given 1//30 (inadmissible)", () -> Deployment(anchor_over_continuous; Δt_frame = 1//10, Δt_base = 1//30))
report("6 :derive on anchored", () -> Deployment(anchored; Δt_frame = 1//10, Δt_base = :derive))
report("6b :derive on neither", () -> Deployment(neither; Δt_frame = 1//10, Δt_base = :derive))
report("6c :derive on unanchored", () -> Deployment(unanchored; Δt_frame = 1//10, Δt_base = :derive))
# 7: a derived base tick that the lattice refuses: gcd(pool) = 1//2^40, frame 1//3^25.
fine = build(Group((; a = TickCounter()); sample_times = (; a = Absolute(1//2^40))))
report("7 derived 1//2^40 against frame 1//3^25", () -> Deployment(fine; Δt_frame = 1//3^25))
report("7b same at frame 1", () -> Deployment(fine; Δt_frame = 1))
report("7c given gcd(pool) at frame 1//3^25", () -> Deployment(fine; Δt_frame = 1//3^25, Δt_base = 1//2^40))
# Logging on derivation.
println("== 8 derivation logs")
using Test; const Logging = Base.CoreLogging
logs = Test.collect_test_logs(() -> Deployment(anchored; Δt_frame = 1//10); min_level = Logging.Debug)
println("  logs: ", logs[1])
# Simulation / Model through the sugar, no base tick.
println("== 9 Simulation with no base tick runs")
sim = Simulation(build(unticked_scope()); Δt_frame = 1//10)
init!(sim, set(u = (in = 1.0,)))
run!(sim; t_end = 1.0)
println("  lifecycle ", lifecycle(sim), "  y ", port(sim, "s/g", :out))
println(sprint(show, MIME("text/plain"), sim.model.deployment))
println("== 10 show anchor over continuous")
println(sprint(show, MIME("text/plain"), Deployment(anchor_over_continuous; Δt_frame = 1//10)))
println("== 11 equality none vs none, none vs given")
a = Deployment(neither; Δt_frame = 1//10); b = Deployment(neither; Δt_frame = 1//10); c = Deployment(neither; Δt_frame = 1//10, Δt_base = 1//10)
println("  a==b ", a == b, " hash ", hash(a) == hash(b), "  a==c ", a == c)
