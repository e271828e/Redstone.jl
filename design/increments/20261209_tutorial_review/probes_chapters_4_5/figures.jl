# The figures the examples' testset, the companion's sections 4 and 5 and the pages quote for the
# loops of chapters 5 to 9, under the pitch-rate gains given. From the repository's root:
#   julia --startup-file=no --project=docs <this file> <Kp> <Ki>
# The examples' source is read as text, its pitch-rate gains replaced, and evaluated as a module, so
# that the same probe reads the old gains and the new. The testset's own helpers fly the scenarios.
using Test, LinearAlgebra, Printf
using Statistics: std, cor
using Redstone
import Redstone: Build, ProbeDual, Simulation, build, init!, run!, step!, stage!, trim!, linearize, state, modes,
    series, reads, get_output, get_input, get_state, taps, termination, lifecycle, phase_bodies, set, at, combine,
    override, checkpoint, restore!, replay!, trace, local_wires, input_wires, output_wires, diagnostics,
    DiagnosticError, TapResolution, AlgebraicCycle, EndTimeReached, ModelRequestedStop, Group

const Kp, Ki = ARGS[1], ARGS[2]
const ROOT = pwd()
const SRC = joinpath(ROOT, "examples/src")
# The package's source with `subs` applied, as a module of the given name.
function variant(name, subs...)
    text = read(joinpath(SRC, "longitudinal.jl"), String)
    for (from, to) in (r"q_ctl = pid\(Kp = [\d.]+, Ki = [\d.]+" => "q_ctl = pid(Kp = $Kp, Ki = $Ki", subs...)
        occursin(from, text) || error("no match for $from")
        text = replace(text, from => to)
    end
    head = read(joinpath(SRC, "RedstoneExamples.jl"), String)
    body = replace(head, r"include\(\"longitudinal.jl\"\)" => text, r"module RedstoneExamples" => "module $name")
    Core.eval(Main, Meta.parseall(body).args[end])
end
variant("RedstoneExamples")
include(joinpath(ROOT, "examples/test/utils.jl"))
let lines = readlines(joinpath(ROOT, "examples/test/test_longitudinal.jl"))
    top = join(lines[1:findfirst(startswith("# The testset is split"), lines) - 1], '\n')
    include_string(Main, replace(top, "import RedstoneExamples:" => "import .RedstoneExamples:"))
end

p(label, xs...) = println(rpad(label, 46), join((x isa AbstractFloat ? @sprintf("%.7g", x) : string(x) for x in xs), "  "))
const sim, report = trimmed_aircraft()
const solution = report.solution
const linearization = linearize(sim, longitudinal_taps())
last_off(t, h) = t[findlast(hs -> abs(hs - 1050) > 1, h)]
function climb_figures(flown; t_step = 0.0)
    t, h, V = logged_times(flown), logged_signal(flown, "plant", :h), logged_signal(flown, "plant", :V)
    late = t .>= 75
    iV = argmax(abs.(V .- 50))
    (peak = maximum(h), last_off = last_off(t, h), after_step = last_off(t, h) - t_step, V_exc = abs(V[iV] - 50), at = t[iV],
     late_h = maximum(abs, h[late] .- 1050), late_V = maximum(abs, V[late] .- 50))
end
println("gains ", Kp, " ", Ki)

println("== chapter 5")
resting = fly_autopilot(solution; h_step = 0.0, noise_psd = quiet, t_end = 60.0)
p("rest drift h V θ", maximum(abs, logged_signal(resting, "plant", :h) .- 1000), maximum(abs, logged_signal(resting, "plant", :V) .- 50),
  maximum(abs, logged_signal(resting, "plant", :θ) .- solution.θ))
const climb = fly_autopilot(solution)
foreach(((k, v),) -> p("climb " * string(k), v), pairs(climb_figures(climb)))
let t = logged_times(climb), h = logged_signal(climb, "plant", :h)
    p("climb backslide below the running peak, t<30", maximum((accumulate(max, h) .- h)[t .< 30]))
    for (c, lim) in (("h_ctl", "saturated"), ("θ_ctl", "saturated"), ("q_ctl", "saturated"), ("V_ctl", "saturated"))
        p("climb $c samples limited (s)", count(x -> Int(x) != 0, logged_signal(climb, "cascade/$c", :saturated)) / 400)
    end
    cmd, lim = logged_face(climb, "cascade", :δe), logged_signal(climb, "actuators/δe_limiter", :y)
    k = findall(ti -> ti >= 75 && on_grid(ti, 200), t)
    p("largest tick change of δe cmd after 75 s", maximum(abs, diff(cmd[k])))
    p("limiter clips after 75 s (ticks, of)", count(i -> abs(cmd[i] - lim[i]) > 1e-12, k), length(k))
    p("largest |δe cmd| over the climb", maximum(abs, cmd))
    for (face, port, rate) in ((:q_meas, :q, 200), (:θ_meas, :θ, 50), (:γ_meas, :γ, 50), (:h_meas, :h, 10), (:V_meas, :V, 10))
        p("noise std $face", std((logged_face(climb, "sensing", face) .- logged_signal(climb, "plant", port))[on_grid.(t, rate)]))
    end
    ticks = findall(on_grid.(t, 10))[2:end]
    noise = logged_signal(climb, "sensing/air_data/h_meas", "")[ticks] .- h[ticks]
    p("rms noise h_meas", sqrt(sum(abs2, noise) / length(noise)))
end

println("== chapter 6")
const hand = Simulation(piloted(solution); loop_deployment...)
init!(hand, hand_flown(solution))
fly_by_hand!(hand, solution)
run!(hand; t_end = 90.0)
let δe = logged_face(hand, "selection", :δe), δt = logged_face(hand, "selection", :δt), t = logged_times(hand)
    p("h by hand", extrema(logged_signal(hand, "plant", :h)[window(hand, 0, 30)])...)
    p("standby δe [8,30), δt [5,30)", largest_gap(logged_face(hand, "cascade", :δe), δe, hand, 8, 30),
      largest_gap(logged_face(hand, "cascade", :δt), δt, hand, 5, 30))
    θ_meas, q_meas = logged_face(hand, "sensing", :θ_meas), logged_face(hand, "sensing", :q_meas)
    p("outer gaps h_ctl-θ, θ_ctl-q [8,30)", largest_gap(logged_signal(hand, "cascade/h_ctl", :u), θ_meas, hand, 8, 30),
      largest_gap(logged_signal(hand, "cascade/θ_ctl", :u), q_meas, hand, 8, 30))
    k = findfirst(identity, logged_face(hand, "selection", :engaged))
    act = logged_face(hand, "actuators", :δe)
    p("engage t, jump δe, δt", t[k], δe[k] - δe[k - 1], δt[k] - δt[k - 1])
    p("actuator change after the engage", act[k + 1] - act[k])
    p("largest change of selected δe [80,90)", largest_jump(δe, hand, 80, 90))
    p("recapture error [80,90)", maximum(abs, logged_signal(hand, "plant", :h)[window(hand, 80, 90)] .- 1000))
    gaps = Vector{NTuple{3, Float64}}(undef, 19)
    for offset in 1:19      # the writes' alignment, 2.5 ms apart
        s = Simulation(piloted(solution); loop_deployment...)
        init!(s, hand_flown(solution))
        o = offset // 400
        step!(s; t_until = 5 + o); stage!(s, "δe_pilot" => solution.δe - 0.02)
        step!(s; t_until = 7 + o); stage!(s, "δe_pilot" => solution.δe)
        step!(s; t_until = 30)
        gaps[offset] = (largest_gap(logged_face(s, "cascade", :δe), logged_face(s, "selection", :δe), s, 8, 30),
                        largest_gap(logged_signal(s, "cascade/h_ctl", :u), logged_face(s, "sensing", :θ_meas), s, 8, 30),
                        largest_gap(logged_signal(s, "cascade/θ_ctl", :u), logged_face(s, "sensing", :q_meas), s, 8, 30))
    end
    p("largest over 19 more alignments, δe h θ", (maximum(g -> g[i], gaps) for i in 1:3)...)
end

println("== chapters 7 and 8")
const flight = Simulation(approach(solution); loop_deployment...)
init!(flight, at("vehicle", hand_flown(solution)))
fly_by_hand!(flight, solution)
const descent_top = checkpoint(flight)
const n_writes = descend!(flight)
let r = termination(flight), h_refs = series(flight, reads(h_ref = get_input("", "h_ref"))).h_ref
    d = window(flight, 160, r.t - 1)
    V = logged_signal(flight, "vehicle/plant", :V)[d]
    p("touchdown t, writes, last ref", r.t, n_writes, h_refs[end])
    @printf("touchdown to the digit: %.10f, within its step %.3f of step %d\n", r.t, 400r.t - floor(400r.t), floor(Int, 400r.t) + 1)
    p("γ, V, h at the stop", state(flight, "vehicle/plant").γ, state(flight, "vehicle/plant").V, state(flight, "vehicle/plant").h)
    p("logged boundaries", length(logged_times(flight)))
    p("tracking error [160, end-1)", maximum(abs, (logged_signal(flight, "vehicle/plant", :h) .- h_refs)[d]))
    p("V range [160, end-1)", extrema(V)...)
    after60 = window(flight, 60, r.t)
    for c in ("h_ctl", "θ_ctl", "q_ctl", "V_ctl")
        p("descent $c limited samples", count(x -> Int(x) != 0, logged_signal(flight, "vehicle/cascade/$c", :saturated)[after60]))
    end
end
let s = Simulation(approach(solution); loop_deployment...)
    restore!(s, descent_top)
    descend!(s; sink_rate = 2.0)
    @printf("second touchdown: %.10f, %.3f s before the first\n", termination(s).t, termination(flight).t - termination(s).t)
end

println("== chapter 9")
for mode in (MANUAL, CASCADE, TRACKER)
    r = fly_modes(solution, linearization, mode; noise_psd = quiet, h_step = 0.0, t_end = 60.0)
    p("rest drift h under $mode", maximum(abs, logged_signal(r, "plant", :h) .- 1000))
end
const by_cascade = fly_modes(solution, linearization, CASCADE)
const by_tracker = fly_modes(solution, linearization, TRACKER)
p("climb under the cascade", climb_figures(by_cascade; t_step = 5.0))
p("climb under the tracker", climb_figures(by_tracker; t_step = 5.0))
let t = logged_times(by_cascade), te = logged_face(by_cascade, "tracker", :δe), se = logged_face(by_cascade, "selection", :δe)
    gap = abs.(te .- se)
    after = findall(>=(5.0), t)
    k = after[argmax(gap[after])]
    p("standby tracker peak, t, back under 0.1 at", gap[k], t[k], t[findfirst(i -> t[i] > t[k] && gap[i] < 0.1, eachindex(t))])
    p("largest gap [5,5.05) [5.06,60)", largest_gap(te, se, by_cascade, 5, 5.05), largest_gap(te, se, by_cascade, 5.06, 60))
    p("standby tracker δe [5.5,60) [15,60)", largest_gap(te, se, by_cascade, 5.5, 60), largest_gap(te, se, by_cascade, 15, 60))
    tt, st = logged_face(by_cascade, "tracker", :δt), logged_face(by_cascade, "selection", :δt)
    p("standby tracker δt [15,60)", largest_gap(tt, st, by_cascade, 15, 60))
end
p("standby cascade δe, δt [15,60)", largest_gap(logged_face(by_tracker, "cascade", :δe), logged_face(by_tracker, "selection", :δe), by_tracker, 15, 60),
  largest_gap(logged_face(by_tracker, "cascade", :δt), logged_face(by_tracker, "selection", :δt), by_tracker, 15, 60))
p("standby outer loops [15,60)", largest_gap(logged_signal(by_tracker, "cascade/h_ctl", :u), logged_face(by_tracker, "sensing", :θ_meas), by_tracker, 15, 60),
  largest_gap(logged_signal(by_tracker, "cascade/θ_ctl", :u), logged_face(by_tracker, "sensing", :q_meas), by_tracker, 15, 60))

function jumps(label, s, t_after)
    t, m = logged_times(s), logged_signal(s, "selection/latch", "")
    k = findfirst(i -> i > 1 && t[i] > t_after && m[i] != m[i - 1], eachindex(t))
    e, d, act = logged_face(s, "selection", :δe), logged_face(s, "selection", :δt), logged_face(s, "actuators", :δe)
    p(label, t[k], abs(e[k] - e[k - 1]), abs(d[k] - d[k - 1]), largest_jump(act, s, t[k] - 0.001, t[k] + 0.1))
end
function fly_to(mode, writes, t_end)
    s = Simulation(flight_modes(solution, linearization); loop_deployment...)
    init!(s, override(manual(solution), set(u = (mode = mode,))))
    for (t, w) in writes; step!(s; t_until = t); stage!(s, w); end
    run!(s; t_end)
    s
end
println("handovers: t, δe jump, δt jump, actuator's largest change over 0.1 s")
up = 5 => "h_ref" => 1050.0
jumps("to tracker, 60 s, steady", fly_to(CASCADE, (60 => "mode" => TRACKER,), 61), 59)
jumps("to cascade, 60 s, steady", fly_to(TRACKER, (60 => "mode" => CASCADE,), 61), 59)
jumps("to tracker, 10 s, climb", fly_to(CASCADE, (up, 10 => "mode" => TRACKER), 11), 9)
jumps("to cascade, 10 s, climb", fly_to(TRACKER, (up, 10 => "mode" => CASCADE), 11), 9)
jumps("to tracker, 7 s, pull-up", fly_to(CASCADE, (up, 7 => "mode" => TRACKER), 8), 6)
jumps("to cascade, 7 s, pull-up", fly_to(TRACKER, (up, 7 => "mode" => CASCADE), 8), 6)
const tour = fly_tour(solution, linearization)
for t in (30.1, 65.1, 120.1, 150.1, 180.1); jumps("tour", tour, t); end
let t = logged_times(tour), e = logged_face(tour, "selection", :δe), act = logged_face(tour, "actuators", :δe)
    i(x) = findfirst(==(x), t)
    p("δe cmd 65.2 to 65.3", e[i(65.3)] - e[i(65.2)])
    p("steady change cmd, tracker, cascade", largest_jump(e, tour, 115, 120), largest_jump(e, tour, 145, 150))
    p("steady change actuator, tracker, cascade", largest_jump(act, tour, 115, 120), largest_jump(act, tour, 145, 150))
    h = logged_signal(tour, "plant", :h)
    p("largest |h - ref| after 65 s, 30-60 s", maximum(abs, h[t .> 90] .- 1050), maximum(abs, h[(t .> 50) .& (t .< 60)] .- 1000))
end

println("== variants")
θ_cut = "θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.5, u_max = 0.5" => "θ_ctl = pid(Kp = 2.0, Ki = 0.5, u_min = -0.05, u_max = 0.05"
no_hold = ", saturation = AsPort())" => ")"
no_hold_wires = r"\"θ_ctl/saturated\" => \"h_ctl/saturation\", \"q_ctl/saturated\" => \"θ_ctl/saturation\",\s*" => ""
m(imu, ins, air) = "(imu = 1, ins = 4, air_data = 20)" => "(imu = $imu, ins = $ins, air_data = $air)"
# The sensors' own multipliers, apart from the controllers'.
sensors(x) = "map(Relative, sensor_multipliers))" => "map(Relative, $x))"
variant("Cut", θ_cut)
variant("CutSlow", θ_cut, m(4, 4, 4), sensors("(imu = 4, ins = 4, air_data = 20)"))
variant("CutFree", θ_cut, no_hold, no_hold_wires)
variant("AirFast", sensors("(imu = 1, ins = 4, air_data = 4)"))
variant("AirAndLoopsFast", m(1, 4, 4))
function fly_variant(M, noise)
    s = Simulation(Base.invokelatest(M.autopilot, solution; noise_psd = noise); loop_deployment...)
    init!(s, override(cruise(solution), set(u = (h_ref = 1050.0,))))
    run!(s; t_end = 120.0)
    s
end
for (label, M) in (("limited ±0.05, three rates", Cut), ("limited, loops 50 Hz, air data 10 Hz", CutSlow), ("limited, no hold", CutFree))
    on(s) = count(u -> abs(u) >= 0.05 - 1e-12, logged_signal(s, "cascade/θ_ctl", :u)) / 400
    p(label * " (noise, quiet)", on(fly_variant(M, sensor_noise_psd)), on(fly_variant(M, quiet)))
end
for (label, M) in (("air data 50 Hz, loops 10 Hz", AirFast), ("air data and loops 50 Hz", AirAndLoopsFast))
    f = climb_figures(fly_variant(M, sensor_noise_psd))
    p(label, f.late_h, f.late_V, f.peak)
end
