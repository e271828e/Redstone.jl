# --- the artifacts' renderings (§9.2, §13.7, D-257; increment 48) --------------
# Each build-side and deployment artifact prints itself: the compact form on
# `show(io, x)` and the tables on `MIME"text/plain"`. The exact blocks below are
# `MultiRate`'s at `h = 1//500`, whose rows and hyperperiod §9.2's worked example
# fixes; the anchored `1//500`/`1//10, 1//150` group is the guard's long case.

# The REPL form.
plain(x) = sprint(show, MIME("text/plain"), x)

# The bytes the log line names, from the size of a slot: `boundaries` slots
# written, and the default bound's `65536 + 2` slots.
function log_bytes(sim, boundaries)
    slot_bytes = sim.run.log.slot_bytes
    "$(Base.format_bytes(boundaries * slot_bytes)) written, " *
        "$(Base.format_bytes(65538 * slot_bytes)) reserved"
end

# The one-line form: what a container or `repr` prints.
compact(x) = sprint(show, x)

# The anchored group of `test_discrete.jl`'s attribution test, derived at
# `h = 1//1500` with no keyword: `H = lcm D₀(i) = 150`, past the chart guard.
function anchored_group()
    comp = Group((; a = TickCounter(), b = TickCounter());
                 sample_times = (; a = Absolute(1//500), b = Absolute(1//10, 1//150)))
    @test_logs Deployment(build(comp); h_max = 1//1500)
end

# The framework status built by hand (§11.8), no run needed: a counter record
# holding `number` `MalformedDatum`s and nothing else.
malformed_counts(number::Int) = merge(NO_COUNTS, (malformed = number,))

# A device's record with `total` occurrences in all, the last ones this
# boundary's: `retained` in the ring, then `suppressed` refused past it. The
# retained ones are numbered by their place in the run's account.
function malformed_record(total::Int, retained::Int, suppressed::Int)
    first_retained = total - suppressed - retained + 1
    WriterStatus("device 1 (Parser)",
                 [MalformedDatum("datum $k") for k in first_retained:first_retained + retained - 1],
                 malformed_counts(suppressed), malformed_counts(total), 1.0e9, :running)
end

# A writer with no task and no occurrences: the harness's and the loop's shape.
quiet_record(who::String) = WriterStatus(who, MalformedDatum[], NO_COUNTS, NO_COUNTS,
                                         nothing, nothing)

hand_status(device_record::WriterStatus; pacer = PacerStatus(nothing)) =
    FrameworkStatus([device_record, quiet_record("harness"), quiet_record("loop")], pacer)

const QUIET_STATUS = """
FrameworkStatus: 3 writers, no occurrences, unpaced
  device 1 (Parser): running, heartbeat 1.0e9, no occurrences
  harness: no occurrences
  loop: no occurrences
  pacer: unpaced, debt 0.0 s, peak 0.0 s, no overruns, no reanchors, 0.0 s forgiven, no waits, 0.0 s waited, no oversleeps, 0.0 s overslept"""

const MULTIRATE_STRUCTURE = """
Structure: 4 components, 1 anchor, 1 rate scope; root inputs: none
  components:
    path       tier        anchor  Dₐ  Φₐ  rates
    src        continuous  A₀      1   0   —
    fcs/inner  discrete    A₀      1   0   fcs = Relative(1, 0) → inner = Relative(1, 0)
    fcs/outer  discrete    A₀      5   2   fcs = Relative(1, 0) → outer = Relative(5, 2)
    gnss       discrete    A₁      1   0   gnss = Absolute(1//50, 0//1)
  rate scopes:
    path  key  anchor  Dₐ  Φₐ
    fcs   fcs  A₀      1   0
  anchors:
    anchor  Δt       τ     scope  key
    A₀      Δt_base  0//1  —      —
    A₁      1//50    0//1  root   gnss
  grid:
    admissible: gcd(pool)/Q, coarsest 1//50
    pool:
      `sample_times` at the root component, key `gnss`  period 1//50  ×1
    primes: 50 = 2·5²
      2   gnss period
      5²  gnss period
  output routes:
    inner → fcs/y_inner → fcs/inner/out
    outer → fcs/y_outer → fcs/outer/out
    gnss → gnss/out"""

const MULTIRATE_OUTPUTS = """
Outputs: execution order over 4 components
  component  stage 1  stage 2
  src        out      —
  fcs/inner  —        out
  gnss       —        out
  fcs/outer  —        out"""

const MULTIRATE_SCHEDULE = """
Schedule: 3 rows, 1 rate scope, hyperperiod 10 base ticks
  path       anchor  D₀  Φ₀  Δt     rates
  fcs/inner  A₀      1   0   0.002  fcs = Relative(1, 0) → inner = Relative(1, 0)
  fcs/outer  A₀      5   2   0.01   fcs = Relative(1, 0) → outer = Relative(5, 2)
  gnss       A₁      10  0   0.02   gnss = Absolute(1//50, 0//1)
  rate scopes:
    path  key  anchor  D₀  Φ₀
    fcs   fcs  A₀      1   0
  hyperperiod chart, 10 base ticks:
               0
    fcs/inner  ●●●●●●●●●●
    fcs/outer  ··●····●··
    gnss       ●·········"""

# The schedule's block of the same deployment's own form (D-471): the four
# frames' symbols, the seconds exact, and the `Schedule`'s chart.
const MULTIRATE_DEPLOYED_SCHEDULE = """
schedule: 3 rows, 1 rate scope, hyperperiod 10 base ticks
  Δt_base: 1//500, the coarsest admissible 1//50 divided by 10
  anchors:
    anchor  Δt      τ     D₀  Φ₀
    A₀      1//500  0//1  1   0
    A₁      1//50   0//1  10  0
  components:
    path       anchor  Dₐ  Φₐ  D₀  Φ₀  Δt      τ
    fcs/inner  A₀      1   0   1   0   1//500  0//1
    fcs/outer  A₀      5   2   5   2   1//100  1//250
    gnss       A₁      1   0   10  0   1//50   0//1
  rate scopes:
    path  key  anchor  Dₐ  Φₐ  D₀  Φ₀  Δt      τ
    fcs   fcs  A₀      1   0   1   0   1//500  0//1
  hyperperiod chart, 10 base ticks:
               0
    fcs/inner  ●●●●●●●●●●
    fcs/outer  ··●····●··
    gnss       ●·········"""

# The schedule's block of a deployment's REPL form, from its heading to the
# line before the warnings, without the two spaces it is nested by.
function schedule_block(deployment)
    lines = split(plain(deployment), '\n')
    first_line = findfirst(startswith("  schedule:"), lines)
    last_line = findfirst(startswith("  warnings"), lines) - 1
    [chopprefix(line, "  ") for line in lines[first_line:last_line]]
end

function show_compact_forms(multirate, deployed, pendulum, pendulum_deployed)
    @testset "the compact forms are one line with the counts (§9.2, D-257)" begin
        @test compact(multirate.structure) == "Structure(4 components, 1 anchor, 1 rate scope)"
        @test compact(pendulum.structure) == "Structure(1 component, no anchors, no rate scopes)"
        @test compact(multirate.outputs) == "Outputs(4 components)"
        @test compact(multirate.events) == "Events(no events over 4 components)"
        @test compact(build(Motor(1.0)).events) == "Events(1 event over 1 component)"
        @test compact(deployed.schedule) == "Schedule(3 rows, hyperperiod 10 base ticks)"
        @test compact(pendulum_deployed.schedule) == "Schedule(no rows)"
        @test compact(multirate) == "Build(4 components, activations: Float64)"
        # A second activation lists after the nominal one, whatever the dictionary's
        # order; on its own build, since the others print the shared one.
        activated = build(MultiRate())
        activation(activated, D8)
        @test compact(activated) == "Build(4 components, activations: Float64, $(D8))"
        @test compact(deployed) ==
              "Deployment(RK4(), h_max = 1//500; Δt_base = 1//500)"
        for x in (multirate.structure, multirate.outputs, multirate.events, deployed.schedule,
                  multirate, deployed)
            @test !occursin('\n', compact(x))
            @test repr(x) == compact(x)
        end
    end
end

function show_structure_tables(multirate, pendulum)
    @testset "Structure: the component, rate-scope and anchor tables (§9.2, D-257)" begin
        @test plain(multirate.structure) == MULTIRATE_STRUCTURE
        # The `Dₐ` and `Φₐ` columns are the fold's timing, row by row.
        for (entry, line) in zip(multirate.structure.components, split(MULTIRATE_STRUCTURE, '\n')[4:7])
            columns = split(line)
            @test columns[1] == entry.path && parse.(Int, columns[4:5]) == [entry.timing.D, entry.timing.Φ]
        end
        # The `A₀` row is always present, `Δt_base` symbolic and no declaring scope.
        @test occursin("\n    A₀      Δt_base  0//1  —      —", plain(multirate.structure))
        # A primitive at the root is the one component, at path `root`, with no
        # rate-scope block and its root input on the heading.
        text = plain(pendulum.structure)
        @test startswith(text, "Structure: 1 component, no anchors, no rate scopes; root inputs: u\n")
        @test occursin("\n    root  continuous  A₀      1   0   —\n", text)
        @test !occursin("rate scopes:", text)
        @test occursin("\n  anchors:\n    anchor  Δt       τ     scope  key\n    A₀      Δt_base  0//1  —      —", text)
        @test count('\n', text) == 6
    end
end

function show_grid_report(multirate, pendulum, group)
    @testset "Structure: the grid report under the anchor table, and no block with no anchors (§9.2, D-466)" begin
        # Derived from the anchors, the grid block's lines re-indented under
        # `grid:`, between the anchor table and the routes.
        @test occursin("    A₁      1//50    0//1  root   gnss\n  grid:\n" *
                       "    admissible: gcd(pool)/Q, coarsest 1//50\n", plain(multirate.structure))
        @test occursin("      5²  gnss period\n  output routes:\n", plain(multirate.structure))
        # A driving offset's repair rides its pool row, as in the refusals.
        text = plain(group.build.structure)
        @test occursin("\n  grid:\n    admissible: gcd(pool)/Q, coarsest 1//1500\n    pool:\n" *
                       "      `sample_times` at the root component, key `a`  period 1//500  ×10\n" *
                       "      `sample_times` at the root component, key `b`  period 1//10   ×1\n" *
                       "      `sample_times` at the root component, key `b`  offset 1//150  ×3   " *
                       "declaring 3//500 or 1//125 keeps 1//500\n" *
                       "    primes: 1500 = 2²·3·5³\n", text)
        # No anchor, no block.
        @test !occursin("grid", plain(pendulum.structure))
        @test !occursin("grid", plain(build(routed_pair()).structure))
    end
end

function show_face_routes(multirate, pendulum)
    @testset "Structure: the root faces' routes, one line per route (§9.2, §13.7, D-257)" begin
        # After the anchors, each side's block: the face's bare name, then every
        # hop as `path/name`, ending at the terminal. The root input fans out
        # through `pair`'s face, so it prints one line per consumer; `pair`'s own
        # routes print nowhere.
        text = plain(build(routed_pair()).structure)
        @test endswith(text, "\n  anchors:\n" *
                             "    anchor  Δt       τ     scope  key\n" *
                             "    A₀      Δt_base  0//1  —      —\n" *
                             "  input routes:\n" *
                             "    u → pair/u → pair/a/e\n" *
                             "    u → pair/u → pair/b/e\n" *
                             "  output routes:\n" *
                             "    y → pair/y → pair/a/out")
        # A root face fanned out at the root level itself prints each route once.
        @test endswith(plain(build(FannedLoops(2)).structure),
                       "\n  input routes:\n" *
                       "    ref → loops/l1/ref → loops/l1/sum/a\n" *
                       "    ref → loops/l2/ref → loops/l2/sum/a")
        # A side with no root face prints no block.
        @test !occursin("input routes:", plain(multirate.structure))
        @test !occursin("routes:", plain(pendulum.structure))
    end
end

function show_pinned_routes()
    @testset "Structure: an input route ending at a pinning consumer is marked with its cause (§9.2, §13.7, D-468)" begin
        # One root input fanned out to a tolerant gain, a discrete consumer and a
        # `Pinned` entry, a second read by the tolerant gain alone: each mark
        # names its consumer's cause, in one column after the widest route, and
        # an unpinned route carries none.
        text = plain(build(pinned_fanout()).structure)
        @test endswith(text, "\n  input routes:\n" *
                             "    in → g/e\n" *
                             "    in → acc/e  pinned by tier\n" *
                             "    in → p/e    pinned by declaration\n" *
                             "    free → h/e")
        # A primitive root prints no routes, so its pin shows in no mark.
        @test !occursin("pinned", plain(build(PinnedGain()).structure))
        @test !occursin("pinned", plain(build(routed_pair()).structure))
    end
end

function show_outputs_order(multirate)
    @testset "Outputs: the execution order with each stage's ports (§9.2, D-257, D-261)" begin
        @test plain(multirate.outputs) == MULTIRATE_OUTPUTS
        # Inside the `Build` the same table, indented, and under it the one
        # feedthrough edge, `fcs/outer`'s, fed by `gnss`'s stage-2 port;
        # `fcs/inner` and `gnss` read `src.out`, a stage-1 port, so they add none.
        text = plain(multirate)
        @test occursin("\n" * join("  " .* split(MULTIRATE_OUTPUTS, '\n'), "\n") * "\n", text)
        @test occursin("\n  feedthrough: gnss/out → fcs/outer/in\n", text)
    end
end

function show_events_rows(multirate)
    @testset "Events: one row per declaring component (§9.2, D-257)" begin
        @test plain(multirate.events) == "Events: no events over 4 components"
        @test plain(build(Motor(1.0)).events) ==
              "Events: 1 event over 1 component\n" *
              "  component  events                  bundle\n" *
              "  root       start => non_localized  (x, m, u, y, t)"
        @test occursin("\n  Events: 1 event over 1 component\n" *
                       "    component  events             bundle\n" *
                       "    root       wrap => localized  (x, y, t)\n", plain(build(Sawtooth(1.0))))
    end
end

function show_schedule_rows(deployed, pendulum_deployed, group)
    @testset "Schedule: the rows and the hyperperiod chart (§9.2, D-257)" begin
        @test plain(deployed.schedule) == MULTIRATE_SCHEDULE
        lines = split(plain(deployed.schedule), '\n')
        @test lines[end-2:end] == ["    fcs/inner  ●●●●●●●●●●",
                                   "    fcs/outer  ··●····●··",
                                   "    gnss       ●·········"]
        # The gate, computed here: `●` exactly where `(n − Φ₀) % D₀ == 0`.
        rows = deployed.schedule.rows
        hyperperiod = lcm([row.D for row in rows])
        @test hyperperiod == 10
        for (row, line) in zip(rows, lines[end-2:end])
            chart = collect(last(split(line)))
            @test length(chart) == hyperperiod
            @test [n for n in 0:hyperperiod-1 if chart[n+1] == '●'] ==
                  [n for n in 0:hyperperiod-1 if (n - row.Φ) % row.D == 0]
        end
        # The guard is binary: past 100 base ticks the chart's place holds one line.
        text = plain(group.schedule)
        @test startswith(text, "Schedule: 2 rows, hyperperiod 150 base ticks\n")
        @test endswith(text, "\n  hyperperiod: 150 base ticks, chart omitted")
        @test !occursin("●", text) && !occursin("hyperperiod chart", text)
        # Two coprime periods past 2^40 base ticks: a hyperperiod past `Int`,
        # printed whole, and the deployment's plain form whole too.
        coprime = Deployment(build(Group((; a = TickCounter(), b = TickCounter());
                                         sample_times = (; a = Relative(2^40 + 15),
                                                           b = Relative(2^40 + 61))));
                             h_max = 1, Δt_base = 1)
        hyperperiod = lcm(big(2^40 + 15), big(2^40 + 61))
        @test hyperperiod > typemax(Int)
        @test compact(coprime.schedule) == "Schedule(2 rows, hyperperiod $hyperperiod base ticks)"
        @test endswith(plain(coprime.schedule),
                       "\n  hyperperiod: $hyperperiod base ticks, chart omitted")
        @test occursin("\n  schedule: 2 rows, hyperperiod $hyperperiod base ticks\n", plain(coprime))
        @test last(schedule_block(coprime)) ==
              "  hyperperiod: $hyperperiod base ticks, chart omitted"
        # No rows: the heading alone, no chart line at all.
        @test plain(pendulum_deployed.schedule) == "Schedule: no rows"
        # A hyperperiod of one base tick takes the singular, in both forms and
        # on the chart's heading.
        single_tick = Deployment(build(TickCounter()); h_max = 1//10, Δt_base = 1//10)
        @test compact(single_tick.schedule) == "Schedule(1 row, hyperperiod 1 base tick)"
        @test split(plain(single_tick.schedule), '\n')[[1, 4]] ==
              ["Schedule: 1 row, hyperperiod 1 base tick", "  hyperperiod chart, 1 base tick:"]
        @test schedule_block(single_tick)[1] == "schedule: 1 row, hyperperiod 1 base tick"
    end
end

function show_build_summary(multirate, pendulum)
    @testset "Build: the summary and its parts (§9.2, D-257)" begin
        text = plain(multirate)
        @test startswith(text, "Build: 4 components (1 continuous, 3 discrete); activations: Float64; no warnings\n")
        @test occursin("\n" * join("  " .* split(MULTIRATE_STRUCTURE, '\n'), "\n") * "\n", text)
        @test endswith(text, "\n  Events: no events over 4 components\n  warnings: none")
        # The feedthrough line lists every edge, consumers in execution order,
        # or `none`.
        @test occursin("\n  feedthrough: sum/e → ctl/e, ctl/out → plant/u\n", plain(build(feedback_model())))
        text = plain(pendulum)
        @test startswith(text, "Build: 1 component (1 continuous, 0 discrete); activations: Float64; no warnings\n")
        @test occursin("\n  feedthrough: none\n", text)
        # A build with a warning names it on the heading and lists its logline.
        warned = @test_logs (:warn, r"^EmptyFaceSelection") build(SelectedNothing(Gain(2.0), Gain(3.0)))
        text = plain(warned)
        @test startswith(text, "Build: 2 components (2 continuous, 0 discrete); activations: Float64; 1 warning\n")
        @test endswith(text, "\n  warnings:\n    " * logline(only(warnings(warned))))
    end
end

function show_deployment_parameters(multirate, deployed, pendulum_deployed, group)
    @testset "Deployment: the parameters, the schedule's block and the warnings, with no grid block (§9.2, D-257, D-466, D-471)" begin
        text = plain(deployed)
        @test startswith(text, "Deployment: RK4(), h_max = 1//500, attempt_budget = 7; " *
                               "Δt_base = 1//500; firing_budget = 4, " *
                               "localization_reltol = 1.0e-6, localization_budget = 8\n" *
                               "  build: Build(4 components, activations: Float64)\n")
        # The warnings follow the schedule directly: the grid report is the
        # structure's to print, with or without an anchor.
        @test endswith(text, "\n" * join("  " .* split(MULTIRATE_DEPLOYED_SCHEDULE, '\n'), "\n") *
                             "\n  warnings: none")
        @test !occursin("grid:", text)
        # The block is the deployment's own: the `Schedule`'s lines, with their
        # float `Δt` and their rate chains, are not nested in it.
        @test !occursin("Schedule:", text) && !occursin("0.002", text) && !occursin("Relative", text)
        # A width in seconds prints in the relative one's place, and an adaptive
        # method's floor after its step bound (§10.2, §10.4).
        adaptive = Deployment(multirate; h_max = 1//500, Δt_base = 1//500, h_min = 1//10^6,
                              algorithm = BS3(), localization_abstol = 1e-9)
        @test startswith(plain(adaptive), "Deployment: BS3(reltol = 0.001, abstol = 1.0e-6), " *
                                          "h_max = 1//500, h_min = 1//1000000, h_max_start = 1//500, attempt_budget = 7; " *
                                          "Δt_base = 1//500; firing_budget = 4, " *
                                          "localization_abstol = 1.0e-9, localization_budget = 8\n")
        # A derived base tick prints as a given one, and raises no warning (D-485).
        text = plain(group)
        @test endswith(text, "    hyperperiod: 150 base ticks, chart omitted\n" *
                             "  warnings: none")
        @test !occursin("\n  grid:", text)
        text = plain(pendulum_deployed)
        @test endswith(text, "\n  build: Build(1 component, activations: Float64)\n  schedule: no rows\n" *
                             "  warnings: none")
    end
end

function show_deployment_no_base_tick()
    @testset "Deployment: with no base tick the parameters omit it, and a schedule with no rows prints its heading alone (§9.2, D-484, D-496)" begin
        unbound = Deployment(build(unticked_scope()); h_max = 1//100)
        @test compact(unbound) == "Deployment(RK4(), h_max = 1//100)"
        @test startswith(plain(unbound), "Deployment: RK4(), h_max = 1//100, attempt_budget = 7; firing_budget = 4, ")
        # A rate scope with no discrete member: nothing ticks, so the block is
        # its heading, which still counts the scope. The scope's row is the
        # `Schedule`'s own to print.
        @test schedule_block(unbound) == ["schedule: no rows, 1 rate scope"]
        @test endswith(plain(unbound.schedule), "\n    path  key  anchor  D₀  Φ₀\n    s     s    A₀      2   1")
        # A given base tick is printed among the parameters, and the block
        # stays its heading.
        given = Deployment(build(unticked_scope()); h_max = 1//100, Δt_base = 1//300)
        @test compact(given) == "Deployment(RK4(), h_max = 1//100; Δt_base = 1//300)"
        @test schedule_block(given) == ["schedule: no rows, 1 rate scope"]
        # An anchor over continuous components derives a base tick, and still
        # nothing ticks: no admissible line, no anchor table, no scope row.
        anchored = Deployment(build(Group((; s = Group((; g = Gain(1.0)); input_wires = ("in" => "g/e",)));
                                          input_wires = ("in" => "s/in",),
                                          sample_times = (; s = Absolute(1//50, 1//100))));
                              h_max = 1//100)
        @test compact(anchored) == "Deployment(RK4(), h_max = 1//100; Δt_base = 1//100)"
        @test schedule_block(anchored) == ["schedule: no rows, 1 rate scope"]
    end
end

function show_deployment_frames(multirate)
    @testset "Deployment: each row under the four frames' symbols, the seconds exact (§9.2, D-471, D-478)" begin
        # An anchor off the origin, with a member off its own: every pair of the
        # two tables differs from its neighbours, so no column stands for another.
        nested = build(Group((; g = Group((; a = TickCounter(), b = TickCounter());
                                          sample_times = (; a = Relative(3, 1), b = Relative(2))));
                             sample_times = (; g = Absolute(1//50, 1//100))))
        block = schedule_block(Deployment(nested; h_max = 1//100, Δt_base = 1//200))
        @test block[1:12] == ["schedule: 2 rows, 1 rate scope, hyperperiod 24 base ticks",
                              "  Δt_base: 1//200, the coarsest admissible 1//100 divided by 2",
                              "  anchors:",
                              "    anchor  Δt      τ       D₀  Φ₀",
                              "    A₀      1//200  0//1    1   0",
                              "    A₁      1//50   1//100  4   2",
                              "  components:",
                              "    path  anchor  Dₐ  Φₐ  D₀  Φ₀  Δt     τ",
                              "    g/a   A₁      3   1   12  6   3//50  3//100",
                              "    g/b   A₁      2   0   8   2   1//25  1//100",
                              "  rate scopes:",
                              "    path  key  anchor  Dₐ  Φₐ  D₀  Φ₀  Δt     τ"]
        @test block[13] == "    g     g    A₁      1   0   4   2   1//50  1//100"
        # The composition law, read off the printed cells (D-478):
        # `D₀(i) = Dₐ(i)·D₀(a)`, `Φ₀(i) = Φ₀(a) + Φₐ(i)·D₀(a)`, `Δt = D₀·Δt_base`
        # and `τ = Φ₀·Δt_base`.
        (D_anchor, Φ_anchor) = parse.(Int, split(block[6])[4:5])
        for line in block[9:10]
            (D_a, Φ_a, D_0, Φ_0) = parse.(Int, split(line)[3:6])
            @test (D_0, Φ_0) == (D_a * D_anchor, Φ_anchor + Φ_a * D_anchor)
            @test split(line)[7:8] == [repr(D_0 * 1//200), repr(Φ_0 * 1//200)]
        end
        # Three base ticks of 1//10: the deployment prints the period exact,
        # where the schedule's row prints the float nearest it (D-454).
        thirds = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(3))));
                            h_max = 1//10, Δt_base = 1//10)
        @test schedule_block(thirds)[7] == "    a     A₀      3   0   3   0   3//10  0//1"
        @test occursin("\n  a     A₀      3   0   0.3  a = Relative(3, 0)\n", plain(thirds.schedule))
        # A base tick coarser than the step: the anchors' counts are in base
        # ticks, never in steps.
        coarse = schedule_block(Deployment(multirate; h_max = 1//500, Δt_base = 1//100))
        @test coarse[2] == "  Δt_base: 1//100, the coarsest admissible 1//50 divided by 2"
        @test coarse[5:6] == ["    A₀      1//100  0//1  1   0", "    A₁      1//50   0//1  2   0"]
        @test coarse[9:11] == ["    fcs/inner  A₀      1   0   1   0   1//100  0//1",
                               "    fcs/outer  A₀      5   2   5   2   1//20   1//50",
                               "    gnss       A₁      1   0   2   0   1//50   0//1"]
        # Two rate scopes on two anchors, each off `(1, 0)`: a scope's row
        # takes its own `(Dₐ, Φₐ)`, never its neighbour's.
        two = build(Group((; g = Group((; a = TickCounter()); sample_times = (; a = Relative(2))),
                             h = Group((; b = TickCounter()); sample_times = (; b = Relative(1))));
                          sample_times = (; g = Relative(3, 1), h = Absolute(1//25, 1//50))))
        @test schedule_block(Deployment(two; h_max = 1//100, Δt_base = 1//100))[12:14] ==
              ["    path  key  anchor  Dₐ  Φₐ  D₀  Φ₀  Δt      τ",
               "    g     g    A₀      3   1   3   1   3//100  1//100",
               "    h     h    A₁      1   0   4   2   1//25   1//50"]
        # A period whose seconds leave `Int`: the product is taken wide.
        wide = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(2^40 + 15))));
                          h_max = 2^31 - 1, Δt_base = (2^31 - 1)//2^31)
        @test split(schedule_block(wide)[7])[7] == repr(big(2^40 + 15) * ((2^31 - 1)//2^31))
        @test_throws OverflowError (2^40 + 15) * ((2^31 - 1)//2^31)
        # A discrete primitive at the root reads `root`, in the table and on
        # the chart, whose one column is a base tick.
        @test schedule_block(Deployment(build(TickCounter()); h_max = 1//10, Δt_base = 1//10))[5:end] ==
              ["  components:",
               "    path  anchor  Dₐ  Φₐ  D₀  Φ₀  Δt     τ",
               "    root  A₀      1   0   1   0   1//10  0//1",
               "  hyperperiod chart, 1 base tick:",
               "          0",
               "    root  ●"]
    end
end

function show_deployment_coarsest_tick(multirate, deployed, group)
    @testset "Deployment: the base tick against the coarsest admissible one, where the structure has anchors (§9.2, D-466, D-471)" begin
        admissible(deployment) = schedule_block(deployment)[2]
        # A tenth of the coarsest, which the structure's grid block names.
        @test admissible(deployed) == "  Δt_base: 1//500, the coarsest admissible 1//50 divided by 10"
        @test occursin("admissible: gcd(pool)/Q, coarsest 1//50", plain(multirate.structure))
        # The coarsest itself drops the clause, given or derived.
        @test admissible(Deployment(multirate; h_max = 1//50, Δt_base = 1//50)) ==
              "  Δt_base: 1//50, the coarsest admissible"
        @test admissible(group) == "  Δt_base: 1//1500, the coarsest admissible"
        # An offset sets the coarsest below every period: `gcd(1//50, 1//100)`.
        nested = build(Group((; g = Group((; a = TickCounter()); sample_times = (; a = Relative(2))));
                             sample_times = (; g = Absolute(1//50, 1//100))))
        @test admissible(Deployment(nested; h_max = 1//100, Δt_base = 1//300)) ==
              "  Δt_base: 1//300, the coarsest admissible 1//100 divided by 3"
        # No anchors: every base tick is admissible, and the block has no line.
        thirds = Deployment(build(Group((; a = TickCounter()); sample_times = (; a = Relative(3))));
                            h_max = 1//10, Δt_base = 1//10)
        @test admissible(thirds) == "  anchors:"
        @test !occursin("coarsest admissible", plain(thirds))
    end
end

function show_deployment_chart(multirate)
    @testset "Deployment: the chart is its `Schedule`'s, one column per base tick over one hyperperiod, whatever the step (§9.2, D-471, D-585)" begin
        chart(deployment) = (block = schedule_block(deployment);
                             block[findfirst(startswith("  hyperperiod"), block):end])
        # Steps longer than a base tick, off its multiples and shorter.
        for (h_max, Δt_base) in ((1//100, 1//500), (3//1000, 1//500), (1//500, 1//100))
            deployment = Deployment(multirate; h_max, Δt_base)
            @test chart(deployment) == split(plain(deployment.schedule), '\n')[end-length(chart(deployment))+1:end]
        end
        @test chart(Deployment(multirate; h_max = 3//1000, Δt_base = 1//500)) ==
              split(MULTIRATE_SCHEDULE, '\n')[end-4:end]
        # The guard is binary, at 100 columns: the chart prints whole at 100
        # and its place holds one line at 101.
        ticking(D) = build(Group((; a = TickCounter()); sample_times = (; a = Relative(D))))
        @test chart(Deployment(ticking(100); h_max = 1, Δt_base = 1)) ==
              ["  hyperperiod chart, 100 base ticks:",
               "       " * join(rpad(string(k), 10) for k in 0:10:80) * "90",
               "    a  ●" * "·"^99]
        @test chart(Deployment(ticking(101); h_max = 1, Δt_base = 1)) ==
              ["  hyperperiod: 101 base ticks, chart omitted"]
        # The widest label sets the chart's first column.
        long = build(Group((; a_very_long_name = TickCounter());
                           sample_times = (; a_very_long_name = Relative(2))))
        @test chart(Deployment(long; h_max = 1//50, Δt_base = 1//100)) ==
              ["  hyperperiod chart, 2 base ticks:",
               "                      0",
               "    a_very_long_name  ●·"]
    end
end

function show_status_compact()
    @testset "the status's compact form is one line with the counts (§11.8, D-257)" begin
        @test compact(hand_status(malformed_record(0, 0, 0))) ==
              "FrameworkStatus(3 writers, no occurrences, unpaced)"
        @test compact(hand_status(malformed_record(21, 16, 5))) ==
              "FrameworkStatus(3 writers, 21 occurrences, unpaced)"
        paced = hand_status(malformed_record(0, 0, 0);
                            pacer = PacerStatus(2.0, 0.0, 0.0, 0, 0, 0.0, 3, 0.25, 0, 0.0))
        @test compact(paced) == "FrameworkStatus(3 writers, no occurrences, pace = 2.0)"
        for x in (hand_status(malformed_record(21, 16, 5)), paced)
            @test !occursin('\n', compact(x))
            @test repr(x) == compact(x)
        end
    end
end

function show_status_writers()
    @testset "the status renders each writer, the pacer's line last (§11.8, §10.7)" begin
        # A quiet status: every writer's heading says so, and the device's alone
        # carries a task state and a heartbeat, the raw value and no verdict.
        @test plain(hand_status(malformed_record(0, 0, 0))) == QUIET_STATUS
        paced = hand_status(malformed_record(0, 0, 0);
                            pacer = PacerStatus(2.0, 0.5, 0.75, 1, 1, 0.5, 3, 0.25, 2, 0.125))
        @test last(split(plain(paced), '\n')) ==
              "  pacer: pace = 2.0, debt 0.5 s, peak 0.75 s, 1 overrun, 1 reanchor, " *
              "0.5 s forgiven, 3 waits, 0.25 s waited, 2 oversleeps, 0.125 s overslept"

        # Under the cap, the kind's count line and every retained occurrence.
        lines = split(plain(hand_status(malformed_record(3, 3, 0))), '\n')
        @test lines[2] == "  device 1 (Parser): running, heartbeat 1.0e9"
        @test lines[3] == "    MalformedDatum: 3 occurrences"
        @test lines[4:6] == ["      " * logline(MalformedDatum("datum $k")) for k in 1:3]
        @test lines[7] == "  harness: no occurrences"
    end
end

function show_status_cap()
    @testset "a writer × kind prints in full up to 25 occurrences, then count-only (§11.8, D-136)" begin
        @test STATUS_MAXLOG == 25
        # Total 30 with ten retained and none suppressed: occurrences 21–30 are
        # this boundary's, and the first five of them fill the cap.
        lines = split(plain(hand_status(malformed_record(30, 10, 0))), '\n')
        @test lines[3] == "    MalformedDatum: 30 occurrences"
        @test lines[4:8] == ["      " * logline(MalformedDatum("datum $k")) for k in 21:25]
        @test lines[9] == "  harness: no occurrences"

        # Far past the cap: the count line and this boundary's suppressed count
        # alone, no occurrence printed.
        lines = split(plain(hand_status(malformed_record(1482, 16, 100))), '\n')
        @test lines[3:5] == ["    MalformedDatum: 1482 occurrences",
                             "      100 suppressed this boundary",
                             "  harness: no occurrences"]

        # A live status renders the same way: the occurrence in full on the
        # snapshot whose delta carries it, its count line on every later one.
        sim = Simulation(two_root_inputs(); h_max = 1//10)
        handle = attach!(sim, Pad("p"), Enumerated("a"); required = false)
        init!(sim, set(u = (a = 0.0, b = 0.0)))
        report!(handle, MalformedDatum("one"))       # folded at step 1's start
        run!(sim; t_end = 0.5)
        first_step, final = plain(status_series(sim).status[2]), plain(latest(sim).status)
        rendered = logline(MalformedDatum("one"))
        @test occursin("\n    MalformedDatum: 1 occurrence\n      $rendered\n", first_step)
        @test occursin("\n    MalformedDatum: 1 occurrence\n", final) && !occursin(rendered, final)
    end
end

function show_simulation_forms()
    @testset "Simulation: the state, the input mode, the deployment's compact form, the outcome, the log, the devices and the status (§9.2, §12.6, D-476, D-497)" begin
        deployment_line = "  deployment: Deployment(RK4(), h_max = 1//10)"
        sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
        @test plain(sim) == join(["Simulation: built", "  input mode: live", deployment_line, "  log: no boundaries, 0 bytes written, 0 bytes reserved",
                                  "  devices: none", "  warnings: none"], "\n")
        @test compact(sim) == "Simulation(built)"
        attach!(sim, TailProbe(), NoClaim())
        init!(sim, set(u = (in = 1.0,)); log_signals = false, log_status = false)
        # The status is the last published one, boundary zero's here: a built
        # simulation has none to print.
        @test plain(sim) == join(["Simulation: initialized at t = 0.0", "  input mode: live", deployment_line,
                                  "  log: off", "  devices: device 1 (TailProbe)",
                                  "  status: FrameworkStatus(3 writers, no occurrences, unpaced)",
                                  "  warnings: none"], "\n")
        quiet_line = "  status: FrameworkStatus(2 writers, no occurrences, unpaced)"
        # Each termination source with what it holds; `HookedRamp` and `Tripwire`
        # are test_failures.jl's.
        requested = Simulation(tick_alarmed(); h_max = 1//10, Δt_base = 1//10)
        init!(requested)
        run!(requested; t_end = 5.0)
        # a discrete model, so its deployment binds the base tick it was given
        ticked_line = "  deployment: Deployment(RK4(), h_max = 1//10; Δt_base = 1//10)"
        @test plain(requested) ==
              join(["Simulation: stopped at t = 0.9", "  input mode: live", ticked_line,
                    "  termination: ModelRequestedStop at t = 0.9, by stop/y, reason \"three ticks counted\"",
                    "  log: 10 boundaries, " * log_bytes(requested, 10), "  devices: none", quiet_line, "  warnings: none"], "\n")
        @test compact(requested) == "Simulation(stopped at t = 0.9)"
        ended = Simulation(fed(Plant(), "u"); h_max = 1//10)
        init!(ended, set(u = (in = 1.0,)))
        run!(ended; t_end = 0.5)
        @test occursin("\n  termination: EndTimeReached at t = 0.5\n  log: 6 boundaries, " * log_bytes(ended, 6) * "\n", plain(ended))
        record = termination(ended)
        with_residue = TerminationRecord(record.t, record.policy, record.source,
                                         [quiet_record("loop"), quiet_record("device 1")])
        @test compact(with_residue) == "TerminationRecord(EndTimeReached at t = 0.5, 2 residue records)"
        departed = TerminationRecord(record.t, record.policy, DeviceDeparted("device 1 (Pad)", :crashed), [])
        @test compact(departed) == "TerminationRecord(DeviceDeparted at t = 0.5, device 1 (Pad) crashed)"
        replayed = Simulation(fed(Plant(), "u"); h_max = 1//10)
        replay!(replayed, trace(ended))
        step!(replayed; steps = 2)
        @test compact(replayed) == "Simulation(initialized at t = 0.2)"
        @test startswith(plain(replayed), "Simulation: initialized at t = 0.2\n  input mode: replay\n")
        ramp = HookedRamp()
        stopped = Simulation(hooked_ramp(ramp); h_max = 1//10)
        ramp.hook[] = () -> stop!(stopped)
        init!(stopped)
        run!(stopped; t_end = 5.0)
        @test occursin("\n  termination: ControlRequestedStop at t = 0.3, by code\n", plain(stopped))
        errored = Simulation(fed(Tripwire(0.05), "arm"); h_max = 1//10)
        init!(errored, set(u = (in = true,)))
        failure(() -> run!(errored; t_end = 5.0))
        # A running loop's log goes unread; a rostered device makes the loop yield
        # every 1 ms, as in test_log.jl's gate.
        racing = Simulation(fed(Plant(), "u"); h_max = 1//100000)
        attach!(racing, TailProbe(), NoClaim())
        init!(racing, set(u = (in = 0.0,)); log_max = 16)
        # A `t_end` no run reaches: the test's own stop ends the run, after the read.
        task = Threads.@spawn run!(racing; t_end = 1.0e6)
        while lifecycle(racing) !== :running && !istaskdone(task)
            yield()
        end
        text = plain(racing)
        stop!(racing)
        wait(task)
        @test startswith(text, "Simulation: running at t = ") && !occursin("\n  log:", text)
        # The status is read as any task reads it, so a running simulation prints
        # the last one published, boundary zero's or a step's.
        @test occursin("\n  devices: device 1 (TailProbe)\n  status: FrameworkStatus(", text)
        # The clock where the step threw, past the record's last published boundary.
        @test startswith(plain(errored), "Simulation: errored at t = 0.05\n")
        @test occursin("\n  termination: LoopError at t = 0.0, StepError\n  log: 1 boundary, " * log_bytes(errored, 1) * "\n", plain(errored))
        # A runtime warning lives in the status, never in the artifacts' lists
        # (§13.2): a claimed face written through the harness writer is counted
        # on the status line, above `warnings: none`. `step!` spawns no task, so
        # the count holds on every thread layout.
        claimed = Simulation(two_root_inputs(); h_max = 1//10)
        attach!(claimed, Pad("d"), Enumerated("a"))
        init!(claimed, set(u = (a = 0.0, b = 0.0)))
        stage!(claimed, "a" => 1.0)
        @test occursin("\n  status: FrameworkStatus(3 writers, no occurrences, unpaced)\n", plain(claimed))
        step!(claimed; steps = 1)
        @test endswith(plain(claimed), "\n  devices: device 1 (Pad)\n" *
                                       "  status: FrameworkStatus(3 writers, 1 occurrence, unpaced)\n" *
                                       "  warnings: none")
        # A door that throws at boundary zero leaves the simulation built, and
        # the earlier run's status off its display; `Mine` is fixtures.jl's.
        warm = Simulation(fed(Mine(), "sig"); h_max = 1//10)
        init!(warm, set(u = (in = false,)))
        step!(warm; steps = 1)
        failure(() -> init!(warm, set(u = (in = true,))))
        @test lifecycle(warm) === :built && latest(warm) !== nothing
        @test !occursin("status:", plain(warm))
    end
end

function show_one_line_forms()
    @testset "a group, a model, a checkpoint, a trace and a termination record print on one line (§9.2, §12.6)" begin
        tree = fed(Plant(), "u")
        @test compact(tree) == plain(tree) == "Group(c)"
        @test compact(Group((;))) == "Group(—)"
        @test compact(Group((; rig = tree, legs = (Plant(), Plant())))) == "Group(rig, legs)"
        model = Model(tree; h_max = 1//10)
        @test compact(model) == "Model(1 component at Float64, not consistent)"
        init!(model, set(u = (in = 1.0,)))
        @test compact(model) == "Model(1 component at Float64, consistent at t = 0.0)"
        @test plain(model) ==
              join(["Model: consistent at t = 0.0", "  scalar: Float64",
                    "  build: Build(1 component, activations: Float64)",
                    "  deployment: " * compact(model.deployment)], "\n")
        @test compact(checkpoint(model)) == "ModelState(t = 0.0)"
        # A `Dual`'s clock prints its value.
        dual = Model(tree, D8; h_max = 1//10)
        init!(dual, set(u = (in = 1.0,)); t0 = 1//2)
        @test compact(dual) == "Model(1 component at $(D8), consistent at t = 0.5)"
        sim = Simulation(tree; h_max = 1//10)
        init!(sim, set(u = (in = 1.0,)); t0 = 1)
        step!(sim)
        stage!(sim, "in" => 2.0)
        run!(sim; t_end = 1.3)
        @test compact(checkpoint(sim)) == plain(checkpoint(sim)) == "Checkpoint(t = 1.3)"
        @test compact(trace(sim)) == "Trace(t = 1.0 to 1.3, 1 batch)"
        @test compact(termination(sim)) == "TerminationRecord(EndTimeReached at t = 1.3)"
        @test occursin("\n  termination: EndTimeReached at t = 1.3\n", plain(sim))
    end
end

function show_series_table()
    @testset "Series: the boundaries' span and each column's element type (§11.2, D-476)" begin
        sim = Simulation(fed(Plant(), "u"); h_max = 1//10)
        read_set = reads(y = get_output("c", :y), input = get_input("", :in))
        @test plain(series(sim, read_set)) ==
              join(["Series: no boundaries", "  column  eltype", "  y       Float64", "  input   Float64"], "\n")
        @test plain(series(sim, reads())) == "Series: no boundaries"          # no columns, no table
        @test compact(series(sim, read_set)) == "Series(no boundaries; y, input)"
        @test plain(status_series(sim)) == "StatusSeries: no boundaries"
        init!(sim, set(u = (in = 1.0,)))
        run!(sim; t_end = 0.5)
        @test plain(series(sim, read_set)) ==
              join(["Series: 6 boundaries, t = 0.0 to 0.5", "  column  eltype", "  y       Float64",
                    "  input   Float64"], "\n")
        @test compact(series(sim, read_set)) == "Series(6 boundaries, t = 0.0 to 0.5; y, input)"
        @test plain(status_series(sim)) == "StatusSeries: 6 boundaries, t = 0.0 to 0.5"
        @test compact(status_series(sim)) == "StatusSeries(6 boundaries, t = 0.0 to 0.5)"
        # A log that kept some of the boundaries says how many of how many.
        init!(sim, set(u = (in = 1.0,)); log_every = 2)
        run!(sim; t_end = 1.0)
        @test compact(series(sim, reads())) == "Series(6 of 11 boundaries, t = 0.0 to 1.0; —)"
        @test plain(status_series(sim)) == "StatusSeries: 6 of 11 boundaries, t = 0.0 to 1.0"
        stamped = Simulation(Group((; src = Sawtooth(1.0), s = Stamper(0.315));
                                   local_wires = ("src/q" => "s/sig",)); h_max = 1//10)
        init!(stamped)
        run!(stamped; t_end = 0.5)
        @test endswith(plain(series(stamped, reads(armed = get_output("s", :armed)))), "\n  armed   Bool")
    end
end

function show_trim_report()
    @testset "TrimReport: the verdict, the solver's status, the decisions with their bounds, the residuals and the commit (§14.8, D-476)" begin
        stalled = TrimReport(false, (θ = 0.3, δ = -0.25), (a = 0.125, b = -2.5e-10), (a = 1e-9, b = 1e-9),
                             nothing, nothing, :stalled, 85, 42, [(:θ, :upper)], Tuple{String,Symbol}[])
        @test plain(stalled) ==
              join(["TrimReport: not converged, nothing committed",
                    "  solver: status stalled, 42 iterations, 85 evaluations",
                    "  decision  value",
                    "  θ          0.3   at the upper bound",
                    "  δ         -0.25",
                    "  residual  value     tolerance",
                    "  a          0.125    1.0e-9",
                    "  b         -2.5e-10  1.0e-9"], "\n")
        @test compact(stalled) == "TrimReport(not converged, nothing committed, 42 iterations)"
        committed = TrimReport(true, (θ = 0.3, δ = -0.25), (a = 0.0, b = -2.5e-10), (a = 1e-9, b = 1e-9),
                               (a = 1.0e-12, b = -2.5e-10), (level = 0.019930198715528237,), :converged, 5, 4,
                               [(:δ, :lower)], [("c", :touchdown)])
        @test plain(committed) ==
              join(["TrimReport: converged, committed",
                    "  solver: status converged, 4 iterations, 5 evaluations",
                    "  decision  value",
                    "  θ          0.3",
                    "  δ         -0.25  at the lower bound",
                    "  residual  value     tolerance  committed",
                    "  a          0.0      1.0e-9      1.0e-12",
                    "  b         -2.5e-10  1.0e-9     -2.5e-10",
                    "  check  committed",
                    "  level  0.0199302",                                     # six significant digits
                    "  fired events: c/touchdown"], "\n")
        @test compact(committed) == "TrimReport(converged, committed, 4 iterations)"
        bypassed = TrimReport(true, (;), (;), (;), (;), (;), :bypassed, 1, 0,
                              Tuple{Symbol,Symbol}[], Tuple{String,Symbol}[])
        @test plain(bypassed) == "TrimReport: converged, committed\n  solver: status bypassed, no iterations, 1 evaluation"
        # The committed column stands only where the commit moved a residual.
        unmoved = TrimReport(true, (θ = 0.3,), (a = 0.0, b = -2.5e-10), (a = 1e-9, b = 1e-9), (a = 0.0, b = -2.5e-10),
                             (;), :converged, 5, 4, Tuple{Symbol,Symbol}[], Tuple{String,Symbol}[])
        @test endswith(plain(unmoved), join(["  residual  value     tolerance", "  a          0.0      1.0e-9",
                                             "  b         -2.5e-10  1.0e-9"], "\n"))
        # A check that is no float stands with its last digit at the point.
        mixed = TrimReport(true, (θ = 0.3,), (a = 0.0,), (a = 1e-9,), (a = 0.0,), (armed = true, count = 12, level = 1234.5),
                           :converged, 5, 4, Tuple{Symbol,Symbol}[], Tuple{String,Symbol}[])
        @test endswith(plain(mixed), join(["  check  committed", "  armed  true", "  count    12", "  level  1234.5"], "\n"))
        # A real solve prints through the same method.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        @test startswith(plain(trim!(sim, u_problem(); baseline = pend_base(), t0 = 0.25)),
                         "TrimReport: converged, committed\n  solver: status converged, ")
    end
end

function show_linearization_tables()
    @testset "Linearization: the operating point per list, then each matrix under its labels, on the decimal point (§14.10, D-475, D-476)" begin
        linearization = Linearization([0.0, -1.5], [0.3, 0.0], [2.5, 0.0], [0.3, 2.5], [0.0 1.0; -9.5 -0.5],
                                      [0.0 0.0; 1.0 -1.0], [1.0 0.0; 0.0 0.25], [0.0 0.0; 1.0 -1.0],
                                      (:θ, :ω), (:τ, :d), (:θ, :u_eff))
        @test plain(linearization) ==
              join(["Linearization: 2 states, 2 inputs, 2 outputs",
                    "  states:", "       x₀   ẋ₀", "    θ  0.3   0.0", "    ω  0.0  -1.5",
                    "  inputs:", "       u₀", "    τ  2.5", "    d  0.0",
                    "  outputs:", "           y₀", "    θ      0.3", "    u_eff  2.5",
                    "  A:", "        θ     ω", "    θ   0.0   1.0", "    ω  -9.5  -0.5",
                    "  B:", "       τ     d", "    θ  0.0   0.0", "    ω  1.0  -1.0",
                    "  C:", "           θ    ω", "    θ      1.0  0.0", "    u_eff  0.0  0.25",
                    "  D:", "           τ     d", "    θ      0.0   0.0", "    u_eff  1.0  -1.0"], "\n")
        @test compact(linearization) == "Linearization(2 states, 2 inputs, 2 outputs)"
        # The labeled form prints alike, read by integer index.
        @test plain(labeled(linearization)) == plain(linearization)
        @test compact(labeled(linearization)) == compact(linearization)
        # An empty list prints no block, and neither do its matrices.
        states_only = Linearization([0.0], [1.0], Float64[], Float64[], fill(-1.0, 1, 1), zeros(1, 0),
                                    zeros(0, 1), zeros(0, 0), (:q,), (), ())
        @test plain(states_only) ==
              join(["Linearization: 1 state, no inputs, no outputs",
                    "  states:", "       x₀   ẋ₀", "    q  1.0  0.0", "  A:", "        q", "    q  -1.0"], "\n")
        # A header no wider than the digits before the point ends there.
        wide = Linearization([0.0, 0.0], [1000.0, 0.0199302], Float64[], Float64[], [-0.0372263 20.4167; 1.04807e-14 -3.675],
                             zeros(2, 0), zeros(0, 2), zeros(0, 0), (:h, :θ), (), ())
        @test plain(wide) ==
              join(["Linearization: 2 states, no inputs, no outputs",
                    "  states:", "         x₀          ẋ₀", "    h  1000.0        0.0", "    θ     0.0199302  0.0",
                    "  A:", "        h             θ", "    h  -0.0372263    20.4167", "    θ   1.04807e-14  -3.675"], "\n")
    end
end

function show_plain_forms_clean(multirate, deployed, pendulum, pendulum_deployed, group)
    @testset "every REPL form ends without a newline and carries no trailing whitespace (D-257)" begin
        for x in (multirate.structure, multirate.outputs, multirate.events, deployed.schedule,
                  multirate, deployed, pendulum.structure, pendulum_deployed.schedule, pendulum,
                  pendulum_deployed, group.schedule, group, build(Motor(1.0)).events,
                  hand_status(malformed_record(0, 0, 0)), hand_status(malformed_record(30, 10, 0)),
                  hand_status(malformed_record(1482, 16, 100)))
            text = plain(x)
            @test !endswith(text, '\n')
            @test all(line == rstrip(line) for line in split(text, '\n'))
        end
    end
end

function show_bare_ports()
    @testset "a bare port reads as its default face in every table (§9.2, D-437)" begin
        text = plain(build(bare_ports_world()))
        @test occursin("\n  feedthrough: plant/loop/scale/y → plant/loop/echo/u\n", text)
        @test occursin("    plant/loop/flow   y        —\n", text)
        @test occursin("      u → plant/u → plant/summer/u  pinned by tier\n", text)
        @test occursin("      total → plant/total → plant/summer/y\n", text)
        @test occursin("      ramp → ramp/y\n", text)
        @test !occursin(r"[a-z]/(\s|$)", text) && !occursin(r"[a-z]\.(\s|$)", text)
    end
end

function test_show()
    multirate = build(MultiRate())
    deployed = Deployment(multirate; h_max = 1//500, Δt_base = 1//500)
    pendulum = build(Pendulum())
    pendulum_deployed = Deployment(pendulum; h_max = 1//100)
    group = anchored_group()

    show_compact_forms(multirate, deployed, pendulum, pendulum_deployed)
    show_structure_tables(multirate, pendulum)
    show_grid_report(multirate, pendulum, group)
    show_face_routes(multirate, pendulum)
    show_pinned_routes()
    show_outputs_order(multirate)
    show_events_rows(multirate)
    show_schedule_rows(deployed, pendulum_deployed, group)
    show_build_summary(multirate, pendulum)
    show_deployment_parameters(multirate, deployed, pendulum_deployed, group)
    show_deployment_no_base_tick()
    show_deployment_frames(multirate)
    show_deployment_coarsest_tick(multirate, deployed, group)
    show_deployment_chart(multirate)
    show_status_compact()
    show_status_writers()
    show_status_cap()
    show_simulation_forms()
    show_one_line_forms()
    show_series_table()
    show_trim_report()
    show_linearization_tables()
    show_plain_forms_clean(multirate, deployed, pendulum, pendulum_deployed, group)
    show_bare_ports()
end
