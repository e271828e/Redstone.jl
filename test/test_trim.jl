# --- the trim service (§14.7, §14.8; increment 21) --------------------------------
# The problem value, the collected setup diagnostic, the two-half scratch world
# of D-213, the in-house Levenberg–Marquardt behind the backend seam, the
# service's own convergence verdict, and the commit that is literally an
# `init!`. The fixtures live at top level for `code_rules.md`'s local-scope
# reason.

const PEND_G_L = 9.81      # the pendulum's g/l and damping throughout, so the
const PEND_C = 0.5         # analytic solutions below read as what they are

# The smallest model a trim problem can be posed on: one nonlinear continuous
# component whose torque input is the root's (`fed`, test/utils.jl — root input
# `in`, child `c`). The baseline covers that one root input, which is what
# §14.6's totality asks of it.
pend_base() = set(u = (in = 0.0,))

# The two problem shapes every case below is a variation on: decide the torque
# at a held attitude (linear, one step), or decide the attitude at a held torque
# (nonlinear, iterative). Both read one derivative and balance one equation.
torque_reads() = reads(ω̇ = get_deriv("c", :ω))
torque_only(r, d) = (torque = r.ω̇,)

decide_u(d) = combine(at("c", condition(Pendulum(); θ = 0.5)),
                      set(u = (in = d.u,)))
decide_θ(d) = combine(at("c", set(x = (θ = d.θ, ω = 0.0))),
                      set(u = (in = 4.0,)))

u_problem() = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                          condition = decide_u, reads = torque_reads(),
                          residuals = torque_only, tolerances = (torque = 1e-9,))

θ_problem() = TrimProblem(guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
                          condition = decide_θ, reads = torque_reads(),
                          residuals = torque_only, tolerances = (torque = 1e-9,))

# The same attitude problem with the torque left to the baseline, for the models
# whose input is not the decision's to write.
decide_θ_alone(d) = at("c", set(x = (θ = d.θ, ω = 0.0)))
θ_alone_problem() = TrimProblem(guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
                                condition = decide_θ_alone, reads = torque_reads(),
                                residuals = torque_only, tolerances = (torque = 1e-9,))

# The two-decision shape, for the seam's packing: `torque` balances the moment
# and `hold` pins the attitude, so the residual system is genuinely square and
# both decisions are essential.
decide_both(d) = combine(at("c", set(x = (θ = d.θ, ω = 0.0))),
                         set(u = (in = d.u,)))
both_reads() = reads(ω̇ = get_deriv("c", :ω), θ = get_state("c", :θ))
both_residuals(r, d) = (torque = r.ω̇, hold = r.θ - 0.3)

# A backend that records the residuals and the Jacobian at the guess and returns
# the guess unsolved.
struct JacobianProbe
    r::Vector{Float64}
    J::Vector{Float64}
end

function solve(probe::JacobianProbe, eval!, d0, lower, upper, tol)
    r, J = zeros(length(tol)), zeros(length(tol), length(d0))
    eval!(r, J, d0)
    append!(probe.r, r)
    append!(probe.J, J)
    (; d = d0, status = :probe, n_evaluations = 1, n_iterations = 0)
end

# D-213's fixture: the pendulum's torque arrives from a *discrete* producer's
# held output, and that producer's `s` is the baseline's. At the seeded
# activation the discrete tier is frozen, so its output cell can only come from
# the nominal half — which is exactly what the ruling is about.
sampled_pend() = Group((; ctl = DiscreteAccumulator(1.0), c = Pendulum());
                       local_wires = ("ctl/u" => "c/u",), input_wires = ("in" => "ctl/e",))
sampled_base(acc = 4.0) = combine(at("ctl", set(s = (acc = acc,))),
                                  set(u = (in = 0.0,)))

# A commit-time mover of the first kind (§14.5): a guard the solved attitude
# already holds, so boundary zero fires it and the report says so.
triggered_pend() = Group((; c = Pendulum(), trig = Trigger(0.3));
                         local_wires = ("c/θ" => "trig/sig",), input_wires = ("in" => "c/u",))

# A commit-time mover of the second kind: a handler that writes `x`, so the
# committed stores land somewhere the solved-point residuals never described.
# A component of its own, because an event is declared per component type.
struct Snapback <: AbstractComponent
    level::Float64
end

x_init(::Snapback) = (θ = 0.0, ω = 0.0)
u_types(::Snapback) = (u = Float64,)
y_types(::Snapback) = (θ = Float64, ω = Float64)
y_state(::Snapback, (; x)) = (θ = x.θ, ω = x.ω)
x_deriv(::Snapback, (; x, u)) = (θ = x.ω, ω = -PEND_G_L * sin(x.θ) - PEND_C * x.ω + u.u)
snapback_guard(c::Snapback, (; x)) = x.θ > c.level
snapback_handler(::Snapback, (; x)) = (x = (θ = 0.0, ω = x.ω),)
state_events(::Snapback) = (snap = StateEvent(snapback_guard, snapback_handler; localized = false),)
condition(::Snapback; θ = 0.0, ω = 0.0) = set(x = (θ = θ, ω = ω))

snap_decide_u(d) = combine(at("c", condition(Snapback(0.3); θ = 0.5)),
                           set(u = (in = d.u,)))

# §14.7's residual return has two observation points, because a lambda may
# answer differently at each: the nominal guess evaluation runs at `Float64`
# and the first seeded one at `Dual`, and this one branches on the scalar it is
# handed — user machinery no shape check can anticipate.
eltype_split(r, d) = r.ω̇ isa Float64 ? (torque = r.ω̇,) : (wrong = r.ω̇,)

# The pendulum rig wrapped once and twice more, for the problems mounted with
# `at` (§14.9). Each level hands the face below it up under a name of its own,
# `rig/in` as `torque` and `outer/torque` as `drive`, so a rebase that skipped
# the export chain would name a root input that does not exist. The baselines
# cover each world's own root input.
rig_pend() = Group((; rig = fed(Pendulum(), :u)); input_wires = ("torque" => "rig/in",))
outer_pend() = Group((; outer = rig_pend()); input_wires = ("drive" => "outer/torque",))
rig_base() = set(u = (torque = 0.0,))
outer_base() = set(u = (drive = 0.0,))

# A problem authored against the pendulum alone: its paths and its input face are
# the component's own, so it means something only once mounted.
decide_pendulum_u(d) = combine(condition(Pendulum(); θ = 0.5), set(u = (u = d.u,)))
pendulum_problem() = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                                 condition = decide_pendulum_u,
                                 reads = reads(ω̇ = get_deriv("", :ω)),
                                 residuals = torque_only, tolerances = (torque = 1e-9,))

# The throws of model code inside a trim (§13.4, §14.8). `RootLag`'s output is
# refused below -10 and its derivative is not a real number below 0, so a
# guess at -20 fails the guess evaluation's round and one at -1 its derivative.
# Under the baseline `in = -1` its residual `√v + 1` has no root, and the first
# step from 1 lands near -3, so the second seeded evaluation fails. `CutLag` is
# cut there by an interrupt instead. `FlipLag` solves at once at 1, and its
# projection moves the committed state to -1, where the committed-state
# evaluation fails. `Kick` solves at once at 1 too, and its handler fires at the
# commit and moves the state to 5, where only the residuals fail.
struct RootLag <: AbstractComponent end
x_init(::RootLag) = (v = 1.0,)
u_types(::RootLag) = (u = Float64,)
y_types(::RootLag) = (v = Float64,)
y_state(::RootLag, (; x)) = (v = x.v ≥ -10 ? x.v : throw(DomainError(x.v, "below the floor")),)
x_deriv(::RootLag, (; x, u)) = (v = sqrt(x.v) - u.u,)

struct CutLag <: AbstractComponent end
x_init(::CutLag) = (v = 1.0,)
u_types(::CutLag) = (u = Float64,)
y_types(::CutLag) = (v = Float64,)
y_state(::CutLag, (; x)) = (v = x.v,)
x_deriv(::CutLag, (; x, u)) = x.v < 0 ? throw(InterruptException()) : (v = sqrt(x.v) - u.u,)

struct FlipLag <: AbstractComponent end
x_init(::FlipLag) = (v = 1.0,)
y_types(::FlipLag) = (v = Float64,)
y_state(::FlipLag, (; x)) = (v = x.v,)
x_deriv(::FlipLag, (; x)) = (v = sqrt(x.v) - 1,)
x_projection(::FlipLag, x) = (v = -abs(x.v),)

struct Kick <: AbstractComponent end
x_init(::Kick) = (v = 3.0,)
y_types(::Kick) = (v = Float64,)
y_state(::Kick, (; x)) = (v = x.v,)
x_deriv(::Kick, (; x)) = (v = x.v - 1,)
kick_guard(::Kick, (; x)) = x.v < 2
kick_handler(::Kick, (; x)) = (x = (v = 5.0,),)
state_events(::Kick) = (kick = StateEvent(kick_guard, kick_handler; localized = false),)

root_problem(guess; residuals = (r, d) -> (rate = r.v̇,),
             condition = d -> at("c", set(x = (v = d.v,)))) =
    TrimProblem(; guess = (v = guess,), lower = (v = -Inf,), upper = (v = Inf,),
                condition, reads = reads(v̇ = get_deriv("c", :v)), residuals,
                tolerances = (rate = 1e-9,))
root_base(u) = set(u = (in = u,))

# Two functions, since Julia 1.13 miscompiles one past 10,000 basic blocks
# (llvm/llvm-project#138208).
function test_trim()
    trim_throws()
    trim_solves()
    trim_descent()
    trim_clock_and_outcomes()
    trim_problem_checks()
    trim_box_and_setup()
    trim_commit()
    trim_evaluations()
    trim_doors()
    trim_mounts()
end

function trim_throws()
    @testset "a throw of model code in each evaluation of the search is a `StepError` under host `:trim` (§13.4, §14.8)" begin
        cases = ((RootLag(), 0.0, -20.0, DomainError, CursorFrame("c", :y_state, :round, 1)),
                 (RootLag(), 0.0, -1.0, DomainError, CursorFrame("c", :x_deriv, :evaluation, 1)),
                 (RootLag(), -1.0, 1.0, DomainError, CursorFrame("c", :x_deriv, :evaluation, 2)),
                 (CutLag(), -1.0, 1.0, InterruptException, CursorFrame("c", :x_deriv, :evaluation, 2)))
        for (comp, u, guess, cause, cursor) in cases
            # A model at rest stays as it was: the search writes only scratch.
            model = Model(fed(comp, :u); h_max = 1//10)
            init!(model, root_base(0.5))
            steps!(model, 2)
            before = checkpoint(model)
            err = failure(() -> trim!(model, root_problem(guess); baseline = root_base(u), t0 = 1//4))
            @test err isa StepError{cause}
            @test err.host === :trim && err.t_entry == 0.25 && err.t == 0.25
            @test err.cursor == cursor
            @test model.consistent
            after = checkpoint(model)
            @test after.x == before.x && after.t == before.t && same_table(after.table, before.table)
            # …and a fresh one stays not consistent, a simulation `initialized`.
            fresh = Model(fed(comp, :u); h_max = 1//10)
            @test failure(() -> trim!(fresh, root_problem(guess); baseline = root_base(u))) isa
                  StepError{cause}
            @test !fresh.consistent
            sim = Simulation(fed(comp, :u); h_max = 1//10)
            init!(sim, root_base(0.5))
            @test failure(() -> trim!(sim, root_problem(guess); baseline = root_base(u))) isa
                  StepError{cause}
            @test lifecycle(sim) === :initialized && state(sim, "c") === (v = 1.0,)
        end
    end

    @testset "a throw in the committed-state evaluation is a `StepError` under host `:trim`, the commit in place (§13.4, §14.8, D-482)" begin
        # The evaluation runs on the nominal scratch, its second after the
        # guess derivative, so the model stays consistent at the commit.
        model = Model(single(FlipLag()); h_max = 1//10)
        err = failure(() -> trim!(model, root_problem(1.0); t0 = 1//4))
        @test err isa StepError{DomainError}
        @test err.host === :trim && err.t_entry == 0.25 && err.t == 0.25
        @test err.cursor == CursorFrame("c", :x_deriv, :evaluation, 2)
        @test model.consistent && state(model, "c") === (v = -1.0,)   # committed, then cut
        sim = Simulation(single(FlipLag()); h_max = 1//10)
        @test failure(() -> trim!(sim, root_problem(1.0))) isa StepError{DomainError}
        @test lifecycle(sim) === :initialized && state(sim, "c") === (v = -1.0,)
    end

    @testset "a throw from the problem's own functions passes as it is (§14.8)" begin
        no_dual(r, d) = r.v̇ isa Float64 ? (rate = r.v̇,) : error("no Dual arm")
        cases = ((root_problem(1.0; residuals = (r, d) -> error("at the guess")), ErrorException),
                 (root_problem(1.0; residuals = no_dual), ErrorException),
                 (root_problem(1.0; condition = d -> d.v isa Float64 ? at("c", set(x = (v = d.v,))) :
                                                     error("no Dual arm")), ErrorException),
                 (root_problem(1.0; condition = d -> at("nowhere", set(x = (v = d.v,)))),
                  DiagnosticError),
                 # refused only at the second seeded evaluation, near -3
                 (root_problem(1.0; condition = d -> d.v < 0 ? error("no negative v") :
                                                     at("c", set(x = (v = d.v,)))), ErrorException))
        for (problem, kind) in cases
            model = Model(fed(RootLag(), :u); h_max = 1//10)
            init!(model, root_base(0.5))
            err = failure(() -> trim!(model, problem; baseline = root_base(-1.0)))
            @test err isa kind && !(err isa StepError)
            @test model.consistent
        end
        # Residuals that fail at the committed state alone pass as they are,
        # the commit in place.
        kick_problem = root_problem(1.0; residuals = (r, d) -> r.v̇ > 2 ? error("past the kick") :
                                                               (rate = r.v̇,))
        model = Model(single(Kick()); h_max = 1//10)
        err = @test_logs (:warn, r"^TrimCommitEvents") failure(() ->
            trim!(model, kick_problem))
        @test err isa ErrorException
        @test model.consistent && state(model, "c") === (v = 5.0,)
        sim = Simulation(single(Kick()); h_max = 1//10)
        @test (@test_logs (:warn, r"^TrimCommitEvents") failure(() ->
            trim!(sim, kick_problem))) isa ErrorException
        @test lifecycle(sim) === :initialized && state(sim, "c") === (v = 5.0,)
    end
end

function trim_solves()
    @testset "a one-step linear problem solves, commits and reads back (§14.7, §14.8)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, u_problem(); baseline = pend_base(), t0 = 0.25)

        # The equilibrium torque at θ = 0.5 with ω = 0, which is the whole problem.
        @test report.converged
        @test report.solution.u ≈ PEND_G_L * sin(0.5)
        @test abs(report.residuals.torque) ≤ report.tolerances.torque
        @test report.status === :converged
        # exact Jacobians, quadratic (§14.7)
        @test report.n_evaluations ≤ 10 && report.n_iterations ≤ 10
        @test isempty(report.saturated) && isempty(report.fired_events)

        # The commit is an `init!` in every respect: the lifecycle, the anchor, the
        # authored state and the root input the solver decided.
        @test lifecycle(sim) === :initialized
        @test sim.model.executor.clock.t === 0.25 && sim.model.executor.clock.t₀ === 1//4
        @test state(sim, "c") === (θ = 0.5, ω = 0.0)
        @test signal(sim, "", :in) === report.solution.u

        # And the committed-state residuals are the same numbers here, boundary zero
        # having moved nothing: no projection to run, no guard to fire.
        @test report.committed_residuals !== nothing
        @test abs(report.committed_residuals.torque) ≤ report.tolerances.torque
        # A problem that declares no checks reports them empty, not absent (D-262).
        @test report.committed_checks === (;)
    end

    @testset "a decision lands in a container root input, and the input reads back (§9.3, §14.7, §14.8)" begin
        # The knob's real part holds the lag at x = 0.6 in gear `down`, the gain
        # 2, so 2·re(z) = 0.6 and re = 0.3. Had the decision left the baseline's
        # gear `up`, the gain 1, the solution would be re = 0.6.
        decide_re(d) = combine(at("c", set(x = (x = 0.6,))),
                               set(u = (in = (z = complex(d.re, 0.0), gear = down),)))
        problem = TrimProblem(guess = (re = 0.0,), lower = (re = -Inf,), upper = (re = Inf,),
                              condition = decide_re, reads = reads(ẋ = get_deriv("c", :x)),
                              residuals = (r, d) -> (hold = r.ẋ,), tolerances = (hold = 1e-12,))
        sim = Simulation(knob_lag(); h_max = 1//10)
        report = trim!(sim, problem; baseline = set(u = (in = (z = 0.0im, gear = up),)))
        @test report.converged && report.solution.re ≈ 0.3
        @test read_knob(sim.model) === (knob = (z = complex(report.solution.re, 0.0), gear = down),
                                        re = report.solution.re)
    end

    @testset "an iterative nonlinear problem converges, the box picking the branch (§14.7)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, θ_problem(); baseline = pend_base())

        # −(g/l)·sin θ + u = 0 has two branches in [0, π]; the box admits one.
        @test report.converged && report.status === :converged
        @test report.solution.θ ≈ asin(4.0 / PEND_G_L)
        @test !(report.solution.θ ≈ π - asin(4.0 / PEND_G_L))
        @test report.n_iterations ≤ 10
        # The fragment mixes a `Dual` leaf and a held `Float64` one in one payload,
        # which is §14.3's two converter arms meeting inside a single write.
        @test state(sim, "c").ω === 0.0
        @test lifecycle(sim) === :initialized
    end

    @testset "permuted bounds are a non-event: names pair, order never does (§14.7, §9.5)" begin
        declared = TrimProblem(guess = (θ = 0.1, u = 0.0), lower = (θ = -π/2, u = -Inf),
                               upper = (θ = π/2, u = Inf), condition = decide_both,
                               reads = both_reads(), residuals = both_residuals,
                               tolerances = (torque = 1e-9, hold = 1e-9))
        # Both bound spellings permuted, and the tolerances permuted with them: the
        # canonicalization is by name at both ends of the seam.
        permuted = TrimProblem(guess = (θ = 0.1, u = 0.0), lower = (u = -Inf, θ = -π/2),
                               upper = (u = Inf, θ = π/2), condition = decide_both,
                               reads = both_reads(), residuals = both_residuals,
                               tolerances = (hold = 1e-9, torque = 1e-9))
        declared_report = trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), declared; baseline = pend_base())
        permuted_report = trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), permuted; baseline = pend_base())

        @test declared_report.converged && permuted_report.converged
        # Not to the last bit, since the tolerances' order is the solver's row order.
        @test keys(declared_report.solution) === keys(permuted_report.solution)
        @test all(isapprox.(values(declared_report.solution), values(permuted_report.solution); atol = 1e-12))
        @test declared_report.solution.θ ≈ 0.3 &&
              declared_report.solution.u ≈ PEND_G_L * sin(0.3)
        @test keys(declared_report.residuals) === (:torque, :hold) && keys(permuted_report.residuals) === (:hold, :torque)
    end

    @testset "no convergence, no commit: the simulation is untouched (§14.8)" begin
        # −(g/l)·sin θ + 2·(g/l) ≥ g/l > 0 for every θ: the balance is impossible,
        # and hitting the infeasible edge is information, not an exception.
        infeasible = TrimProblem(
            guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
            condition = d -> combine(at("c", set(x = (θ = d.θ, ω = 0.0))),
                                     set(u = (in = 2 * PEND_G_L,))),
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = 1e-9,))

        # On a never-initialized simulation: it stays `built`, and `run!` still says so.
        fresh = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(fresh, infeasible; baseline = pend_base())
        @test !report.converged
        @test report.status isa Symbol                   # recorded verbatim, decisive of nothing
        @test report.committed_residuals === nothing     # the absence of a commit, not a flag
        @test report.committed_checks === nothing        # no commit, no checks (§14.8)
        @test abs(report.residuals.torque) > report.tolerances.torque
        @test lifecycle(fresh) === :built
        @test failure(() -> run!(fresh; t_end = 0.1)) isa DiagnosticError

        # On an initialized one: every buffer equals its pre-call copy.
        live = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        init!(live, combine(at("c", condition(Pendulum(); θ = 0.2)),
                            set(u = (in = 1.0,))))
        before = world(live)
        live_report = trim!(live, infeasible; baseline = pend_base())
        @test !live_report.converged && live_report.committed_residuals === nothing
        @test world(live) == before
        @test lifecycle(live) === :initialized
    end
end

function trim_descent()
    @testset "a step that raises the residual is rejected and retried under more damping (§14.8)" begin
        # The full step from 3 lands near -9.5, where `atan` is larger in magnitude
        # than at 3, so the first trial is rejected. Each rejection costs an
        # evaluation and no iteration.
        atan_eval!(r, J, d) = (r[1] = atan(d[1]); J[1, 1] = 1 / (1 + d[1]^2); nothing)
        result = solve(LevenbergMarquardt(), atan_eval!, [3.0], [-Inf], [Inf], [1e-9])
        @test result.status === :converged
        @test abs(atan(result.d[1])) ≤ 1e-9
        @test result.n_evaluations > result.n_iterations + 1
    end

    @testset "a step descends in the residuals' own tolerances, however unlike their scales (§14.8)" begin
        # `coarse` alone vanishes at 1 and `fine` at 0. In tolerance units `coarse`
        # accepts all of [0, 2], so the box is met near 0, while a step taken on the
        # raw residuals points at 1 under any damping.
        unlike_eval!(r, J, d) = (r .= (1e3 * (d[1] - 1), d[1]); J .= [1e3; 1.0;;]; nothing)
        result = solve(LevenbergMarquardt(), unlike_eval!, [0.5], [-Inf], [Inf], [1e3, 1e-3])
        @test result.status === :converged && result.n_evaluations ≤ 5
        @test abs(result.d[1]) ≤ 1e-3
    end

    @testset "coupled residuals converge whatever scale each is written in, its tolerance scaled along (§14.8)" begin
        # A pair in newtons and radians has this shape. A step on the raw residuals
        # follows the large one alone, and the descent test refuses it.
        for (scales, tol) in (([1.0, 1.0], [1e-6, 1e-6]), ([1e4, 1e-2], [1e-2, 1e-8]), ([1e6, 1.0], [1.0, 1e-6]))
            function coupled_eval!(r, J, d)
                r .= scales .* (d[1] + d[2]^2 - 1.5, d[1] * d[2] - 0.4)
                J .= scales .* [1.0 2d[2]; d[2] d[1]]
                nothing
            end
            result = solve(LevenbergMarquardt(), coupled_eval!, [1.0, 0.5], [-5.0, -5.0], [5.0, 5.0], tol)
            @test result.status === :converged && result.n_evaluations ≤ 20
            @test abs(result.d[1] + result.d[2]^2 - 1.5) ≤ 1e-6 && abs(result.d[1] * result.d[2] - 0.4) ≤ 1e-6
        end
    end

    @testset "residuals of one scale converge under tolerances far apart, in either order (§14.8)" begin
        # A step damped in tolerance units leaves the wide residual out and then
        # crawls along the tight one's curved zero set until `maxiter`.
        function curved_eval!(r, J, d)
            r .= (d[2] - 0.1d[1]^2 - 0.3d[1] - 0.2, d[1] + 0.3d[1] * d[2] + 0.2d[2]^2 - 1)
            J .= [-0.2d[1]-0.3 1.0; 1+0.3d[2] 0.3d[1]+0.4d[2]]
            nothing
        end
        box = ([-10.0, -10.0], [10.0, 10.0])
        root = solve(LevenbergMarquardt(), curved_eval!, [0.0, 0.0], box..., [1e-12, 1e-12]).d
        for tol in ([1e-9, 1e-9], [1e-9, 1e-4], [1e-4, 1e-9], [1e-9, 1e-2], [1e-2, 1e-9])
            result = solve(LevenbergMarquardt(), curved_eval!, [0.0, 0.0], box..., tol)
            @test result.status === :converged && result.n_evaluations ≤ 10
            @test result.d ≈ root atol = 2 * maximum(tol)
        end
    end

    @testset "a Jacobian singular at the guess solves, and one that is zero stalls there (§14.8)" begin
        # The second row is zero at the origin. The roots are (1, 2) and (3, 0).
        function singular_eval!(r, J, d)
            r .= (d[1] + d[2] - 3, d[1]^2 + 2d[2]^2 - 9)
            J .= [1.0 1.0; 2d[1] 4d[2]]
            nothing
        end
        for tol in ([1e-9, 1e-9], [1e-9, 1e-4], [1e-4, 1e-9])
            result = solve(LevenbergMarquardt(), singular_eval!, [0.0, 0.0], [-Inf, -Inf], [Inf, Inf], tol)
            @test result.status === :converged && result.n_evaluations ≤ 20
            @test minimum(root -> maximum(abs, result.d - root), ([1.0, 2.0], [3.0, 0.0])) ≤ 1e-3
        end
        square_eval!(r, J, d) = (r[1] = d[1]^2 - 1; J[1, 1] = 2d[1]; nothing)
        flat = solve(LevenbergMarquardt(), square_eval!, [0.0], [-Inf], [Inf], [1e-9])
        @test flat.status === :stalled && flat.d == [0.0] && flat.n_evaluations == 1
    end

    @testset "a decision whose effect is far under the tolerance still solves in a step (§14.8)" begin
        weak_eval!(r, J, d) = (r[1] = 1e-3 * (d[1] - 1e12); J[1, 1] = 1e-3; nothing)
        result = solve(LevenbergMarquardt(), weak_eval!, [0.0], [-Inf], [Inf], [1e7])
        @test result.status === :converged && result.n_evaluations ≤ 3
    end

    @testset "a descent no damping can find stalls at the damping's cap (§14.8)" begin
        # At the kink of `|d| + 1` the Jacobian reads 1, and every step raises the
        # residual, however short. The cap ends it with the guess kept: the steps
        # are still far above the resolution of `d`, so only the cap can stop them.
        kink_eval!(r, J, d) = (r[1] = abs(d[1]) + 1; J[1, 1] = d[1] < 0 ? -1.0 : 1.0; nothing)
        result = solve(LevenbergMarquardt(), kink_eval!, [0.0], [-Inf], [Inf], [1e-9])
        @test result.status === :stalled && result.n_iterations == 1
        @test result.d == [0.0]
        # The guess, the undamped step, then `λ` by decades from 1 up to the cap. A
        # smaller one changes the step by less than a tenth and costs no evaluation.
        @test result.n_evaluations == 14
    end

    @testset "a starting damping that is not positive is refused at construction (§14.8)" begin
        @test_throws ArgumentError LevenbergMarquardt(λ₀ = 0)
        @test_throws ArgumentError LevenbergMarquardt(λ₀ = -1.0)
        @test_throws ArgumentError LevenbergMarquardt(λ₀ = NaN)
        @test LevenbergMarquardt(λ₀ = 1//2).λ₀ == 0.5
    end

    @testset "a non-finite Jacobian over two decisions stalls with the guess kept (§14.8)" begin
        for bad in (NaN, Inf)
            bad_eval!(r, J, d) = (r .= 1.0; J === nothing || (J .= bad); nothing)
            result = solve(LevenbergMarquardt(), bad_eval!, [0.5, 0.25], [-Inf, -Inf], [Inf, Inf],
                           [1e-6, 1e-6])
            @test result.status === :stalled && result.n_iterations == 1
            @test result.d == [0.5, 0.25] && result.n_evaluations == 1
        end
        # Finite entries whose squares overflow reach the solve as the same matrix.
        huge_eval!(r, J, d) = (r .= 1.0; J === nothing || (J .= 1e200); nothing)
        @test solve(LevenbergMarquardt(), huge_eval!, [0.0, 0.0], [-Inf, -Inf], [Inf, Inf],
                    [1e-6, 1e-6]).status === :stalled
        # A non-finite residual over a finite Jacobian gives a non-finite step.
        bad_residual!(r, J, d) = (r .= Inf; J === nothing || (J .= [1.0 0.0; 0.0 1.0]); nothing)
        @test solve(LevenbergMarquardt(), bad_residual!, [0.0, 0.0], [-Inf, -Inf], [Inf, Inf],
                    [1e-6, 1e-6]).status === :stalled

        # Through the service: a partial that is not finite at the guess, and a
        # NaN guess, each report a stall and commit nothing.
        kinked = TrimProblem(guess = (θ = 0.0, u = 0.0), lower = (θ = -1.0, u = -1.0),
                             upper = (θ = 1.0, u = 1.0), condition = decide_both,
                             reads = both_reads(),
                             residuals = (r, d) -> (hold = sqrt(abs(d.u)) + 1.0, torque = r.θ - 0.3),
                             tolerances = (hold = 1e-6, torque = 1e-6))
        not_a_number = TrimProblem(guess = (θ = NaN, u = 0.0), lower = (θ = -1.0, u = -1.0),
                                   upper = (θ = 1.0, u = 1.0), condition = decide_both,
                                   reads = both_reads(), residuals = both_residuals,
                                   tolerances = (hold = 1e-6, torque = 1e-6))
        for problem in (kinked, not_a_number)
            sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
            report = trim!(sim, problem; baseline = pend_base())
            @test report.status === :stalled && !report.converged
            @test report.committed_residuals === nothing
            @test lifecycle(sim) === :built
        end
    end
end

function trim_clock_and_outcomes()
    @testset "the search runs with the clock at `t0`, as the commit does, which keeps the origin exact (§14.8, D-457, D-458)" begin
        # `q̇ = -t·q² + u` at `q = 1` holds still at `u = t`, a point only the clock names.
        problem() = TrimProblem(guess = (u = 0.5,), lower = (u = -Inf,), upper = (u = Inf,),
                                condition = d -> set(u = (in = d.u,)),
                                reads = reads(q̇ = get_deriv("c", :q)),
                                residuals = (r, d) -> (b = r.q̇,), tolerances = (b = 1e-9,))
        # Each form commits with no `TrimCommitResiduals`.
        model = Model(fed(TimedDecay()); h_max = 1//10)
        report = @test_logs trim!(model, problem(); t0 = 2.0)
        @test report.converged && isapprox(report.solution.u, 2.0; atol = 1e-9)
        @test abs(report.committed_residuals.b) ≤ 1e-9
        @test model.executor.clock.t₀ == 2.0
        sim = Simulation(fed(TimedDecay()); h_max = 1//10)
        report = @test_logs trim!(sim, problem(); t0 = 2.0)
        @test report.converged && isapprox(report.solution.u, 2.0; atol = 1e-9)
        @test abs(report.committed_residuals.b) ≤ 1e-9
        # The default stays at 0, where `u = 0` holds.
        @test trim!(Model(fed(TimedDecay()); h_max = 1//10), problem()).solution.u ≈ 0.0 atol = 1e-9
        # A decimal origin is committed as the rational given, in both forms.
        model = Model(fed(TimedDecay()); h_max = 1//10)
        trim!(model, problem(); t0 = 2//5)
        @test model.executor.clock.t₀ === 2//5 && model.executor.clock.t === 0.4
        sim = Simulation(fed(TimedDecay()); h_max = 1//10)
        trim!(sim, problem(); t0 = 2//5)
        @test sim.model.executor.clock.t₀ === 2//5 && sim.model.executor.clock.t === 0.4
        # From an origin whose parts pass `2^53`, both halves search at the
        # commit's clock, the float nearest the origin, never `Float64(t₀)`
        # an ulp off it: at the guess `u = 0`, `q̇ = -t` exactly.
        t₀ = 684943219091290305//514823562239077262
        seen = Tuple{Bool,Float64}[]
        clocked = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = d -> set(u = (in = d.u,)),
                              reads = reads(q̇ = get_deriv("c", :q)),
                              residuals = (r, d) -> (push!(seen, (r.q̇ isa Float64,
                                                                  ForwardDiff.value(r.q̇)));
                                                     (b = r.q̇,)),
                              tolerances = (b = 1e-9,))
        model = Model(fed(TimedDecay()); h_max = 1//10)
        trim!(model, clocked; t0 = t₀)
        @test model.executor.clock.t === 1.330442639634298 != Float64(t₀)
        @test first(seen) == (true, -1.330442639634298)
        @test first(value for (nominal, value) in seen if !nominal) == -1.330442639634298

        # The empty problem's one evaluation is the nominal half's.
        empty_problem = TrimProblem(guess = (;), lower = (;), upper = (;), condition = d -> set(),
                                    reads = reads(q̇ = get_deriv("c", :q)),
                                    residuals = (r, d) -> (b = r.q̇,), tolerances = (b = 1e-9,))
        report = trim!(Model(fed(TimedDecay()); h_max = 1//10), empty_problem;
                       baseline = set(u = (in = 2.0,)), t0 = 2.0)
        @test report.status === :bypassed && report.converged
    end

    @testset "a `t0` `init!` would refuse is refused before the search, in both forms (§14.5, §14.8, Appendix C)" begin
        # One iteration cannot converge, so only the refusal can stop this search.
        short = LevenbergMarquardt(maxiter = 1)
        evaluated = Ref(0)
        counted = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = d -> (evaluated[] += 1; decide_u(d)), reads = torque_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,))
        for bad in (NaN, Inf, -Inf, 1e34)
            model = Model(fed(Pendulum(), :u); h_max = 1//10)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(model, counted; baseline = pend_base(),
                                                                            t0 = bad, backend = short))
            @test d.call === :trim! && d.reason === :range && d.argument === :t0 && d.value === bad
            @test !model.consistent
            sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
            d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(sim, counted; baseline = pend_base(),
                                                                            t0 = bad, backend = short))
            @test d.call === :trim! && d.reason === :range && d.argument === :t0 && d.value === bad
            @test lifecycle(sim) === :built
        end
        @test evaluated[] == 0
    end

    @testset "the iteration budget ends the descent as `:maxiter`, unless the last step met the box (§14.8)" begin
        # One damped step leaves `λ₀/(1 + λ₀)` of the linear residual `d - 2`.
        linear_eval!(r, J, d) = (r[1] = d[1] - 2; J[1, 1] = 1.0; nothing)
        budget = LevenbergMarquardt(maxiter = 1, λ₀ = 1e-3)
        short = solve(budget, linear_eval!, [0.0], [-Inf], [Inf], [1e-9])
        @test short.status === :maxiter && short.n_iterations == 1 && short.n_evaluations == 2
        @test short.d[1] ≈ 2 / (1 + 1e-3) atol = 1e-12
        met = solve(budget, linear_eval!, [0.0], [-Inf], [Inf], [1e-2])
        @test met.status === :converged && met.n_iterations == 1

        # The service records the status verbatim, and an exhausted budget commits nothing.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, u_problem(); baseline = pend_base(), backend = budget)
        @test report.status === :maxiter && !report.converged
        @test report.committed_residuals === nothing
        @test lifecycle(sim) === :built
    end

    @testset "a converged solve names the decisions sitting at a bound (§14.8, D-070)" begin
        # The actuator saturates below the equilibrium torque, and the force balance
        # is declared to a tolerance the saturated point still meets: converged, at
        # a bound, with the bound named — the CG-limit diagnostic (§14.8).
        saturating = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = 4.0,),
                                 condition = decide_u, reads = torque_reads(),
                                 residuals = torque_only, tolerances = (torque = 1.0,))
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, saturating; baseline = pend_base())

        @test report.converged
        @test report.solution.u === 4.0                  # the projection assigns the bound itself
        @test report.saturated == [(:u, :upper)]
        @test abs(report.residuals.torque) ≤ report.tolerances.torque
        @test signal(sim, "", :in) === 4.0                 # and it committed, at the bound

        # An unsaturated solve of the same shape names nothing.
        unbounded = trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), u_problem();
                          baseline = pend_base())
        @test unbounded.converged && isempty(unbounded.saturated)
    end

    @testset "the empty problem is the equilibrium probe, and the solver is bypassed (§14.8)" begin
        probe(u) = TrimProblem(
            guess = (;), lower = (;), upper = (;),
            condition = d -> combine(at("c", condition(Pendulum(); θ = 0.0)),
                                     set(u = (in = u,))),
            reads = both_reads(), residuals = torque_only, tolerances = (torque = 1e-9,),
            checks = (r, d) -> (θ = r.θ,), check_tolerances = (θ = 1e-12,))

        # θ = 0, ω = 0, u = 0 is an equilibrium: nothing to pack, no seeded
        # activation, no backend call — the establishment round is the evaluation.
        at_rest = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        yes = trim!(at_rest, probe(0.0); baseline = pend_base())
        @test yes.converged && yes.status === :bypassed
        @test yes.n_evaluations == 1 && yes.n_iterations == 0
        @test yes.solution === (;) && isempty(yes.saturated)
        @test yes.committed_residuals !== nothing && lifecycle(at_rest) === :initialized
        @test yes.committed_checks === (θ = 0.0,)        # the empty problem runs them too

        # And the same probe on a baseline that is not an equilibrium answers no,
        # by the ordinary box test, leaving the simulation untouched.
        forced = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        no = trim!(forced, probe(1.0); baseline = pend_base())
        @test !no.converged && no.status === :bypassed
        @test no.residuals.torque ≈ 1.0 && no.committed_residuals === nothing
        @test no.committed_checks === nothing
        @test lifecycle(forced) === :built
    end
end

function trim_problem_checks()
    @testset "equal problems compare and hash equal, their read sets built apart (§14.7)" begin
        posed(; torque = 1e-9) = TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,), condition = decide_u,
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = torque,))
        @test posed() == posed() && hash(posed()) == hash(posed())
        @test posed() != posed(torque = 1e-6)
    end

    @testset "an integer among a problem's numbers is its `Float64`, and the condition never sees it (§14.7)" begin
        types = Set{DataType}()
        watched(d) = (push!(types, typeof(d.u)); decide_u(d))
        posed(number) = TrimProblem(
            guess = (u = number(0),), lower = (u = number(-50),), upper = (u = number(50),),
            condition = watched, reads = torque_reads(), residuals = torque_only,
            tolerances = (torque = number(1),), checks = torque_only,
            check_tolerances = (torque = number(2),))
        @test posed(Int) == posed(Float64)
        solved(number) = trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), posed(number);
                               baseline = pend_base())
        report = solved(Int)
        @test report.converged && report.solution === solved(Float64).solution
        @test types == Set([Float64, ServiceDual])
    end

    @testset "a malformed problem is a collected `TrimProblemInvalid` (§14.7, §13.1)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        before = world(sim)

        # A bounds key-set mismatch, a `Bool` guess field and an unresolvable
        # selector, in one throw — the read set's own violation kept verbatim, and
        # carrying no kind of its own: the *problem* is what is malformed (§14.8).
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = false,), lower = (v = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = reads(ω̇ = get_deriv("c", :ω),
                                                nope = get_state("nope", :q)),
            residuals = torque_only, tolerances = (torque = 1e-9,)); baseline = pend_base()))
        @test err isa DiagnosticError && length(diagnostics(err)) == 3
        d = only(d for d in diagnostics(err) if d isa TrimProblemInvalid && d.reason === :key_set)
        @test d.field === :lower && d.names == [:v] && d.expected == [:u]
        d = only(d for d in diagnostics(err) if d.reason === :field_types)
        @test d.field === :guess && d.bad == Pair{Symbol,Any}[:u => Bool]
        # The read set's path refusal is the walk's, spliced in beside the problem's
        # fields with the read it came from as its entry (§13.3).
        d = only(d for d in diagnostics(err) if d isa PathResolution)
        @test d.entry == "the read labeled `nope`, get_state(\"nope\", :q)" &&
              d.reason === :unknown_child && d.segment == "nope"
        @test world(sim) == before

        # The residual key set is the one thing only the setup guess evaluation can
        # observe (§14.7), so it is reported from there — its own collected throw.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = torque_reads(),
            residuals = (r, d) -> (wrong = r.ω̇, extra = 1), tolerances = (torque = 1e-9,));
            baseline = pend_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa TrimProblemInvalid && d.field === :residuals
        @test d.reason === :key_set && d.names == [:wrong, :extra] && d.expected == [:torque]
        @test world(sim) == before

        # A tolerance that is neither a `Float64` nor an integer, and a read set spelled bare.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = (ω̇ = get_deriv("c", :ω),),
            residuals = torque_only, tolerances = (torque = 1.0f0,)); baseline = pend_base()))
        @test all(d -> d isa TrimProblemInvalid, diagnostics(err))
        d = only(d for d in diagnostics(err) if d.field === :tolerances)
        @test d.reason === :field_types && d.bad == Pair{Symbol,Any}[:torque => Float32]
        d = only(d for d in diagnostics(err) if d.field === :reads)
        @test d.reason === :not_a_read_set && d.observed === NamedTuple{(:ω̇,),Tuple{ReadSelector}}
        @test world(sim) == before

        # An inverted box admits no point at all, and the collecting pass says so
        # per decision, with both values in hand — before the projection at the
        # pack site could quietly answer the upper bound instead.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (θ = 0.1, u = 0.0), lower = (θ = -π/2, u = 1.0),
            upper = (θ = π/2, u = -1.0), condition = decide_both, reads = both_reads(),
            residuals = both_residuals, tolerances = (torque = 1e-9, hold = 1e-9));
            baseline = pend_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa TrimProblemInvalid && d.reason === :inverted_box
        @test d.field === :lower && d.key === :u && d.value === 1.0 && d.bound === -1.0
        @test world(sim) == before

        # A tolerance is the half-width of a box, so zero and negative name no box
        # at all — and the normalized acceptance test divides by them, which would
        # otherwise reject every trial step and stall the solve at the guess. Both
        # named in one throw.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (θ = 0.1, u = 0.0), lower = (θ = -π/2, u = -Inf),
            upper = (θ = π/2, u = Inf), condition = decide_both, reads = both_reads(),
            residuals = both_residuals, tolerances = (torque = 0.0, hold = -1e-9));
            baseline = pend_base()))
        @test err isa DiagnosticError && length(diagnostics(err)) == 2
        @test all(d -> d isa TrimProblemInvalid && d.field === :tolerances &&
                       d.reason === :nonpositive_tolerance, diagnostics(err))
        @test [(d.key, d.value) for d in diagnostics(err)] == [(:torque, 0.0), (:hold, -1.0e-9)]
        @test world(sim) == before

        # The check return's key set is observed at the same guess evaluation as the
        # residuals', after the establishment round, and the simulation is still
        # untouched (§14.8, D-262).
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = both_reads(), residuals = torque_only,
            tolerances = (torque = 1e-9,), checks = (r, d) -> (wrong = r.θ,),
            check_tolerances = (θ = 1e-6,)); baseline = pend_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa TrimProblemInvalid && d.field === :checks
        @test d.reason === :key_set && d.names == [:wrong] && d.expected == [:θ]
        @test world(sim) == before && lifecycle(sim) === :built

        # A check tolerance is validated as a residual tolerance is, collected at
        # setup before any evaluation: a `Float32` and a zero in one throw.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = both_reads(), residuals = torque_only,
            tolerances = (torque = 1e-9,), checks = (r, d) -> (θ = r.θ, ω̇ = r.ω̇),
            check_tolerances = (θ = 1.0f0, ω̇ = 0.0)); baseline = pend_base()))
        @test err isa DiagnosticError && length(diagnostics(err)) == 2
        @test all(d -> d isa TrimProblemInvalid && d.field === :check_tolerances,
                  diagnostics(err))
        d = only(d for d in diagnostics(err) if d.reason === :field_types)
        @test d.bad == Pair{Symbol,Any}[:θ => Float32]
        d = only(d for d in diagnostics(err) if d.reason === :nonpositive_tolerance)
        @test d.key === :ω̇ && d.value === 0.0
        @test world(sim) == before

        # Both returns come from one gather at the guess, so a wrong residual key
        # and a wrong check key are reported together, in one throw.
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = both_reads(), residuals = (r, d) -> (wrong = r.ω̇,),
            tolerances = (torque = 1e-9,), checks = (r, d) -> (off = r.θ,),
            check_tolerances = (θ = 1e-6,)); baseline = pend_base()))
        @test err isa DiagnosticError && length(diagnostics(err)) == 2
        @test all(d -> d isa TrimProblemInvalid && d.reason === :key_set, diagnostics(err))
        d = only(d for d in diagnostics(err) if d.field === :residuals)
        @test d.names == [:wrong] && d.expected == [:torque]
        d = only(d for d in diagnostics(err) if d.field === :checks)
        @test d.names == [:off] && d.expected == [:θ]
        @test world(sim) == before && lifecycle(sim) === :built
    end

    @testset "a field or a return that is no `NamedTuple` is named as such (§14.7, §13.1)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        before = world(sim)

        err = failure(() -> trim!(sim, TrimProblem(
            guess = 0.0, lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = torque_reads(),
            residuals = torque_only, tolerances = (torque = 1e-9,)); baseline = pend_base()))
        d = only(diagnostics(err))
        @test d isa TrimProblemInvalid && d.field === :guess
        @test d.reason === :not_a_namedtuple && d.observed === Float64

        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = torque_reads(),
            residuals = torque_only, tolerances = 1e-9); baseline = pend_base()))
        d = only(diagnostics(err))
        @test d isa TrimProblemInvalid && d.field === :tolerances
        @test d.reason === :not_a_namedtuple && d.observed === Float64

        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = torque_reads(),
            residuals = (r, d) -> r.ω̇, tolerances = (torque = 1e-9,)); baseline = pend_base()))
        d = only(diagnostics(err))
        @test d isa TrimProblemInvalid && d.field === :residuals
        @test d.reason === :not_a_namedtuple && d.observed === Float64
        @test world(sim) == before && lifecycle(sim) === :built
    end
end

function trim_box_and_setup()
    @testset "the box is honored at every point the backend returns (§14.8, D-070)" begin
        # The guess is projected at the pack site, so the point the backend starts
        # from already lies in the box — including the two returns that never step,
        # the already-within-tolerance one and a stall at the first iteration.
        # Without it an out-of-box guess commits as converged with `saturated`
        # empty, sitting at no bound because it is outside both.
        outside = TrimProblem(guess = (u = 100.0,), lower = (u = -1.0,), upper = (u = 1.0,),
                              condition = decide_u, reads = torque_reads(),
                              residuals = torque_only, tolerances = (torque = 10.0,))
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, outside; baseline = pend_base())

        @test report.converged                            # the box point meets the loose tolerance
        @test report.solution.u === 1.0                   # projected, not the 100.0 it was given
        @test report.saturated == [(:u, :upper)]          # and honestly named as saturated
        @test signal(sim, "", :in) === 1.0                  # the committed root input is the box's

        # A degenerate box pins the decision outright: `lower == upper`, and the
        # projected guess is that one point. `_saturated` tests `lower` first, so a
        # point that is both bounds is reported as `:lower`.
        degenerate = TrimProblem(guess = (u = 0.0,), lower = (u = 2.0,), upper = (u = 2.0,),
                                 condition = decide_u, reads = torque_reads(),
                                 residuals = torque_only, tolerances = (torque = 10.0,))
        pinned = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        degenerate_report = trim!(pinned, degenerate; baseline = pend_base())
        @test degenerate_report.converged && degenerate_report.solution.u === 2.0
        @test degenerate_report.saturated == [(:u, :lower)]
        @test signal(pinned, "", :in) === 2.0
    end

    @testset "the residual return is re-checked at the first seeded point (§14.7, §14.8)" begin
        # The nominal guess evaluation observes the return at `Float64`; a lambda
        # that branches on the scalar answers a different key set at the seeded
        # activation, and that is the problem being malformed rather than the bare
        # `ErrorException` the reorder to `tolerances`' order would raise.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        before = world(sim)
        err = failure(() -> trim!(sim, TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = decide_u, reads = torque_reads(),
            residuals = eltype_split, tolerances = (torque = 1e-9,)); baseline = pend_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa TrimProblemInvalid && d.field === :residuals
        @test d.reason === :key_set && d.names == [:wrong] && d.expected == [:torque]
        @test world(sim) == before && lifecycle(sim) === :built
    end

    @testset "an incomplete baseline is `UninitializedInputs` at setup (§14.6, §14.8)" begin
        # Setup's own application to the scratch stores is one of §14.6's three
        # sites, and its coverage is a plan-level fact: the check runs before any
        # evaluation, not merely before any write.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        before = world(sim)
        d = carried(@test_throws DiagnosticError{UninitializedInputs} trim!(sim, TrimProblem(
            guess = (θ = 0.1,), lower = (θ = -1.0,), upper = (θ = 1.0,),
            condition = d -> at("c", set(x = (θ = d.θ, ω = 0.0))),
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = 1e-9,))))
        @test d.faces == [:in] && d.op === :trim!
        @test world(sim) == before && lifecycle(sim) === :built
    end
end

function trim_commit()
    @testset "the scratch world's frozen cells are established, not probe-seeded (D-213)" begin
        # The torque reaching the pendulum is a discrete producer's held output, and
        # that producer's `s` is the baseline's. At the seeded activation the
        # discrete tier never runs (§9.4), so this cell can only come from the
        # nominal half's establishment round: `asin(4/g_l)` is reachable exactly
        # when it holds the authored `s`'s output, and the probe's synthesized zero
        # would put the solution at 0 instead.
        sim = Simulation(sampled_pend(); h_max = 1//10, Δt_base = 1//10)
        report = trim!(sim, θ_alone_problem(); baseline = sampled_base(4.0))
        @test report.converged
        @test report.solution.θ ≈ asin(4.0 / PEND_G_L)
        @test !isapprox(report.solution.θ, 0.0; atol = 1e-3)
        @test state(sim, "ctl") === (acc = 4.0,)          # and the authored `s` committed

        # The same model with a *different* authored `s` moves the solution with it,
        # which is what makes the copy decisive rather than incidental.
        other = Simulation(sampled_pend(); h_max = 1//10, Δt_base = 1//10)
        @test trim!(other, θ_alone_problem(); baseline = sampled_base(2.0)).solution.θ ≈
              asin(2.0 / PEND_G_L)

        # And a decision variable authored *into* that frozen `s` is refused at
        # resolution, by the seeded half's own `ConditionResolution` — the tier
        # cannot carry partials, and the refusal says so rather than folding into
        # the problem's kind.
        refused = Simulation(sampled_pend(); h_max = 1//10, Δt_base = 1//10)
        err = failure(() -> trim!(refused, TrimProblem(
            guess = (θ = 0.1, acc = 4.0), lower = (θ = -π/2, acc = -Inf),
            upper = (θ = π/2, acc = Inf),
            condition = d -> combine(at("c", set(x = (θ = d.θ, ω = 0.0))),
                                     at("ctl", set(s = (acc = d.acc,)))),
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = 1e-9,));
            baseline = set(u = (in = 0.0,))))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ConditionResolution && d.reason === :unconvertible
        @test d.path == "ctl" && d.store === :s && d.field === :acc
        @test d.activation <: ForwardDiff.Dual    # the seeded activation's own refusal
        @test lifecycle(refused) === :built               # nothing was written to the sim
    end

    @testset "the commit is an ordinary boundary zero: fired events are reported (§14.5)" begin
        # A guard the solved attitude already holds fires at `t₀` — derived, not
        # asserted (D-067) — and the report carries the list beside the warning.
        sim = Simulation(triggered_pend(); h_max = 1//10)
        report = @test_logs (:warn, r"^TrimCommitEvents") trim!(sim, u_problem();
                                                                baseline = pend_base())
        @test report.converged
        @test report.fired_events == [("trig", :fire)]
        @test modes(sim, "trig") === (state = FIRED, count = 1)
        # This handler writes only modes, so the committed-state residuals are still
        # the solved ones: a fired event is not by itself a residual mover.
        @test abs(report.committed_residuals.torque) ≤ report.tolerances.torque
    end

    @testset "a mover at the commit shows in the committed-state residuals (§14.8)" begin
        # The handler resets the attitude the solve chose, so the committed stores
        # sit where the reported solution never described. Both warnings fire, in
        # order, and the numbers that describe where the simulation actually *is*
        # are the committed ones — the verdict is not re-litigated (D-150).
        sim = Simulation(fed(Snapback(0.3), :u); h_max = 1//10)
        problem = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = snap_decide_u, reads = torque_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,))
        report = @test_logs (:warn, r"^TrimCommitEvents") (:warn, r"^TrimCommitResiduals") begin
            trim!(sim, problem; baseline = pend_base())
        end

        @test report.converged                            # at the solved point, and it stands
        @test abs(report.residuals.torque) ≤ report.tolerances.torque
        @test report.fired_events == [("c", :snap)]
        @test state(sim, "c").θ === 0.0                   # the handler's write, committed
        # ω̇ at θ = 0 is the solved torque itself, not the zero it balanced.
        @test report.committed_residuals.torque ≈ report.solution.u
        @test abs(report.committed_residuals.torque) > report.tolerances.torque
    end

    @testset "a discrete output that depends on a decision moves the committed point (§14.5, §14.8, D-155)" begin
        # `hold` publishes half of the lag's state, the decision. The search holds it at half of the
        # guess, so it solves `0.5 · 2 - x = 0`, and the commit publishes half of the solution.
        loop = Group((; hold = DiscreteTransferFunction(num = [0.5, 0.0], den = [1.0, 0.0]),
                        lag = FirstOrderLag(x0 = 0.0, τ = 1.0));
                     local_wires = ("hold/y" => "lag/u", "lag/y" => "hold/u"))
        problem = TrimProblem(guess = (x = 2.0,), lower = (x = -9.0,), upper = (x = 9.0,),
                              condition = d -> at("lag", set(x = d.x)), reads = reads(ẋ = get_deriv("lag", :x)),
                              residuals = (r, d) -> (ẋ = r.ẋ,), tolerances = (ẋ = 1e-9,))
        report = @test_logs (:warn, r"^TrimCommitResiduals") trim!(Model(loop; h_max = 1//10, Δt_base = 1//10), problem)
        @test report.converged && isempty(report.fired_events)
        @test report.solution.x ≈ 1.0 atol = 1e-9
        @test report.residuals.ẋ ≈ 0.0 atol = 1e-9
        @test report.committed_residuals.ẋ ≈ -0.5 atol = 1e-9
    end

    @testset "a check inside its tolerance is reported and raises nothing (§14.7, §14.8, D-262)" begin
        # The check reads the attitude through the problem's one read set and
        # compares it with the decision: the committed state is the solved one.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        problem = TrimProblem(guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
                              condition = decide_θ, reads = both_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,),
                              checks = (r, d) -> (θ = r.θ - d.θ,),
                              check_tolerances = (θ = 1e-12,))
        report = @test_logs trim!(sim, problem; baseline = pend_base())
        @test report.converged
        @test keys(report.committed_checks) === (:θ,)
        @test abs(report.committed_checks.θ) ≤ 1e-12
    end

    @testset "a failed check is a true equilibrium at a point the problem did not ask for (§14.8, D-139, D-262)" begin
        # The condition pins θ = 0.5, the world side; the request says 0.3, the
        # params side. The torque balance holds at the committed state, so the
        # residuals sit inside the box, and only the check sees the mismatch.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        problem = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = decide_u, reads = both_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,),
                              checks = (r, d) -> (θ = r.θ - 0.3,),
                              check_tolerances = (θ = 1e-6,))
        report = @test_logs (:warn, r"^TrimCommitChecks") trim!(sim, problem;
                                                                baseline = pend_base())
        @test report.converged
        @test abs(report.committed_residuals.torque) ≤ report.tolerances.torque
        @test report.committed_checks.θ ≈ 0.2
        @test state(sim, "c").θ === 0.5                   # committed all the same
    end

    @testset "a check reads the committed state, not the guess (§14.8, D-262)" begin
        # The attitude problem starts at θ = 0.1 and solves g/l·sin θ = 4, so a
        # check that returns θ itself tells the committed state from the guess.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        problem = TrimProblem(guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
                              condition = decide_θ, reads = both_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,),
                              checks = (r, d) -> (θ = r.θ,), check_tolerances = (θ = 1.0,))
        report = @test_logs trim!(sim, problem; baseline = pend_base())
        @test report.converged
        @test report.committed_checks.θ ≈ asin(4 / PEND_G_L)
        @test !(report.committed_checks.θ ≈ 0.1)
    end

    @testset "a mover at the commit shows in the committed-state checks (§14.8, D-262)" begin
        # The handler resets the solved θ = 0.5 to 0 at boundary zero, and the
        # checks read the moved point: `θ` returns it and `hold` fails on it.
        sim = Simulation(fed(Snapback(0.3), :u); h_max = 1//10)
        problem = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = snap_decide_u, reads = both_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,),
                              checks = (r, d) -> (θ = r.θ, hold = r.θ - 0.5),
                              check_tolerances = (θ = 1.0, hold = 1e-6))
        report = @test_logs((:warn, r"^TrimCommitEvents"), (:warn, r"^TrimCommitResiduals"),
                            (:warn, r"^TrimCommitChecks"),
                            trim!(sim, problem; baseline = pend_base()))
        @test report.converged
        @test report.committed_checks.θ === 0.0            # the moved point, not the solved 0.5
        @test report.committed_checks.hold ≈ -0.5
    end

    @testset "the commit is literally an `init!` over the same composite (§14.8, §14.9)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        twin = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, u_problem(); baseline = pend_base(), t0 = 0.75)

        # The hand-written spelling of what `trim!` ran: the same composite over the
        # same baseline at the same anchor, which is why the commit's totality is
        # setup's and the check is structurally unfailable through this path.
        init!(twin, override(pend_base(), decide_u(report.solution)); t0 = 0.75)
        @test world(twin) == world(sim)
        @test lifecycle(twin) === lifecycle(sim)
    end

    @testset "a stopped simulation trims from an authored baseline at a new anchor (§14.8, §12.6)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        init!(sim, combine(at("c", condition(Pendulum(); θ = 0.2)),
                           set(u = (in = 1.0,))))
        run!(sim; t_end = 0.4)
        @test lifecycle(sim) === :stopped && latest(sim).boundary == 4

        # The commit is an `init!`: `t0` re-anchors the clock and the origin
        # together, and the boundary count starts over.
        report = trim!(sim, u_problem(); baseline = pend_base(), t0 = 0.4)
        @test report.converged && report.committed_residuals !== nothing
        @test lifecycle(sim) === :initialized
        @test sim.model.executor.clock.t === 0.4 && sim.model.executor.clock.t₀ === Rational(0.4) && latest(sim).boundary == 0
        @test state(sim, "c") === (θ = 0.5, ω = 0.0)      # the problem's condition won
        @test signal(sim, "", :in) === report.solution.u
    end
end

function trim_evaluations()
    @testset "a condition may branch on the decisions, and the commit is the last evaluation's state (§14.7, §14.8)" begin
        # Below `u = 1` the condition holds a rate, whose damping moves the root by
        # `2·PEND_C`. Past it the rate is left out, and stands at its declared zero
        # rather than at the earlier iterate's value.
        evaluated = Any[]
        problem = TrimProblem(
            guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
            condition = d -> combine(set(u = (in = d.u,)),
                                     at("c", set(x = d.u < 1 ? (θ = 0.5, ω = 2.0) : (θ = 0.5,)))),
            reads = reads(θ = get_state("c", :θ), ω = get_state("c", :ω), ω̇ = get_deriv("c", :ω)),
            residuals = (r, d) -> (push!(evaluated, map(ForwardDiff.value, r)); (torque = r.ω̇,)),
            tolerances = (torque = 1e-9,))
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, problem)
        @test report.converged && report.solution.u ≈ PEND_G_L * sin(0.5)
        @test evaluated[1].ω === 2.0 && evaluated[end].ω === 0.0
        # The last two are the search's own last evaluation and the committed one.
        @test evaluated[end-1] == evaluated[end] && report.residuals == report.committed_residuals
        @test state(sim, "c") === (θ = 0.5, ω = 0.0) && signal(sim, "", :in) === report.solution.u
    end

    @testset "a condition that drops a root input at a later iterate is refused there (§14.6, §14.8)" begin
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        before = world(sim)
        d = carried(@test_throws DiagnosticError{UninitializedInputs} trim!(sim, TrimProblem(
            guess = (θ = 0.1,), lower = (θ = -1.0,), upper = (θ = 1.0,),
            condition = d -> d.θ == 0.1 ? decide_θ(d) : decide_θ_alone(d),
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = 1e-9,))))
        @test d.faces == [:in] && d.op === :trim!
        @test world(sim) == before && lifecycle(sim) === :built
    end

    @testset "a seeded evaluation yields the residual and its derivative together (§14.7)" begin
        # One evaluation is `r` and the columns of `J` beside it.
        probe = JacobianProbe(Float64[], Float64[])
        trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), θ_problem();
              baseline = pend_base(), backend = probe)
        @test only(probe.r) ≈ -PEND_G_L * sin(0.1) + 4.0
        @test only(probe.J) ≈ -PEND_G_L * cos(0.1)
    end

    @testset "past eight decisions one evaluation of the problem takes two passes, and its Jacobian is whole (§14.7, §14.8, D-272)" begin
        # Ten pendulums, each torque a decision: `ω̇ᵢ = -g_l·sin(θᵢ) + uᵢ`, so the
        # Jacobian is the identity and the solution the ten static torques.
        ids = ntuple(i -> Symbol(:c, i), 10)
        θs = NamedTuple{ids}(ntuple(i -> 0.05i, 10))
        world = Group(NamedTuple{ids}(ntuple(_ -> Pendulum(), 10));
                      input_wires = Tuple("in_$id" => "$id/u" for id in ids))
        decisions(v) = NamedTuple{ids}(ntuple(_ -> v, 10))
        problem = TrimProblem(
            guess = decisions(0.0), lower = decisions(-Inf), upper = decisions(Inf),
            condition = d -> combine((combine(at("$id", set(x = (θ = θs[id], ω = 0.0))),
                                              set(u = (; Symbol(:in_, id) => d[id]))) for id in ids)...),
            reads = reads(; (id => get_deriv("$id", :ω) for id in ids)...),
            residuals = (r, d) -> r, tolerances = decisions(1e-9))
        probe = JacobianProbe(Float64[], Float64[])
        sim = Simulation(world; h_max = 1//10)
        trim!(sim, problem; backend = probe)
        @test reshape(probe.J, 10, 10) == [Float64(i == j) for i in 1:10, j in 1:10]
        report = trim!(sim, problem)
        @test report.converged
        @test all(id -> report.solution[id] ≈ PEND_G_L * sin(θs[id]), ids)
    end

    @testset "a problem of other names, another baseline and a root of another type compile none of the service again (§9.7, D-289)" begin
        # Each problem has names, functions and a condition no other test's has.
        problem(decision, equation) = TrimProblem(
            guess = (; decision => 0.0), lower = (; decision => -Inf), upper = (; decision => Inf),
            condition = d -> combine(at("c", set(x = (θ = 0.5, ω = 0.0))), set(u = (in = d[decision],))),
            reads = reads(; equation => get_deriv("c", :ω)),
            residuals = (r, d) -> (; equation => r[equation]), tolerances = (; equation => 1e-9))
        layered = override(combine(pend_base()), at("c", set(x = (ω = 1.0,))))
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        layer = (_trim!, _search, _verdict!, _established, _lifted, _establish_condition!,
                 resolve_condition, _flat, _resolve_reads, _resolve_read, _rebase,
                 Redstone._walked_address, Redstone.resolve_authored)
        @test trim!(sim, problem(:first_torque, :first_balance); baseline = pend_base()).converged
        counts = specialization_counts(layer)
        @test trim!(sim, problem(:other_torque, :other_balance);
                    baseline = layered).converged
        @test specialization_counts(layer) == counts
        # The root's type is new to the process, and the baseline takes it through
        # every kind of node. A second `fed` would add none, since every `Group` is one type.
        bank = build_opaque(FreshBank((; c = Pendulum()), ("in" => "c/u",), ()))
        @test trim!(Simulation(bank; h_max = 1//10), problem(:other_torque, :other_balance);
                    baseline = layered).converged
        @test specialization_counts(layer) == counts
    end

    @testset "a build that lists `ServiceDual` holds the activation of both services (§9.7, D-272)" begin
        materialized = build(fed(Pendulum(), :u); activations = (Float64, ServiceDual))
        before = Set(keys(materialized.activations))
        @test ServiceDual in before
        sim = Simulation(materialized; h_max = 1//10)
        @test trim!(sim, u_problem(); baseline = pend_base()).converged
        linearize(sim, taps(x = (θ = get_state("c", :θ),), u = (u = get_input("", :in),)))
        @test Set(keys(materialized.activations)) == before    # no activation at either call
    end
end

function trim_doors()
    @testset "`trim!` is a stopped-sim service on a nominal deployment (§14.8, §12.6)" begin
        dual = Model(fed(Pendulum(), :u), D8; h_max = 1//10)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(dual, u_problem(); baseline = pend_base()))
        @test d.call === :trim! && d.reason === :non_nominal && startswith(d.value, "Model{")

        # And a value that is not a problem is a directive, not a `MethodError`.
        plain = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(plain, (guess = (u = 0.0,),); baseline = pend_base()))
        @test d.call === :trim! &&
              d.reason === :not_a_problem && d.argument === :problem &&
              occursin("NamedTuple", d.value)

        # `running` is the §11.3 freeze, as for every other §14 service. Both ends
        # of the run are test-controlled, exactly as in test_lifecycle.
        live = Simulation(armed(); h_max = 1//100)
        attach!(live, TailProbe(), NoClaim())   # a rostered device makes the loop yield every
                                                # 1 ms (§12.2), so the spin gets its turn on one thread
        init!(live, set(u = (in = 0.0,)))
        task = Threads.@spawn run!(live; t_end = 3.0e5)
        while lifecycle(live) !== :running && !istaskdone(task)   # a missed start fails below, never hangs
            yield()
        end
        d = carried(@test_throws DiagnosticError{ServiceLifecycle} trim!(live, u_problem(); baseline = pend_base()))
        stage!(live, "in" => 1.0)
        wait(task)
        @test d.op === :trim!
        @test d.status === :running
        @test d.legal == [:built, :initialized, :stopped]   # §12.6's row for `trim!`
    end

    @testset "`trim!` on a standalone model commits through the model's `init!` (§14.8, D-319)" begin
        model = Model(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(model, u_problem(); baseline = pend_base(), t0 = 0.25)
        @test report.converged
        @test report.solution.u ≈ PEND_G_L * sin(0.5)
        @test abs(report.residuals.torque) ≤ report.tolerances.torque
        @test report.status === :converged
        @test model.consistent
        @test model.executor.clock.t == 0.25 && model.executor.clock.t₀ == 0.25

        # No convergence, no commit: a fresh model stays not consistent. The problem is
        # the impossible balance of the no-convergence testset above.
        infeasible = TrimProblem(
            guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
            condition = d -> combine(at("c", set(x = (θ = d.θ, ω = 0.0))),
                                     set(u = (in = 2 * PEND_G_L,))),
            reads = torque_reads(), residuals = torque_only, tolerances = (torque = 1e-9,))
        fresh = Model(fed(Pendulum(), :u); h_max = 1//10)
        fresh_report = trim!(fresh, infeasible; baseline = pend_base())
        @test !fresh_report.converged && fresh_report.committed_residuals === nothing
        @test !fresh.consistent

        # A claimed model refuses the call before every evaluation: the
        # infeasible problem would return a report if the solve ran first.
        claimed = Model(fed(Pendulum(), :u); h_max = 1//10)
        sim = Simulation(claimed)
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(claimed, u_problem(); baseline = pend_base()))
        @test d.reason === :claimed && d.call === :trim! && lifecycle(sim) === :built
        d = carried(@test_throws DiagnosticError{ArgumentInvalid} trim!(claimed, infeasible; baseline = pend_base()))
        @test d.reason === :claimed && d.call === :trim! && lifecycle(sim) === :built
    end
end

function trim_mounts()
    @testset "a mounted problem solves what the flat world solves (§14.9, D-277)" begin
        # The decision's `u` entry reaches the root input through `rig`'s
        # face, and the read's path is joined below the mount.
        flat = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        flat_report = trim!(flat, θ_problem(); baseline = pend_base())
        wrapped = Simulation(rig_pend(); h_max = 1//10)
        wrapped_report = trim!(wrapped, at("rig", θ_problem()); baseline = rig_base())
        @test flat_report.converged
        for f in (:converged, :solution, :residuals, :status, :n_evaluations, :n_iterations)
            @test getfield(wrapped_report, f) == getfield(flat_report, f)
        end
        @test state(wrapped, "rig/c") == state(flat, "c")

        # Mounted twice, the chain walked a level at a time.
        deep = Simulation(outer_pend(); h_max = 1//10)
        deep_report = trim!(deep, at("outer", at("rig", θ_problem())); baseline = outer_base())
        for f in (:converged, :solution, :residuals, :status, :n_evaluations, :n_iterations)
            @test getfield(deep_report, f) == getfield(flat_report, f)
        end
        @test state(deep, "outer/rig/c") == state(flat, "c")
    end

    @testset "a problem with checks relocates, the check fields passing through (§14.9, D-262, D-277)" begin
        problem = TrimProblem(guess = (θ = 0.1,), lower = (θ = -π/2,), upper = (θ = π/2,),
                              condition = decide_θ, reads = both_reads(),
                              residuals = torque_only, tolerances = (torque = 1e-9,),
                              checks = (r, d) -> (θ = r.θ - d.θ,),
                              check_tolerances = (θ = 1e-12,))
        mounted_problem = at("rig", problem)
        @test mounted_problem.checks === problem.checks &&
              mounted_problem.check_tolerances === problem.check_tolerances
        flat_report = @test_logs trim!(Simulation(fed(Pendulum(), :u); h_max = 1//10), problem;
                                       baseline = pend_base())
        wrapped_report = @test_logs trim!(Simulation(rig_pend(); h_max = 1//10), mounted_problem;
                                          baseline = rig_base())
        @test wrapped_report.converged
        @test wrapped_report.committed_checks == flat_report.committed_checks
        @test abs(wrapped_report.committed_checks.θ) ≤ 1e-12
    end

    @testset "an empty prefix is refused when the problem is mounted (§14.9, D-278)" begin
        d = carried(@test_throws DiagnosticError{ReadSetMisuse} at("", pendulum_problem()))
        @test d.reason === :empty_prefix
    end

    @testset "a face the world computes is untrimmable from outside (§14.9)" begin
        # Mounted where its input face is a root input's, the problem solves.
        sim = Simulation(fed(Pendulum(), :u); h_max = 1//10)
        report = trim!(sim, at("c", pendulum_problem()); baseline = pend_base())
        @test report.converged && report.solution.u ≈ PEND_G_L * sin(0.5)
        @test signal(sim, "", :in) === report.solution.u

        # Mounted where a discrete producer feeds that face, the condition's entry
        # is refused naming the producer, and nothing is written.
        refused = Simulation(sampled_pend(); h_max = 1//10, Δt_base = 1//10)
        err = failure(() -> trim!(refused, at("c", pendulum_problem()); baseline = sampled_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa ConditionResolution && d.reason === :internally_wired
        @test d.path == "c" && d.field === :u && d.producer == ("ctl", :u)
        @test lifecycle(refused) === :built
    end

    @testset "a malformed `reads` passes through the lift, and setup names it (§14.7, §14.9)" begin
        problem = TrimProblem(guess = (u = 0.0,), lower = (u = -Inf,), upper = (u = Inf,),
                              condition = decide_u, reads = (;), residuals = torque_only,
                              tolerances = (torque = 1e-9,))
        mounted_problem = at("rig", problem)                  # the lift never raises
        @test mounted_problem.reads === (;)
        err = failure(() -> trim!(Simulation(rig_pend(); h_max = 1//10), mounted_problem;
                                  baseline = rig_base()))
        d = only(diagnostics(err))
        @test err isa DiagnosticError && d isa TrimProblemInvalid && d.reason === :not_a_read_set
        @test d.field === :reads && d.observed === typeof((;))
    end

    @testset "a decision enters a struct root input through its owner's conversion at the `Dual` (§14.3, §14.7)" begin
        # `ẋ = k.b − k.a·x` at the default `x = 1`, with `k.b = 1`: the decision
        # `a` balances it at `a = 1`. It arrives in an `SVector` of `Dual`s, which
        # StaticArrays converts to the pair at the cell's type.
        problem(residuals) = TrimProblem(; guess = (a = 0.5,), lower = (a = -Inf,), upper = (a = Inf,),
                                         condition = d -> set(u = (in = SVector(d.a, 1.0),)),
                                         reads = reads(ẋ = get_deriv("c", :x)), residuals,
                                         tolerances = (rate = 1e-9,))
        for P in (CountedPair{Float64}, StrictPair{Float64})
            sim = Simulation(fed(Drifting{P}(), :k); h_max = 1//10)
            report = trim!(sim, problem((r, d) -> (rate = r.ẋ,));
                           baseline = set(u = (in = SVector(0.0, 0.0),)))
            @test report.converged && report.solution.a ≈ 1.0
            @test signal(sim, "", :in) == SVector(report.solution.a, 1.0)
        end
        # A constructor that validates takes the guess and refuses a later
        # iterate: the root `a = −1` lies past it, and the search's step meets it.
        sim = Simulation(fed(Drifting{GuardedPair{Float64}}(), :k); h_max = 1//10)
        err = failure(() -> trim!(sim, problem((r, d) -> (rate = r.ẋ - 2.0,));
                                  baseline = set(u = (in = SVector(0.0, 0.0),))))
        @test err isa DiagnosticError{UserCodeFraming}
        d = diagnostic(err)
        @test d.fn == "convert" && d.face === :in && d.cause isa DomainError
        @test d.inner <: GuardedPair{<:ForwardDiff.Dual}
        @test lifecycle(sim) === :built
    end
end
