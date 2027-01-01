# The longitudinal aircraft's testset, pinning what `longitudinal_aircraft.md` claims. The
# pins are probed values.

import RedstoneExamples: Longitudinal, level_flight, longitudinal_taps, lqr_gains, pitch_hold, autopilot, cruise,
    piloted, hand_flown, approach, flight_modes, manual, MANUAL, CASCADE, TRACKER, sensor_noise_psd, sensor_multipliers
import Redstone: Relative
import Redstone.Library: LQRTracker, Pack, Unpack, Delay


# The aircraft trimmed at level flight, the simulation left at the commit.
function trimmed_aircraft()
    sim = Simulation(Longitudinal(); h_max = 1//100)
    report = trim!(sim, level_flight(); baseline = set(u = (δe = 0.0, δt = 0.5)))
    (sim, report)
end

# The aircraft at the state values `x`, the rest at their defaults, under the trim controls.
at_trim(solution, x) = set(; x, u = (δe = solution.δe, δt = solution.δt))

# Chapter 3's flight: chapter 1's open loop from 55 m/s at the trim controls under the deployment
# keywords given, landing on the instants `land_at`, its airspeed logged.
function fly_open_loop(solution; land_at = (), deployment...)
    sim = Simulation(Longitudinal(); deployment...)
    init!(sim, at_trim(solution, (V = 55.0, θ = solution.θ)); land_at)
    run!(sim; t_end = 120.0)
    series(sim, reads(V = get_output("", :V)))
end

# Chapter 3's reference for a flight, which lands on every boundary of it.
reference_flight(solution, flight) = fly_open_loop(solution; h_max = 1//100, land_at = flight.t)

# The largest airspeed gap between a flight and its reference over the flight's boundaries.
airspeed_gap(flight, reference) =
    maximum(t -> abs(flight(t).V - reference(t).V), flight.t)

# Chapter 4's loop at the trim, on either tier, the pitch-rate loop's integral term holding the trim
# elevator, negated: the continuous PID's state or the discrete one's store. The discrete loop ticks
# at `Δt_base`. The reference starts `θ_step` above the trim.
function pitch_hold_at_trim(solution; discrete = false, θ_step = 0.0, Δt_base = 1//50)
    sim = Simulation(pitch_hold(; discrete); h_max = 1//200, (discrete ? (; Δt_base) : (;))...)
    integral = discrete ? set(s = (u_int = -solution.δe,)) : set(x = (u_int = -solution.δe,))
    init!(sim, combine(set(u = (θ_ref = solution.θ + θ_step, δt = solution.δt)),
                       at("plant", set(x = (θ = solution.θ,))), at("q_ctl", integral)))
    sim
end

# Chapter 4's tap set on the pitch hold: the two controllers' integral terms, outermost first, and the
# plant's states but the altitude, the reference in and the pitch angle out.
pitch_hold_taps() = taps(x = (; θ_int = get_state("θ_ctl", :u_int), q_int = get_state("q_ctl", :u_int),
                              get_state("plant", (:V, :γ, :θ, :q))...),
                         u = (θ_ref = get_input("", :θ_ref),), y = (θ = get_output("plant", :θ),))

# Chapter 4's two formulas on `(A, B, C, D)` models, of Stevens, Lewis and Johnson, section 3.9:
# `first` driving `second`, whose `D` is zero, and the unity feedback around such a chain.
chain(first, second) = (A = [first.A zeros(size(first.A, 1), size(second.A, 1)); second.B * first.C second.A],
                        B = [first.B; second.B * first.D], C = [zeros(1, size(first.A, 1)) second.C])
close_loop(loop) = (A = loop.A - loop.B * loop.C, B = loop.B)
pi_controller(; Kp, Ki) = (A = [0.0;;], B = [Ki;;], C = [1.0;;], D = [Kp;;])

# Chapter 4's loops built by hand with the gains of `pitch_hold`, each cut at its error: the pitch-rate
# loop on the aircraft's states `(V, γ, θ, q)`, and the attitude loop around the closed pitch-rate loop.
function pitch_loops_by_hand(linearization)
    aircraft = (A = linearization.A[1:4, 1:4], B = -linearization.B[1:4, 1:1])
    rate = chain(pi_controller(Kp = 0.4, Ki = 1.2), (; aircraft..., C = [0 0 0 1]))
    attitude = chain(pi_controller(Kp = 2.0, Ki = 0.5), (; close_loop(rate)..., C = [0 0 0 1 0]))
    (; aircraft, rate, attitude)
end

# The crossover frequency, the phase margin in degrees and the phase's range of a loop cut open, on the
# page's grid.
function margins(loop)
    ω = exp10.(range(-2, 2; length = 40001))
    L = [(loop.C * ((im * w * I - loop.A) \ loop.B))[1] for w in ω]
    k = findfirst(l -> abs(l) < 1, L)
    (ω_c = ω[k], phase_margin = 180 + rad2deg(angle(L[k])), phases = extrema(rad2deg ∘ angle, L))
end

# The deployment of chapters 5 to 8: the plant's step at 2.5 ms and the base tick at 5 ms. The
# models state no seconds, so the base tick sets every rate: without it the deployment is refused.
loop_deployment = (h_max = 1//400, Δt_base = 1//200)

# Every sensor's noise off.
quiet = (q = 0.0, θ = 0.0, γ = 0.0, h = 0.0, V = 0.0)

# Chapter 5's loop flown from the trim, the altitude reference `h_step` above it from the start.
function fly_autopilot(solution; h_step = 50.0, noise_psd = sensor_noise_psd, t_end = 120.0)
    sim = Simulation(autopilot(solution; noise_psd); loop_deployment...)
    init!(sim, override(cruise(solution), set(u = (h_ref = 1000.0 + h_step,))))
    run!(sim; t_end)
    sim
end

# The scenarios below stage each write while stopped at its nominal time. It applies at the start
# of the next step, and a discrete component reads it at its next tick.

# Chapter 6's flight, on `piloted` or nested in `approach`: the pilot holds the trim, pulls the
# elevator 0.02 rad over [5, 7) s and, unless `engage` is false, engages the autopilot at 30 s, and
# the simulation stops at `until`.
function fly_by_hand!(sim, solution; until = 60.0, engage = true)
    step!(sim; t_until = 5)
    stage!(sim, "δe_pilot" => solution.δe - 0.02)
    step!(sim; t_until = 7)
    stage!(sim, "δe_pilot" => solution.δe)
    step!(sim; t_until = 30)
    engage && stage!(sim, "engage" => true)
    step!(sim; t_until = until)
end

# The approach's reference, staged by the run from 1000 m down at `sink_rate`, one write per tick of
# the altitude loop, until the stop request ends the run or 10 000 writes pass, so that a write that
# never lands fails the testset instead of hanging it. Returns the count of writes.
function descend!(sim; sink_rate = 1.5)
    h_ref = 1000.0
    n_writes = 0
    while lifecycle(sim) !== :stopped && n_writes < 10_000
        h_ref -= sink_rate / 10
        stage!(sim, "h_ref" => h_ref)
        step!(sim; t_plus = 1//10)
        n_writes += 1
    end
    n_writes
end

# The plant's four logged outputs a replay or a restore is compared on.
plant_outputs(sim, path) = series(sim, reads(get_output(path, (:h, :θ, :V, :q)))).columns

# The instants at which a logged signal changes value.
change_times(sim, column) = logged_times(sim)[2:end][diff(column) .!= 0]

# Whether `t` sits on the grid of `rate` hertz.
on_grid(t, rate) = isapprox(rate * t, round(rate * t); atol = 1e-6)

# Chapter 9's design loop: the aircraft under the continuous `LQRTracker` of `lqr_gains`, trimmed at
# the linearization's operating point and reading the plant's state, under the root inputs `h_ref`
# and `V_ref`.
function design_loop(linearization)
    (; x₀, u₀, y₀, x_labels, u_labels, y_labels) = linearization
    law = LQRTracker(; lqr_gains(linearization)..., x_trim = x₀, u_trim = u₀, z_trim = y₀)
    Group((; plant = Longitudinal(), lqr = law, x_pack = Pack{Float64, x_labels}(), z_pack = Pack{Float64, y_labels}(),
             z_ref_pack = Pack{Float64, y_labels}(), u_unpack = Unpack{Float64, u_labels}());
          input_wires = ("h_ref" => "z_ref_pack/h", "V_ref" => "z_ref_pack/V"),
          local_wires = ("plant/V" => "x_pack/V", "plant/γ" => "x_pack/γ", "plant/θ" => "x_pack/θ",
                         "plant/q" => "x_pack/q", "plant/h" => "x_pack/h", "plant/h" => "z_pack/h",
                         "plant/V" => "z_pack/V", "x_pack/y" => "lqr/x", "z_pack/y" => "lqr/z",
                         "z_ref_pack/y" => "lqr/z_ref", "lqr/u" => "u_unpack/u",
                         "u_unpack/δe" => "plant/δe", "u_unpack/δt" => "plant/δt"))
end

# The commands of `tracker(linearization)` alone, a tenth of a second after it reads the
# root inputs `inputs`.
function tracker_commands(linearization, inputs)
    sim = Simulation(RedstoneExamples.tracker(linearization); loop_deployment...)
    init!(sim, set(u = inputs))
    step!(sim; t_plus = 1//10)
    (Redstone.signal(sim, "u_unpack", :δe), Redstone.signal(sim, "u_unpack", :δt))
end

# The design loop's tap set: the plant's states and the tracker's two integral terms, the references
# in and the commands out.
design_taps() = taps(x = (; get_state("plant", (:V, :γ, :θ, :q, :h))...,
                          q_δe = get_state("lqr", "[1]"), q_δt = get_state("lqr", "[2]")),
                     u = get_input("", (:h_ref, :V_ref)), y = get_output("plant", (:h, :V)))

# Chapter 9's model, or `model` in its place, flown from the trim under `mode` from the outset, the
# altitude reference stepped `h_step` at 5 s. The latch publishes the mode at its first tick after
# the start, 0.1 s.
function fly_modes(solution, linearization, mode; noise_psd = sensor_noise_psd, h_step = 50.0, t_end = 120.0,
                   model = flight_modes(solution, linearization; noise_psd))
    sim = Simulation(model; loop_deployment...)
    init!(sim, override(manual(solution), set(u = (mode = mode,))))
    step!(sim; t_until = 5)
    stage!(sim, "h_ref" => 1000.0 + h_step)
    run!(sim; t_end)
    sim
end

# Chapter 9's model with a `Delay` of `n_ticks` base ticks on each selected command before the
# actuators, holding the trim's controls at its first publications.
function with_command_delay(model, solution, n_ticks)
    children = merge(model.children, (delay_δe = Delay(K = n_ticks, v0 = solution.δe),
                                      delay_δt = Delay(K = n_ticks, v0 = solution.δt)))
    wires = map(local_wires(model)) do wire
        wire == ("selection/δe" => "actuators/δe_cmd") ? ("delay_δe/y" => "actuators/δe_cmd") :
        wire == ("selection/δt" => "actuators/δt_cmd") ? ("delay_δt/y" => "actuators/δt_cmd") : wire
    end
    Group(model; children, local_wires = (wires..., "selection/δe" => "delay_δe/u", "selection/δt" => "delay_δt/u"))
end

# Chapter 9's model with its tracker's law at `multiplier` base ticks.
tracker_at(model, multiplier) =
    Group(model; children = merge(model.children,
                                  (tracker = Group(model.children.tracker; sample_times = (lqr = Relative(multiplier),)),)))

# Chapter 9's tour, the writes staged while stopped at their nominal times: chapter 6's pull by hand,
# the cascade engaged at 30 s, the reference stepped to 1050 m at 60 s, the tracker in command at
# 65 s mid-climb, the cascade at 120 s and the tracker at 150 s in steady flight, and the pilot at
# 180 s, to 190 s.
const tour_modes = ((30.0, CASCADE), (65.0, TRACKER), (120.0, CASCADE), (150.0, TRACKER), (180.0, MANUAL))
function fly_tour(solution, linearization)
    sim = Simulation(flight_modes(solution, linearization); loop_deployment...)
    init!(sim, manual(solution))
    writes = sort([(5.0, "δe_pilot" => solution.δe - 0.02), (7.0, "δe_pilot" => solution.δe),
                   (60.0, "h_ref" => 1050.0), ((t => ("mode" => mode) for (t, mode) in tour_modes)...)]; by = first)
    for (t, write) in writes
        step!(sim; t_until = t)
        stage!(sim, write)
    end
    run!(sim; t_end = 190.0)
    sim
end

# The testset is split into functions, since Julia 1.13 miscompiles one past 10,000 basic blocks
# (llvm/llvm-project#138208).
_test_longitudinal_plant(sim, report, solution, linearization) = @testset "chapters 1 to 3: the aircraft trims, linearizes and flies open loop (§10.2, §14.7, §14.8, §14.10)" begin
    @testset "the aircraft and the chapters' loops build under both activations (§9.4)" begin
        for model in (Longitudinal(), pitch_hold(), pitch_hold(discrete = true), autopilot(solution), piloted(solution),
                      approach(solution), flight_modes(solution, linearization))
            @test build(model; activations = (Float64, ProbeDual)) isa Build
        end
    end

    @testset "level flight trims in three iterations to the pinned point (§14.7, §14.8)" begin
        @test report.status == :converged
        @test report.n_iterations == 3
        @test solution.θ ≈ 0.019930198715528237 atol = 1e-6
        @test solution.δe ≈ 0.025058167737049112 atol = 1e-6
        @test solution.δt ≈ 0.37233719527321874 atol = 1e-6
        @test all(residual -> abs(residual) < 1e-9, report.residuals)
        plant_state = state(sim, "")
        @test plant_state.V == 50.0
        @test plant_state.γ == 0.0
        @test plant_state.q == 0.0
        @test plant_state.h == 1000.0
        @test plant_state.θ == solution.θ
    end

    @testset "the linearization at the trim has the short period, the phugoid and a pure integrator (§14.10)" begin
        @test linearization.x_labels == (:V, :γ, :θ, :q, :h)
        @test linearization.u_labels == (:δe, :δt)
        λs = eigvals(linearization.A)
        upper = filter(λ -> imag(λ) > 0, λs)
        @test length(upper) == 2
        short_period = upper[argmax(imag.(upper))]
        phugoid = upper[argmin(imag.(upper))]
        @test abs(short_period) ≈ 5.432560858623229 atol = 1e-3
        @test -real(short_period) / abs(short_period) ≈ 0.5660263823274105 atol = 1e-3
        @test abs(phugoid) ≈ 0.2305636330420722 atol = 1e-3
        @test -real(phugoid) / abs(phugoid) ≈ 0.06699657662280878 atol = 1e-3
        @test count(λ -> abs(λ) < 1e-9, λs) == 1
    end

    @testset "the open loop from 55 m/s crosses the trim airspeed every half phugoid period (§10.2)" begin
        open_loop = Simulation(Longitudinal(); h_max = 1//100)
        init!(open_loop, at_trim(solution, (V = 55.0, θ = solution.θ)))
        run!(open_loop; t_end = 120.0)
        times = logged_times(open_loop)
        Vs = logged_signal(open_loop, "", :V)
        @test length(times) == 12001
        @test minimum(Vs) < 47
        # The probe's crossings: 6.62, 20.12, 33.9, 47.45, 61.19, 74.78.
        first_six = crossings(times, Vs, 50.0)[1:6]
        @test isapprox((first_six[6] - first_six[1]) / 5, π / 0.23005; rtol = 0.01)
    end

    @testset "chapter 1: the declared defaults at half throttle are no equilibrium, and from the companion's rounded trim the open loop swings between 46 and 55 m/s, 46 m up, at a 27.3 s period (§10.2)" begin
        # The page's first call: the derivative at the declared defaults, elevator centered.
        ẋ = Redstone.x_deriv(Longitudinal(), (x = Redstone.x_init(Longitudinal()), u = (δe = 0.0, δt = 0.5)))
        @test ẋ.V ≈ 0.40475 atol = 1e-6
        @test ẋ.γ ≈ -0.0492 atol = 1e-6
        @test ẋ.q ≈ 1.020833 atol = 1e-6
        @test ẋ.θ == 0.0
        @test ẋ.h == 0.0
        page = Simulation(Longitudinal(); h_max = 1//100)
        init!(page, set(x = (V = 55.0, θ = 0.019930), u = (δe = 0.025058, δt = 0.37234)))
        run!(page; t_end = 120.0)
        times = logged_times(page)
        Vs = logged_signal(page, "", :V)
        @test length(times) == 12001
        @test minimum(Vs) ≈ 45.872 atol = 1e-3
        @test maximum(Vs) == 55.0
        @test maximum(logged_signal(page, "", :h)) ≈ 1046.016 atol = 1e-3
        # The probe's upward crossings: 20.12, 47.45, 74.78, 102.11.
        upward = [times[i] for i in 2:length(Vs) if Vs[i - 1] < 50.0 ≤ Vs[i]]
        @test length(upward) == 4
        @test all(period -> isapprox(period, 27.33; atol = 0.01), diff(upward))
    end

    @testset "chapter 2: an empty baseline trims to the same point, the aircraft rests on the committed trim, and at 20 m/s the trim stalls on the pitch bound and commits nothing (§14.8)" begin
        resting = Simulation(Longitudinal(); h_max = 1//100)
        unbased = trim!(resting, level_flight())
        @test unbased.n_iterations == 3
        @test all(name -> isapprox(unbased.solution[name], solution[name]; atol = 1e-12), keys(solution))
        run!(resting; t_end = 120.0)
        @test maximum(abs, logged_signal(resting, "", :V) .- 50.0) < 1e-8
        @test maximum(abs, logged_signal(resting, "", :h) .- 1000.0) < 1e-7
        slow_sim = Simulation(Longitudinal(); h_max = 1//100)
        slow = trim!(slow_sim, level_flight(V = 20.0))
        @test slow.status == :stalled
        @test slow.saturated == [(:θ, :upper)]
        @test lifecycle(slow_sim) == :built
    end

    @testset "chapter 3: the Jacobian's entries are exact and match central differences, and the short period bounds the step (§14.10, §10.2)" begin
        A = linearization.A
        @test A[5, 2] == 50.0
        @test A[3, 4] == 1.0
        @test all(iszero, A[:, 5])
        # With no pitch rate `q̇` goes with `V²`, so the entry is twice the trim's residual over `V`.
        @test A[4, 1] ≈ 2 * linearization.ẋ₀[4] / 50.0 rtol = 1e-8
        @test abs(A[4, 1]) < 1e-12
        # Central differences of the plant's `x_deriv` at the trim, the page's in the plain form,
        # which names the vectors by the label tuples; the probe's largest gap is 1.53e-10.
        (; x₀, u₀, x_labels, u_labels) = linearization
        u = NamedTuple{u_labels}(Tuple(u₀))
        f(v) = collect(Redstone.x_deriv(Longitudinal(), (x = NamedTuple{x_labels}(Tuple(v)), u)))
        ε = 1e-6
        A_fd = reduce(hcat, [(f(x₀ + ε * e) - f(x₀ - ε * e)) / 2ε for e in eachcol(I(5))])
        @test maximum(abs, A_fd - A) < 1e-8
        diverged = try
            fly_open_loop(solution; h_max = 1)
            nothing
        catch err
            err
        end
        @test diverged isa Redstone.StepError{Redstone.NonfiniteState}
        bounded = fly_open_loop(solution; h_max = 1//10)
        @test length(bounded.t) - 1 == 1200
        # The probe's largest gap: 4.63e-6 m/s.
        reference = reference_flight(solution, bounded)
        @test length(reference.t) - 1 == 12_000
        @test issubset(bounded.t, reference.t)
        @test airspeed_gap(bounded, reference) ≈ 4.63e-6 rtol = 0.02
        # The page's three tolerances, with the probe's steps and largest gaps in m/s. A reference
        # that misses an instant would be read a whole step away from it.
        flights = map(((1e-3, 205, 4.930e-5), (1e-4, 225, 2.167e-6), (1e-5, 287, 1.538e-7))) do (reltol, n_steps, gap)
            flight = fly_open_loop(solution; h_max = 1,
                                   algorithm = Redstone.DP5(; reltol, abstol = reltol / 1000))
            reference = reference_flight(solution, flight)
            @test length(flight.t) - 1 ≈ n_steps rtol = 0.02
            @test issubset(flight.t, reference.t)
            @test airspeed_gap(flight, reference) ≈ gap rtol = 0.05
            flight
        end
        # The page's figure, at the default tolerance. The probe's steps: the first of 25.5 ms, from
        # 0.512 to 0.683 s between 3 and 10 s, and 77% of the later ones within 0.1 s of 0.6 s. The
        # last is left out, since `t_end` may cut it.
        default = first(flights)
        step_lengths = diff(default.t)
        step_starts = default.t[1:end-1]
        @test first(step_lengths) ≈ 2.55e-2 rtol = 0.02
        @test all(h -> 0.5 < h < 0.69, step_lengths[(step_starts .>= 3.0) .& (step_starts .< 10.0)])
        later = step_lengths[(step_starts .>= 10.0) .& (step_starts .< 119.0)]
        @test count(h -> abs(h - 0.6) <= 0.1, later) >= 0.7 * length(later)
    end
end

_test_longitudinal_pitch_hold(solution, linearization) = @testset "chapter 4: the pitch hold on both tiers agrees with the loop built by hand (§6.3, §14.10)" begin
    @testset "chapter 4: the continuous pitch hold linearizes with unit DC gain, the discrete one refuses (§14.10, D-272)" begin
        closed = linearize(pitch_hold_at_trim(solution), pitch_hold_taps())
        # The probe's eigenvalues: -6.898 ± 4.810im, -0.927 ± 0.982im, -0.279 and -0.053.
        λs = eigvals(closed.A)
        @test all(λ -> real(λ) < 0, λs)
        @test maximum(imag, λs) ≈ 4.80975588051269 atol = 1e-6
        @test maximum(real, λs) ≈ -0.05326637864386656 atol = 1e-6
        @test (closed.D - closed.C * (closed.A \ closed.B))[1] ≈ 1 atol = 1e-9
        refusal = try
            linearize(pitch_hold_at_trim(solution; discrete = true), pitch_hold_taps())
            nothing
        catch err
            err
        end
        # The discrete tier holds the two controllers' stores and the reference the outer one reads:
        # one refusal for each tap.
        @test refusal isa DiagnosticError
        @test all(d -> d isa TapResolution, diagnostics(refusal))
        @test sort([(d.reason, d.tap) for d in diagnostics(refusal)]) ==
              [(:discrete_state, :x), (:discrete_state, :x), (:unseedable, :u)]
    end

    @testset "chapter 4: the pitch hold rests at the trim, and its linearization equals the two loops closed by hand on the aircraft's A and B (§14.10)" begin
        closed = linearize(pitch_hold_at_trim(solution), pitch_hold_taps())
        # The probe's largest derivative at rest: 9.1e-16.
        @test maximum(abs, closed.ẋ₀) <= 1e-10
        (; rate, attitude) = pitch_loops_by_hand(linearization)
        by_hand = close_loop(attitude)
        # The probe's differences: 3.6e-15 and 0.0.
        @test maximum(abs, by_hand.A - closed.A) <= 1e-12
        @test maximum(abs, by_hand.B - closed.B) <= 1e-12
        # The short period, which the pitch-rate loop damps: the probe's ωn = 8.185 rad/s and ζ = 0.908
        # with that loop closed, and 8.409 rad/s and 0.820 with both, against 5.433 rad/s and 0.566.
        for (A, ωn, ζ) in ((close_loop(rate).A, 8.185255374214618, 0.9078255799915479),
                           (closed.A, 8.409187672031873, 0.8202784520185401))
            λs = eigvals(A)
            short_period = λs[argmax(imag.(λs))]
            @test abs(short_period) ≈ ωn atol = 1e-6
            @test -real(short_period) / abs(short_period) ≈ ζ atol = 1e-6
        end
    end

    @testset "chapter 4: the pitch-rate loop crosses over at 11.1 rad/s with 98° of phase margin and the attitude loop at 1.5 rad/s with 65°, and neither phase reaches -180° (§14.10)" begin
        (; rate, attitude) = pitch_loops_by_hand(linearization)
        # The page's grid: 11.0637 rad/s and 98.436°, the phase within (-89.61°, 66.49°); 1.5244 rad/s
        # and 65.441°, the phase within (-174.67°, -106.23°).
        for (loop, ω_c, phase_margin) in ((rate, 11.063690037685937, 98.43552019823848),
                                          (attitude, 1.5244037203174374, 65.44140922534432))
            m = margins(loop)
            @test m.ω_c ≈ ω_c atol = 1e-3
            @test m.phase_margin ≈ phase_margin atol = 0.05
            # `angle` wraps at ±180°, so a phase that passed -180° would show near 180°.
            @test last(m.phases) < 90
        end
    end

    @testset "chapter 4: the discrete pitch hold declares no rate and is refused without a base tick, refuses its integral term as a state, and moves the elevator only at its 50 Hz ticks (§6.3, §9.2, §14.3)" begin
        refusal = try
            Simulation(pitch_hold(discrete = true); h_max = 1//200)
            nothing
        catch err
            err
        end
        @test refusal isa DiagnosticError
        diagnostic = only(diagnostics(refusal))
        @test diagnostic isa Redstone.DeploymentInvalid
        @test (diagnostic.parameter, diagnostic.reason) == (:Δt_base, :unanchored)
        @test length(diagnostic.paths) == 2
        misplaced = combine(set(u = (θ_ref = solution.θ, δt = solution.δt)), at("plant", set(x = (θ = solution.θ,))),
                            at("q_ctl", set(x = (u_int = -solution.δe,))))
        refusal = try
            init!(Simulation(pitch_hold(discrete = true); h_max = 1//200, Δt_base = 1//50), misplaced)
            nothing
        catch err
            err
        end
        @test refusal isa DiagnosticError
        @test only(diagnostics(refusal)) isa Redstone.ConditionResolution
        sim = pitch_hold_at_trim(solution; discrete = true, θ_step = 0.05)
        run!(sim; t_end = 9.0)
        # The probe's changes: the first at 0.02 s, 450 over 9 s.
        changes = change_times(sim, series(sim, reads(δe = get_output("to_elevator"))).δe)
        @test length(changes) == 450
        @test all(t -> on_grid(t, 50), changes)
    end

    @testset "chapter 4: the continuous step peaks at 2.24 s, 16% over, and the discrete loop departs from it by 0.0005 rad at a base tick of 20 ms, 0.0012 at 50 ms and 0.0027 at 100 ms (§6.3)" begin
        function step_response(; keywords...)
            sim = pitch_hold_at_trim(solution; θ_step = 0.05, keywords...)
            run!(sim; t_end = 9.0)
            logged_signal(sim, "plant", :θ)
        end
        continuous = step_response()
        @test maximum(continuous) ≈ 0.07784047744431728 atol = 1e-5
        # The logged boundaries sit every 5 ms from 0, so the peak's index gives its time.
        @test (argmax(continuous) - 1) // 200 == 56//25
        # The probe's peaks, 0.077906, 0.077990 and 0.078086 rad, and its largest gaps.
        for (Δt_base, peak, gap) in ((1//50, 0.07790619771825448, 4.6600e-4), (1//20, 0.07798996014932223, 1.21973e-3),
                                     (1//10, 0.07808610100486407, 2.67161e-3))
            discrete = step_response(; discrete = true, Δt_base)
            @test maximum(discrete) ≈ peak atol = 1e-5
            @test maximum(abs, discrete .- continuous) ≈ gap rtol = 0.01
        end
    end
end

_test_longitudinal_autopilot(solution, linearization) = @testset "chapter 5: the autopilot and its sensing run at their rates and hold the altitude step (§6.3, §7.3, §13.7)" begin
    @testset "chapter 5: the autopilot rests at the trim (§14.5)" begin
        resting = fly_autopilot(solution; h_step = 0.0, noise_psd = quiet, t_end = 60.0)
        # The probe's largest drift: none, in any of the three.
        @test all(h -> abs(h - 1000) <= 1e-6, logged_signal(resting, "plant", :h))
        @test all(V -> abs(V - 50) <= 1e-6, logged_signal(resting, "plant", :V))
        @test all(θ -> abs(θ - solution.θ) <= 1e-6, logged_signal(resting, "plant", :θ))
    end

    @testset "chapters 5 to 9: with every noise off, each model's measurements equal the plant's outputs at their sensors' ticks (§3.2, §7.3)" begin
        # Each model passes `noise_psd` down to its sensing: one that drops it measures with the
        # default densities.
        for (model, initial, prefix) in ((autopilot(solution; noise_psd = quiet), cruise(solution), ""),
                                         (piloted(solution; noise_psd = quiet), hand_flown(solution), ""),
                                         (approach(solution; noise_psd = quiet), at("vehicle", hand_flown(solution)),
                                          "vehicle/"),
                                         (flight_modes(solution, linearization; noise_psd = quiet), manual(solution), ""))
            noiseless = Simulation(model; loop_deployment...)
            init!(noiseless, initial)
            run!(noiseless; t_end = 1.0)
            times = logged_times(noiseless)
            for (face, port, rate) in ((:q_meas, :q, 200), (:θ_meas, :θ, 50), (:γ_meas, :γ, 50), (:h_meas, :h, 10),
                                       (:V_meas, :V, 10))
                ticks = on_grid.(times, rate)
                @test logged_face(noiseless, "$(prefix)sensing", face)[ticks] ==
                      logged_signal(noiseless, "$(prefix)plant", port)[ticks]
            end
        end
    end

    climb = fly_autopilot(solution)

    @testset "chapters 5 to 9: the models declare no anchor, and each sensor and its controllers tick at one multiplier of the base tick (§6.3, §8.7)" begin
        for model in (autopilot(solution), piloted(solution), approach(solution), flight_modes(solution, linearization))
            @test isempty(build(model).structure.anchors)
        end
        # The schedule's divisors, in base ticks: the IMU's 1, the INS's 4 and the air data's 20,
        # the latch at the air data's, and the limiters at the base tick. `autopilot` has
        # no `selection`, `approach` holds `piloted` as `vehicle`, and chapter 9's model adds the
        # tracker at the IMU's.
        divisors = Dict("sensing/imu/q_noise" => 1, "sensing/imu/q_meas" => 1,
                        "sensing/ins/θ_noise" => 4, "sensing/ins/θ_meas" => 4,
                        "sensing/ins/γ_noise" => 4, "sensing/ins/γ_meas" => 4,
                        "sensing/air_data/h_noise" => 20, "sensing/air_data/h_meas" => 20,
                        "sensing/air_data/V_noise" => 20, "sensing/air_data/V_meas" => 20,
                        "cascade/q_ctl" => 1, "cascade/θ_ctl" => 4, "cascade/h_ctl" => 20, "cascade/V_ctl" => 20,
                        "selection/latch" => 20,
                        "actuators/δe_limiter" => 1, "actuators/δt_limiter" => 1)
        without_selection = filter(entry -> !startswith(entry.first, "selection/"), divisors)
        for (model, expected) in ((autopilot(solution), without_selection), (piloted(solution), divisors),
                                  (approach(solution), Dict("vehicle/" * path => D for (path, D) in divisors)),
                                  (flight_modes(solution, linearization), merge(divisors, Dict("tracker/lqr" => 1))))
            rows = Simulation(model; loop_deployment...).model.deployment.schedule.rows
            @test Dict(row.path => row.D for row in rows) == expected
            @test all(row -> row.anchor == 0 && row.Φ == 0, rows)
        end
        # The deployment gives the seconds: the same divisors at a base tick of 10 ms.
        slower = Simulation(piloted(solution); h_max = 1//400, Δt_base = 1//100).model.deployment.schedule.rows
        @test Dict(row.path => row.D for row in slower) == divisors
        @test Dict(row.path => row.Δt for row in slower)["cascade/h_ctl"] == 0.2
    end

    @testset "chapter 5: the attitude loop stops integrating on the side where the pitch-rate loop is on its limit, and on that side alone (§13.7, D-601)" begin
        # The cascade alone, its attitude reference zero. A pitch rate of 3 rad/s either way puts the
        # pitch-rate loop on the limit that opposes it, whatever the attitude error of 0.1 rad.
        for q_meas in (-3.0, 3.0), θ_meas in (-0.1, 0.1)
            sim = Simulation(RedstoneExamples.cascade(); loop_deployment...)
            init!(sim, set(u = (; h_ref = 1000.0, h_meas = 1000.0, V_ref = 50.0, V_meas = 50.0, θ_meas, q_meas)))
            step!(sim; t_plus = 1//10)
            @test Redstone.signal(sim, "", :δe) == sign(q_meas) * 0.5    # nose up, against a nose-down rate, is negative
            u_int = state(sim, "θ_ctl").u_int
            @test sign(-θ_meas) == sign(-q_meas) ? u_int == 0.0 : sign(u_int) == sign(-θ_meas)
        end
    end

    @testset "chapter 5: the pitch-rate loop ticks at 200 Hz, the attitude loop at 50 Hz, the altitude and airspeed loops at 10 Hz (§6.3)" begin
        # Each loop changes on its own grid and not only on the next coarser one. The log holds a
        # boundary every 2.5 ms, so half the boundaries fall between the base ticks, and the
        # pitch-rate loop shows no change at any of them.
        @test count(t -> !on_grid(t, 200), logged_times(climb)) == 24000
        for (loop, rate, coarser) in (("q_ctl", 200, 50), ("θ_ctl", 50, 10), ("h_ctl", 10, nothing), ("V_ctl", 10, nothing))
            changes = change_times(climb, logged_signal(climb, "cascade/$loop", :u))
            @test !isempty(changes)
            @test all(t -> on_grid(t, rate), changes)
            coarser === nothing || @test !all(t -> on_grid(t, coarser), changes)
        end
    end

    @testset "chapter 5: the autopilot holds the altitude step (§13.7)" begin
        # The probe's figures after 75 s: 0.0722 m and 0.0212 m/s; its peak 1050.056; its largest
        # airspeed excursion over the climb 3.4427 m/s.
        @test termination(climb).source isa EndTimeReached
        late = logged_times(climb) .>= 75
        @test all(h -> abs(h - 1050) <= 0.12, logged_signal(climb, "plant", :h)[late])
        @test all(V -> abs(V - 50) <= 0.035, logged_signal(climb, "plant", :V)[late])
        @test maximum(logged_signal(climb, "plant", :h)) < 1050.2
        @test maximum(abs, logged_signal(climb, "plant", :V) .- 50) ≈ 3.4427 atol = 0.02
    end

    @testset "chapter 5: each sensor samples and holds at its rate, each noise of its declared density and its own seed (§3.2, §7.3)" begin
        times = logged_times(climb)
        # The deviations per sample the densities declare at each sensor's rate, against the probe's
        # 0.001998 rad/s, 0.0005018 rad, 0.0005023 rad, 0.1322 m and 0.02004 m/s.
        sensors = ((:q_meas, :q, 200, 50, 0.002), (:θ_meas, :θ, 50, 10, 5e-4), (:γ_meas, :γ, 50, 10, 5e-4),
                   (:h_meas, :h, 10, nothing, sqrt(1.8e-3 / 0.1)), (:V_meas, :V, 10, nothing, 0.02))
        for (face, port, rate, coarser, σ) in sensors
            measured = logged_face(climb, "sensing", face)
            changes = change_times(climb, measured)
            @test all(t -> on_grid(t, rate), changes)
            coarser === nothing || @test !all(t -> on_grid(t, coarser), changes)
            noise = (measured .- logged_signal(climb, "plant", port))[on_grid.(times, rate)]
            @test isapprox(std(noise), σ; rtol = 0.1)
        end
        # The five noises draw from distinct seeds: each leaf's draws, read at its sensor's ticks, are
        # uncorrelated by draw with every other's. The probe's largest correlation over the ten
        # pairs: -0.057, the IMU's against the altitude's.
        draws = map((("imu/q_noise", 200), ("ins/θ_noise", 50), ("ins/γ_noise", 50), ("air_data/h_noise", 10),
                     ("air_data/V_noise", 10))) do (leaf, rate)
            logged_signal(climb, "sensing/$leaf", "")[on_grid.(times, rate)]
        end
        for i in 1:5, j in (i + 1):5
            n = min(length(draws[i]), length(draws[j]))
            @test abs(cor(draws[i][1:n], draws[j][1:n])) < 0.15
        end
    end

    @testset "chapter 5: the autopilot without a base tick is refused, naming its sixteen unanchored discrete components (§9.2)" begin
        refusal = try
            Simulation(autopilot(solution); h_max = 1//400)
            nothing
        catch err
            err
        end
        @test refusal isa DiagnosticError
        diagnostic = only(diagnostics(refusal))
        @test diagnostic isa Redstone.DeploymentInvalid
        @test (diagnostic.parameter, diagnostic.reason) == (:Δt_base, :unanchored)
        @test length(diagnostic.paths) == 16
    end

    @testset "chapter 5: the climb loses no altitude on its way, peaks at 1050.06 m and stays within 1 m of the reference from 25.8 s on, and the altitude's noise reads 0.132 m per sample at the air data's ticks (§7.3, §13.7)" begin
        times = logged_times(climb)
        h = logged_signal(climb, "plant", :h)
        # The probe's figures: a peak of 1050.0559 m, the last boundary off by 1 m at 25.77 s.
        @test maximum(h) ≈ 1050.0559 atol = 0.005
        @test times[findlast(hs -> abs(hs - 1050) > 1, h)] ≈ 25.77 atol = 0.05
        # The altitude never falls below its running peak on the way up. With the pitch-rate loop as
        # slow as the attitude loop around it, at the gains 0.2 and 0.4, it falls by 2.41 m.
        @test maximum((accumulate(max, h) .- h)[times .< 25]) <= 0.01
        # The page's figure, over the ticks after the first: 0.13218 m against the declared 0.13416.
        ticks = findall(on_grid.(times, 10))[2:end]
        noise = logged_signal(climb, "sensing/air_data/h_meas", "")[ticks] .- h[ticks]
        @test sqrt(sum(abs2, noise) / length(noise)) ≈ 0.1321775674523705 atol = 1e-3
    end
end

_test_longitudinal_approach(solution) = @testset "chapters 6 to 8: a flight by hand, engaged, landed, replayed and restored (§11.3, §12.6, §12.7, §13.5)" begin
    @testset "chapter 6: the tracking wires take the selected commands straight to the controllers' `NoFeedthrough` input `v` and close no algebraic loop (§5.4, §8.2, §13.8)" begin
        model = piloted(solution)
        @test ("selection/δe" => "cascade/δe_track") in local_wires(model)
        @test ("selection/δt" => "cascade/δt_track") in local_wires(model)
        # The feedthrough line lists no edge into a controller's `v`.
        edges = only(filter(startswith("  feedthrough:"), split(sprint(show, MIME"text/plain"(), build(model)), '\n')))
        @test !occursin(r"/v(,|$)", edges)
    end

    hand = Simulation(piloted(solution); loop_deployment...)
    init!(hand, hand_flown(solution))
    fly_by_hand!(hand, solution)
    run!(hand; t_end = 90.0)

    @testset "chapter 6: the pilot's staged commands and the engage land on their ticks (§11.3)" begin
        # Logged boundary k + 1 is the step's end t = k h, and a write staged at t applies from the
        # step after it, so the pull shows at boundary 2002, its release at 2802 and the engage
        # at 12002.
        staged = series(hand, reads(δe = get_input("", "δe_pilot"), engage = get_input("", "engage")))
        @test findfirst(!=(solution.δe), staged.δe) == 2002
        @test findfirst(==(solution.δe), staged.δe[2002:end]) + 2001 == 2802
        @test findfirst(identity, staged.engage) == 12002
        by_hand = window(hand, 0, 30)
        @test logged_face(hand, "selection", :δe)[by_hand] == staged.δe[by_hand]
        # The probe's altitudes by hand: up to 1016.7 m, down to 988.0 m.
        @test maximum(logged_signal(hand, "plant", :h)[by_hand]) > 1015
        # No sensor reaches the plant while the pilot flies, so the altitudes by hand carry no
        # noise. The probe's extremes over [0, 30): 988.0250 m and 1016.7352 m.
        low, high = extrema(logged_signal(hand, "plant", :h)[by_hand])
        @test low ≈ 988.0250 atol = 0.01
        @test high ≈ 1016.7352 atol = 0.01
    end

    @testset "chapter 6: the standby cascade tracks the pilot and the engage is bumpless (D-554)" begin
        # The probe's standby gaps over [8, 30): 0.0096 on the elevator, and over [5, 30) 0.0255 on
        # the throttle, whose loop ticks at 10 Hz and reads the airspeed's noise through `Kp`. The
        # latch publishes the engage staged at 30 s at its 30.2 s tick, where the switches and every
        # controller read it, and the selected commands jump there by the standby's gap: 0.00126 on
        # the elevator and 0.0106 on the throttle.
        δe_selected, δt_selected = logged_face(hand, "selection", :δe), logged_face(hand, "selection", :δt)
        @test largest_gap(logged_face(hand, "cascade", :δe), δe_selected, hand, 8, 30) <= 0.015
        @test largest_gap(logged_face(hand, "cascade", :δt), δt_selected, hand, 5, 30) <= 0.035
        # The standby outer loops track the measurements of the loops inside them. The probe's gaps
        # over [8, 30): 0.0093 between the altitude loop's command and the measured θ and 0.0227
        # between the attitude loop's and the measured q, at most 0.0093 and 0.0227 over 20
        # alignments of each write 2.5 ms apart.
        θ_meas, q_meas = logged_face(hand, "sensing", :θ_meas), logged_face(hand, "sensing", :q_meas)
        @test largest_gap(logged_signal(hand, "cascade/h_ctl", :u), θ_meas, hand, 8, 30) <= 0.015
        @test largest_gap(logged_signal(hand, "cascade/θ_ctl", :u), q_meas, hand, 8, 30) <= 0.03
        switch = findfirst(identity, logged_face(hand, "selection", :engaged))
        @test logged_times(hand)[switch] == 30.2
        # The switches act at the same tick, where the selected elevator command first leaves the
        # pilot's.
        times = logged_times(hand)
        δe_pilot = series(hand, reads(δe = get_input("", "δe_pilot"))).δe
        handover = findfirst(k -> times[k] > 29.9 && δe_selected[k] != δe_pilot[k], eachindex(times))
        @test times[handover] == 30.2
        # Until the latch publishes, each controller computes exactly what it computes in the same
        # flight with no engage, the same model under the same seeds. A `DiscretePID` publishes `u`
        # from its state before the tick's update, so a controller first shows the engage at its tick
        # after 30.2 s: 30.205 s at 200 Hz, 30.22 s at 50 Hz, 30.3 s at 10 Hz. The window holds the
        # 30.2 s boundary and ends before the pitch-rate loop's next tick, its edge mid-gap between
        # the boundaries at 30.2 s and 30.2025 s.
        unengaged = Simulation(piloted(solution); loop_deployment...)
        init!(unengaged, hand_flown(solution))
        fly_by_hand!(unengaged, solution; until = 30.4, engage = false)
        for loop in ("h_ctl", "θ_ctl", "q_ctl", "V_ctl")
            @test logged_signal(hand, "cascade/$loop", :u)[window(hand, 0, 30.20125)] ==
                  logged_signal(unengaged, "cascade/$loop", :u)[window(unengaged, 0, 30.20125)]
        end
        @test abs(δe_selected[switch] - δe_selected[switch - 1]) <= 0.005
        @test abs(δt_selected[switch] - δt_selected[switch - 1]) <= 0.015
        # The probe's two jumps, which the standby's `Tt` sets: 0.001255 and 0.010587.
        @test abs(δe_selected[switch] - δe_selected[switch - 1]) ≈ 0.001255 atol = 1e-4
        @test abs(δt_selected[switch] - δt_selected[switch - 1]) ≈ 0.010587 atol = 2e-4
        # For scale, the selected elevator command's largest change between two logged boundaries
        # once engaged and steady, over [80, 90): the probe's 0.00471, beside the jump's 0.00126.
        steady = largest_jump(δe_selected, hand, 80, 90)
        @test 0.003 <= steady <= 0.0065
        @test abs(δe_selected[switch] - δe_selected[switch - 1]) < steady
    end

    @testset "chapter 6: once engaged the autopilot recaptures the reference altitude (§13.7)" begin
        # The probe's largest error over [80, 90): 0.049 m.
        @test all(h -> abs(h - 1000) <= 0.12, logged_signal(hand, "plant", :h)[window(hand, 80, 90)])
    end

    @testset "chapter 7: the approach's boundary, computed by `input_passthrough`, hands up the vehicle's five root inputs under their own names (§8.8)" begin
        @test input_wires(approach(solution)) ==
              ("h_ref" => "vehicle/h_ref", "V_ref" => "vehicle/V_ref", "δe_pilot" => "vehicle/δe_pilot",
               "δt_pilot" => "vehicle/δt_pilot", "engage" => "vehicle/engage")
    end

    flight = Simulation(approach(solution); loop_deployment...)
    init!(flight, at("vehicle", hand_flown(solution)))
    fly_by_hand!(flight, solution)
    by_hand_outputs = plant_outputs(flight, "vehicle/plant")
    descent_top = checkpoint(flight)
    n_writes = descend!(flight)

    @testset "chapter 7: the approach flies chapter 6's flight, then descends to a touchdown that stops the run (§2.3, §13.5, D-316)" begin
        @test by_hand_outputs == map(column -> column[1:length(by_hand_outputs.h)], plant_outputs(hand, "plant"))
        record = termination(flight)
        # The probe's touchdown: 726.640 s, 6667 writes of the reference after the cruise.
        @test record.t ≈ 726.6396030513 atol = 1e-3
        @test n_writes == 6667
        @test record.source isa ModelRequestedStop
        @test record.source.path == "stop"
        @test record.source.port === :y
        @test record.source.reason == "touchdown"
        @test abs(state(flight, "vehicle/plant").h) <= 1e-6
        @test modes(flight, "gear").contact === true
        # No flare: the aircraft meets the ground on the glide, the probe's γ = -0.030077 against
        # -1.5 / 50, at the probe's 50.0051 m/s.
        @test state(flight, "vehicle/plant").γ ≈ -0.0301 atol = 1e-3
        @test state(flight, "vehicle/plant").V ≈ 50.0 atol = 0.03
        # The localized event ends the run inside a step, not at its planned end: the probe's
        # stop falls 0.84 of the way through step 290 656.
        @test !isinteger(400 * record.t)
        # The log keeps at most `log_max` boundaries between its two ends, so the 290 657 the flight
        # publishes thin to 65 537.
        @test length(logged_times(flight)) == 65537
        @test logged_times(flight)[end] == record.t
        h_refs = series(flight, reads(h_ref = get_input("", "h_ref"))).h_ref
        # The last staged reference, read back: the probe's -0.04999999989 m, 1000 m less 6667 writes.
        @test h_refs[end] ≈ -0.05 atol = 1e-6
        # The probe's largest tracking error over [160 s, the last second): 0.218 m.
        descending = window(flight, 160, record.t - 1)
        @test maximum(abs, (logged_signal(flight, "vehicle/plant", :h) .- h_refs)[descending]) <= 0.35
    end

    @testset "chapter 8: the whole flight replays bit-identically from its trace, touchdown included (§12.7)" begin
        # The trace opens at the initial checkpoint and holds every staged batch: three by hand and
        # the descent's 6667, from the harness writer over the five root inputs.
        recording = trace(flight)
        @test recording.header.state.t == 0.0
        @test length(recording.batches) == 3 + n_writes
        # The last drain opens step 290 656, the one the touchdown cuts.
        @test recording.last_drain == floor(400 * termination(flight).t) / 400
        @test recording.last_boundary == termination(flight).t
        @test recording.schemas == ["harness" => [:h_ref, :V_ref, :δe_pilot, :δt_pilot, :engage]]
        replayed = Simulation(approach(solution); loop_deployment...)
        replay!(replayed, trace(flight))
        run!(replayed)
        @test termination(replayed).t == termination(flight).t
        @test termination(replayed).source.reason == "touchdown"
        @test logged_times(replayed) == logged_times(flight)
        @test plant_outputs(replayed, "vehicle/plant") == plant_outputs(flight, "vehicle/plant")
        @test logged_face(replayed, "vehicle/selection", :δe) == logged_face(flight, "vehicle/selection", :δe)
    end

    @testset "chapter 8: a checkpoint at the top of the descent flies a second approach (§12.6)" begin
        # The checkpoint is the state at the end of step 24 000, 60 s, ahead of boundary 24 001.
        @test descent_top.state.t == 60.0
        @test descent_top.boundary == 24001
        second = Simulation(approach(solution); loop_deployment...)
        restore!(second, descent_top)
        descend!(second; sink_rate = 2.0)
        record = termination(second)
        # The probe's second touchdown, at 2 m/s: 559.965 s.
        @test record.t ≈ 559.9654076487 atol = 1e-3
        @test record.source.reason == "touchdown"
        @test abs(state(second, "vehicle/plant").h) <= 1e-6
        # Restored and flown at 1.5 m/s again, the first approach's touchdown, to the bit.
        restore!(second, descent_top)
        descend!(second)
        @test termination(second).t == termination(flight).t
    end
end

_test_longitudinal_tracker_design(solution, linearization) = @testset "chapter 9: the tracker's gains, closed loop and wiring are the design's (§13.8, §14.10)" begin
    @testset "chapter 9: `lqr_gains` reads its weights by name, so a tap set in another order gives the same gains in that order, and a name set other than the labels' is refused (§14.10)" begin
        gains = lqr_gains(linearization)
        # The probe's entries: the elevator's gain on θ, the throttle's feedforward on V, and the
        # elevator's integral gain on h.
        @test gains.K_fbk[1, 3] ≈ -1.92266690011287 atol = 1e-6
        @test gains.K_fwd[2, 2] ≈ 0.109202537906548 atol = 1e-6
        @test gains.K_int[1, 1] ≈ -0.0018540891409854 atol = 1e-9
        # The page shows the state feedback whole: the probe's matrix, columns in the order
        # (V, γ, θ, q, h).
        @test Matrix(gains.K_fbk) ≈ [0.0098854181 -1.4266125627 -1.9226669001 -0.4326236927 -0.0181086746
                                     0.1004478200 0.1305915226 -0.0335987217 -0.0021386110 0.0150382503] atol = 1e-6
        aircraft, _ = trimmed_aircraft()
        permuted = linearize(aircraft, taps(x = get_state("", (:h, :q, :θ, :γ, :V)), u = get_input("", (:δt, :δe)),
                                            y = get_output("", (:V, :h))))
        moved = lqr_gains(permuted)
        # The probe's largest difference: 3.2e-14.
        @test Matrix(moved.K_fbk) ≈ Matrix(gains.K_fbk)[[2, 1], [5, 4, 3, 2, 1]] atol = 1e-9
        @test Matrix(moved.K_fwd) ≈ Matrix(gains.K_fwd)[[2, 1], [2, 1]] atol = 1e-9
        @test Matrix(moved.K_int) ≈ Matrix(gains.K_int)[[2, 1], [2, 1]] atol = 1e-9
        @test lqr_gains(linearization; qx = map(e -> 1 / e^2, (h = 20.0, q = 0.5, θ = 0.1, γ = 0.1, V = 5.0))) == gains
        @test_throws ArgumentError lqr_gains(linearization; qx = (V = 1.0, γ = 1.0, θ = 1.0, q = 1.0))
        @test_throws ArgumentError lqr_gains(linearization; qξ = (h = 1.0, V = 1.0, γ = 1.0))
        @test_throws ArgumentError lqr_gains(linearization; r = (δe = 1.0, δT = 1.0))
        # The tracker's packs, its unpack and its limits take the labels, so the permuted
        # linearization gives the same controller. The first inputs leave both commands inside
        # their limits, the throttle above 0.5, and the second saturate both, so a vector or a
        # limit taken by position moves a command. The probe's largest gap: 8.7e-15.
        trim = NamedTuple{linearization.x_labels}(Tuple(linearization.x₀))
        for (ΔV, Δh, saturated) in ((-1.0, -5.0, false), (-3.0, -40.0, true))
            inputs = (V_meas = trim.V + ΔV, γ_meas = trim.γ + 0.01, θ_meas = trim.θ + 0.02, q_meas = 0.03,
                      h_meas = trim.h + Δh, h_ref = trim.h, V_ref = trim.V, δe_track = 0.0, δt_track = 0.0, engaged = true)
            δe, δt = tracker_commands(linearization, inputs)
            @test (δe == -0.5 && δt == 1.0) == saturated
            @test saturated || (-0.5 < δe < 0.5 && 0.5 < δt < 1.0)
            @test all(isapprox.(tracker_commands(permuted, inputs), (δe, δt); atol = 1e-9))
        end
        # Not engaged, the tracker follows the tracking inputs, which the fourth pack carries.
        following = (V_meas = trim.V, γ_meas = trim.γ, θ_meas = trim.θ, q_meas = 0.0, h_meas = trim.h, h_ref = trim.h,
                     V_ref = trim.V, δe_track = 0.1, δt_track = 0.6, engaged = false)
        followed = tracker_commands(linearization, following)
        @test !isapprox(followed[1], followed[2]; atol = 1e-3)
        @test all(isapprox.(tracker_commands(permuted, following), followed; atol = 1e-9))
        # Labels of other names are refused by `lqr_gains`, whose default weights name them.
        renamed = linearize(aircraft, taps(x = (; get_state("", (:V, :γ, :θ, :q))..., alt = get_state("", :h)),
                                           u = get_input("", (:δe, :δt)), y = get_output("", (:h, :V))))
        @test_throws ArgumentError RedstoneExamples.tracker(renamed)
    end

    @testset "chapter 9: the continuous tracker on the aircraft linearizes to the design's closed-loop eigenvalues, with unit DC gain from the references and none to its integral terms (§14.10)" begin
        loop = Simulation(design_loop(linearization); h_max = 1//100)
        init!(loop, combine(set(u = (h_ref = 1000.0, V_ref = 50.0)), at("plant", set(x = (θ = solution.θ,)))))
        closed = linearize(loop, design_taps())
        # The loop rests at the trim: the probe's largest derivative, 4.6e-12.
        @test maximum(abs, closed.ẋ₀) <= 1e-9
        gains = lqr_gains(linearization)
        A_aug = [linearization.A zeros(5, 2); linearization.C zeros(2, 2)]
        B_aug = [linearization.B; linearization.D]
        by_parts = sort(eigvals(A_aug - B_aug * [Matrix(gains.K_fbk) Matrix(gains.K_int)]); by = λ -> (real(λ), imag(λ)))
        λs = sort(eigvals(closed.A); by = λ -> (real(λ), imag(λ)))
        # The probe's largest difference: 1.9e-14.
        @test maximum(abs, λs .- by_parts) <= 1e-9
        # The probe's eigenvalues: -6.7117 ± 3.4808i, -2.9693, -0.2027 ± 0.0946i, -0.1166 ± 0.0882i.
        @test λs[1] ≈ -6.7117 - 3.4808im atol = 1e-3
        @test λs[end] ≈ -0.1166 + 0.0882im atol = 1e-3
        @test λs ≈ [-6.7117 - 3.4808im, -6.7117 + 3.4808im, -2.9693, -0.2027 - 0.0946im, -0.2027 + 0.0946im,
                    -0.1166 - 0.0882im, -0.1166 + 0.0882im] atol = 1e-3
        @test closed.D - closed.C * (closed.A \ closed.B) ≈ [1 0; 0 1] atol = 1e-6
        # The integrators give the unit DC gain whatever the feedforward is. An exact feedforward leaves
        # the integral terms nothing to hold in steady state: the probe's largest gain to them, 3.0e-18,
        # against 0.10 with `K_fwd = M_22`.
        @test closed.x_labels[6:7] == (:q_δe, :q_δt)
        @test maximum(abs, (closed.A \ closed.B)[6:7, :]) <= 1e-9
    end

    @testset "chapter 9: the model rests at the trim under each of the three modes (§14.5)" begin
        for mode in (MANUAL, CASCADE, TRACKER)
            resting = fly_modes(solution, linearization, mode; noise_psd = quiet, h_step = 0.0, t_end = 60.0)
            # The probe's largest drift: none, under any of the three.
            @test all(h -> abs(h - 1000) <= 1e-6, logged_signal(resting, "plant", :h))
            @test all(V -> abs(V - 50) <= 1e-6, logged_signal(resting, "plant", :V))
            @test all(θ -> abs(θ - solution.θ) <= 1e-6, logged_signal(resting, "plant", :θ))
        end
    end

    @testset "chapter 9: the tracking wires take the selected commands straight to both controllers' `NoFeedthrough` input `v` and close no algebraic loop (§5.5, §8.2, §13.8)" begin
        model = flight_modes(solution, linearization)
        @test ("selection/δe" => "tracker/δe_track") in local_wires(model)
        edges = only(filter(startswith("  feedthrough:"), split(sprint(show, MIME"text/plain"(), build(model)), '\n')))
        @test !occursin(r"/v(,|$)", edges)
    end
end

_test_longitudinal_tracker_flights(solution, linearization) = @testset "chapter 9: the tracker flies the step, robustly, and the standby controller tracks (§13.7, D-554)" begin
    by_cascade = fly_modes(solution, linearization, CASCADE)
    by_tracker = fly_modes(solution, linearization, TRACKER)

    @testset "chapter 9: on the 50 m step the tracker holds the airspeed within 1.32 m/s where the cascade strays 3.45 m/s, peaks at 1052.64 m against 1050.06 m and settles within 1 m 31.1 s after the step against 25.4 s (§13.7)" begin
        for flown in (by_cascade, by_tracker)
            @test termination(flown).source isa EndTimeReached
        end
        times = logged_times(by_tracker)
        h, V = logged_signal(by_tracker, "plant", :h), logged_signal(by_tracker, "plant", :V)
        late = times .>= 75
        # The probe's figures: a peak of 1052.642 m, the last boundary off by 1 m at 36.128 s, late
        # errors of 0.0512 m and 0.0077 m/s, an airspeed excursion of 1.3210 m/s against the
        # cascade's 3.4521 m/s.
        @test maximum(h) ≈ 1052.642 atol = 0.003
        @test times[findlast(hs -> abs(hs - 1050) > 1, h)] ≈ 36.128 atol = 0.05
        @test all(hs -> abs(hs - 1050) <= 0.09, h[late])
        @test all(Vs -> abs(Vs - 50) <= 0.01, V[late])
        @test maximum(abs, V .- 50) ≈ 1.3210 atol = 0.02
        @test maximum(abs, logged_signal(by_cascade, "plant", :V) .- 50) ≈ 3.4521 atol = 0.02
        # The cascade's climb on the same model: the probe's peak of 1050.0559 m and its last
        # boundary off by 1 m at 30.415 s, 25.415 s after the step.
        h_cascade = logged_signal(by_cascade, "plant", :h)
        @test maximum(h_cascade) ≈ 1050.0559 atol = 0.005
        @test logged_times(by_cascade)[findlast(hs -> abs(hs - 1050) > 1, h_cascade)] ≈ 30.415 atol = 0.05
    end

    @testset "chapter 9: the tracker's design is robust, so the 50 m step settles with 20 ms of command delay before the actuators, and with the tracker at the INS's multiplier (§6.3, §13.7)" begin
        model = flight_modes(solution, linearization)
        # Four base ticks of delay are 20 ms, and the INS's multiplier puts the tracker at 50 Hz.
        delayed = with_command_delay(model, solution, 4)
        at_ins = tracker_at(model, sensor_multipliers.ins)
        rows = Simulation(delayed; loop_deployment...).model.deployment.schedule.rows
        @test [row.Δt for row in rows if startswith(row.path, "delay_")] == [0.005, 0.005]
        rows = Simulation(at_ins; loop_deployment...).model.deployment.schedule.rows
        @test only(row.Δt for row in rows if row.path == "tracker/lqr") == 0.02
        # The probe's figures, delayed and at the INS's multiplier: the last boundary off by 1 m at
        # 36.050 s and 36.110 s, late altitude errors of 0.0513 m and 0.0489 m, and the elevator's
        # swing behind the actuator over [90, 120) of 0.0125 and 0.0116 rad. Under the weights
        # before the retune, γ and θ at 0.05 rad and q at 0.2 rad/s, both cycle, swinging 0.36 and
        # 0.31 rad.
        for (variant, last_off) in ((delayed, 36.050), (at_ins, 36.110))
            flown = fly_modes(solution, linearization, TRACKER; model = variant)
            times, h = logged_times(flown), logged_signal(flown, "plant", :h)
            δe_actuator = logged_face(flown, "actuators", :δe)[window(flown, 90, 120)]
            @test times[findlast(hs -> abs(hs - 1050) > 1, h)] ≈ last_off atol = 0.05
            @test all(hs -> abs(hs - 1050) <= 0.09, h[times .>= 75])
            @test maximum(δe_actuator) - minimum(δe_actuator) <= 0.02
        end
    end

    @testset "chapter 9: the controller not in command tracks the one that is (D-554)" begin
        # The standby tracker under the cascade: the step moves its own law at once, so its
        # elevator command leaves the selected one by 0.527 rad at 5.01 s, back under 0.1 by
        # 5.05 s. The cascade answers the step at the altitude loop's next tick, 5.1 s, where the
        # selected command leaves the tracker's by 0.181 rad, back under 0.1 by 5.12 s. Over [15, 60)
        # the probe's gaps: 0.0083 on the elevator and 0.0142 on the throttle.
        δe_tracker, δe_selected = logged_face(by_cascade, "tracker", :δe), logged_face(by_cascade, "selection", :δe)
        @test largest_gap(δe_tracker, δe_selected, by_cascade, 5, 5.05) > 0.4
        @test largest_gap(δe_tracker, δe_selected, by_cascade, 5.06, 5.09) < 0.1
        @test largest_gap(δe_tracker, δe_selected, by_cascade, 5.09, 5.12) ≈ 0.181 atol = 0.01
        @test largest_gap(δe_tracker, δe_selected, by_cascade, 5.12, 60) < 0.1
        @test largest_gap(δe_tracker, δe_selected, by_cascade, 15, 60) <= 0.017
        @test largest_gap(logged_face(by_cascade, "tracker", :δt), logged_face(by_cascade, "selection", :δt),
                          by_cascade, 15, 60) <= 0.026
        # The standby cascade under the tracker, over [15, 60): the probe's 0.0082 and 0.0147 for the
        # pitch-rate and airspeed loops, 0.0078 and 0.0277 for the altitude and attitude loops against
        # the measurements they track.
        @test largest_gap(logged_face(by_tracker, "cascade", :δe), logged_face(by_tracker, "selection", :δe),
                          by_tracker, 15, 60) <= 0.016
        @test largest_gap(logged_face(by_tracker, "cascade", :δt), logged_face(by_tracker, "selection", :δt),
                          by_tracker, 15, 60) <= 0.025
        @test largest_gap(logged_signal(by_tracker, "cascade/h_ctl", :u), logged_face(by_tracker, "sensing", :θ_meas),
                          by_tracker, 15, 60) <= 0.012
        @test largest_gap(logged_signal(by_tracker, "cascade/θ_ctl", :u), logged_face(by_tracker, "sensing", :q_meas),
                          by_tracker, 15, 60) <= 0.04
    end
end

_test_longitudinal_tour(solution, linearization) = @testset "chapter 9: the modes hand over along the tour, and the phase bodies allocate nothing (§9.8, §11.3)" begin
    tour = fly_tour(solution, linearization)

    @testset "chapter 9: each mode staged lands at the latch's next tick but one, and the selects hand over to the command it names there (§11.3)" begin
        times = logged_times(tour)
        latched = logged_signal(tour, "selection/latch", "")
        changes = [(times[k], latched[k]) for k in 2:length(times) if latched[k] != latched[k - 1]]
        @test changes == [(30.2, CASCADE), (65.2, TRACKER), (120.2, CASCADE), (150.2, TRACKER), (180.2, MANUAL)]
        selected = logged_face(tour, "selection", :δe)
        δe_pilot = series(tour, reads(δe = get_input("", "δe_pilot"))).δe
        @test selected[window(tour, 0, 30.2)] == δe_pilot[window(tour, 0, 30.2)]
        @test selected[window(tour, 30.2, 65.2)] == logged_face(tour, "cascade", :δe)[window(tour, 30.2, 65.2)]
        @test selected[window(tour, 65.2, 120.2)] == logged_face(tour, "tracker", :δe)[window(tour, 65.2, 120.2)]
        @test selected[window(tour, 180.2, 190)] == δe_pilot[window(tour, 180.2, 190)]
    end

    @testset "chapter 9: the handovers between the controllers are bumpless, in steady flight and mid-climb (D-554)" begin
        times = logged_times(tour)
        jump(column, t) = (k = findfirst(==(t), times); abs(column[k] - column[k - 1]))
        δe_selected, δt_selected = logged_face(tour, "selection", :δe), logged_face(tour, "selection", :δt)
        # The probe's jumps of the selected elevator and throttle commands: 4.34e-3 and 1.85e-2 to the
        # tracker mid-climb at 65.2 s, 5.03e-3 and 8.16e-3 to the cascade at 120.2 s, 5.80e-3 and
        # 8.35e-3 to the tracker at 150.2 s.
        @test jump(δe_selected, 65.2) ≈ 4.341e-3 atol = 5e-4
        @test jump(δt_selected, 65.2) ≈ 1.852e-2 atol = 2e-3
        @test jump(δe_selected, 120.2) ≈ 5.028e-3 atol = 5e-4
        @test jump(δe_selected, 150.2) ≈ 5.796e-3 atol = 5e-4
        @test jump(δt_selected, 120.2) ≈ 8.160e-3 atol = 1e-3
        @test jump(δt_selected, 150.2) ≈ 8.353e-3 atol = 1e-3
        # The engage at 30.2 s is chapter 6's, and the hand-back to the pilot at 180.2 s jumps to
        # the pilot's commands at the trim: the probe's 1.255e-3 and 1.059e-2, 1.87e-3 and 4.19e-3.
        @test jump(δe_selected, 30.2) ≈ 1.255e-3 atol = 1e-4
        @test jump(δt_selected, 30.2) ≈ 1.059e-2 atol = 2e-4
        @test jump(δe_selected, 180.2) ≈ 1.871e-3 atol = 5e-4
        @test jump(δt_selected, 180.2) ≈ 4.193e-3 atol = 1e-3
        for t in (65.2, 120.2, 150.2)
            @test jump(δe_selected, t) < 0.01
            @test jump(δt_selected, t) < 0.03
        end
        # For scale, the selected elevator's largest change between two logged boundaries under the
        # tracker in steady flight, over [115, 120): the probe's 1.04e-2.
        @test jump(δe_selected, 150.2) < largest_jump(δe_selected, tour, 115, 120)
        # Behind the actuator the elevator changes by at most 2.5e-4 rad between two logged
        # boundaries over the 0.1 s after each handover, the probe's figure at 150.2 s.
        δe_actuator = logged_face(tour, "actuators", :δe)
        for t in (65.2, 120.2, 150.2)
            @test largest_jump(δe_actuator, tour, t - 0.001, t + 0.1) <= 4.0e-4
        end
    end

    @testset "chapter 9: in steady flight the tracker's elevator command moves by up to 0.010 rad between logged boundaries against the cascade's 0.0050, and 0.00044 rad against 0.00027 behind the actuator (§7.3)" begin
        # The tracker's state feedback reads every sensor at the IMU's rate. The probe's largest
        # changes over [115, 120) under the tracker and over [145, 150) under the cascade: 1.036e-2
        # and 4.952e-3 at the selected command, 4.36e-4 and 2.69e-4 at the actuator's output.
        δe_selected, δe_actuator = logged_face(tour, "selection", :δe), logged_face(tour, "actuators", :δe)
        @test largest_jump(δe_selected, tour, 115, 120) ≈ 1.035e-2 atol = 1e-3
        @test largest_jump(δe_selected, tour, 145, 150) ≈ 4.952e-3 atol = 3e-4
        @test largest_jump(δe_actuator, tour, 115, 120) ≈ 4.36e-4 atol = 1e-4
        @test largest_jump(δe_actuator, tour, 145, 150) ≈ 2.69e-4 atol = 3e-5
    end

    @testset "the approach's phase bodies allocate nothing (§9.8)" begin
        bodies = phase_bodies(Simulation(approach(solution); loop_deployment...))
        # A phase body writes its stores and returns nothing, so `@allocated`
        # reads it true: it has no unused result for the compiler to delete.
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            @test @allocated(body()) == 0
            @test @allocated(body(1)) == 0
        end
    end

    @testset "chapter 9: the model's phase bodies allocate nothing (§9.8)" begin
        bodies = phase_bodies(Simulation(flight_modes(solution, linearization); loop_deployment...))
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            @test @allocated(body()) == 0
            @test @allocated(body(1)) == 0
        end
    end
end

@testset "Longitudinal" begin
    sim, report = trimmed_aircraft()
    solution = report.solution
    linearization = linearize(sim, longitudinal_taps())

    _test_longitudinal_plant(sim, report, solution, linearization)
    _test_longitudinal_pitch_hold(solution, linearization)
    _test_longitudinal_autopilot(solution, linearization)
    _test_longitudinal_approach(solution)
    _test_longitudinal_tracker_design(solution, linearization)
    _test_longitudinal_tracker_flights(solution, linearization)
    _test_longitudinal_tour(solution, linearization)
end
