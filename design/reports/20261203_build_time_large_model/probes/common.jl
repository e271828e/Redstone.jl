# Shared by the build-time probes: the fleet of `flight_modes` aircraft under
# one root, as in the cursor report's `ab_aircraft.jl`.
#     julia --startup-file=no -t 1 --project=<snap>/examples <probe>.jl
using Redstone, RedstoneExamples, Printf, Statistics
import Redstone: Simulation, trim!, linearize, set, Group, input_passthrough, ProbeDual
import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, flight_modes

const R = Redstone

function aircraft_parts()
    sim = Simulation(Longitudinal(); Δt_frame = 1//100)
    solution = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5))).solution
    linearization = linearize(sim, longitudinal_taps())
    solution, linearization
end

const PARTS = aircraft_parts()
one_aircraft() = flight_modes(PARTS...)

# The wide fleet: every aircraft a child of the root, its inputs passed through.
function fleet_root(n; passthrough = true)
    n == 1 && return one_aircraft()
    names = Tuple(Symbol(:a, i) for i in 1:n)
    children = NamedTuple{names}(Tuple(one_aircraft() for _ in 1:n))
    passthrough || return Group(children)
    Group(children; input_wires = g -> Tuple(Iterators.flatten(
        input_passthrough(g, string(name); prefix = string(name, "_")) for name in names)))
end

function best(f, rounds = 5)
    t = Inf
    for _ in 1:rounds
        t0 = time_ns()
        f()
        t = min(t, (time_ns() - t0) / 1e6)
    end
    t
end

const ACTS = (Float64, ProbeDual)

# The build's passes in `build`'s own order, each timed. No warning channel is
# bound, so a helper that warns would throw: the fleet raises none.
function steps(root)
    times = Pair{String,Float64}[]
    lap(name, f) = (t0 = time_ns(); v = f(); push!(times, name => (time_ns() - t0) / 1e6); v)
    Base.ScopedValues.with(R.BUILD_WARNINGS => R.Diagnostic[]) do
        diags = R.Diagnostic[]
        draft = lap("StructureDraft", () -> R.StructureDraft(root))
        lap("flatten_tree!", () -> R.flatten_tree!(draft, root, diags))
        lap("_check_trial_binding", () -> R._check_trial_binding(draft, diags))
        lap("_check_event_declarations", () -> R._check_event_declarations(draft, diags))
        root_types = lap("_check_wires", () -> R._check_wires(draft, diags))
        isempty(diags) || error("diagnostics")
        structure = lap("Structure", () -> R.Structure(draft, root_types))
        decls = lap("N _declarations", () -> R._declarations(structure, Float64))
        mstores = lap("N _mstores", () -> R._mstores(structure))
        workspaces = lap("N _workspaces", () -> R._workspaces(structure, Float64))
        stage1 = lap("N probe_stage1", () -> R.probe_stage1(structure, decls, workspaces, mstores, Float64))
        outputs = lap("N _outputs", () -> R._outputs(structure, decls, stage1))
        layout = lap("N cell_layout", () -> R.cell_layout(structure, decls, Float64))
        products = lap("N probe_stage2", () -> R.probe_stage2(structure, decls, stage1, outputs.order, layout,
                                                              workspaces, mstores, nothing, Float64))
        nominal = R.Activation{Float64}(decls, products, layout)
        lap("N probe_events", () -> R.probe_events(structure, nominal))
        T = ProbeDual
        declsT = lap("D _declarations", () -> R._declarations(structure, T))
        mstoresT = lap("D _mstores", () -> R._mstores(structure))
        workspacesT = lap("D _workspaces", () -> R._workspaces(structure, T))
        stage1T = lap("D probe_stage1", () -> R.probe_stage1(structure, declsT, workspacesT, mstoresT, T))
        layoutT = lap("D cell_layout", () -> R.cell_layout(structure, declsT, T))
        lap("D probe_stage2", () -> R.probe_stage2(structure, declsT, stage1T, outputs.order, layoutT,
                                                   workspacesT, mstoresT, nominal, T))
    end
    times
end

function best_steps(root, rounds = 5)
    runs = [steps(root) for _ in 1:rounds]
    [first(runs[1][i]) => minimum(last(run[i]) for run in runs) for i in eachindex(runs[1])]
end

