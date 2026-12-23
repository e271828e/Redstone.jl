# compile.jl <scenario>: a fresh process, one paced run at 1 kHz with no warm-up. Which frames compile, and how late they make the loop.
include(joinpath(@__DIR__, "common.jl"))
import Redstone: StopFlag, STOP_REQUESTED, NO_STOP, stop_reason
const N = 400_000
const ST = zeros(N); const SW = zeros(UInt64, N); const SC = zeros(UInt64, N); const SN = Ref(0)
struct Stamp <: AbstractComponent end
x_init(::Stamp) = (q = 0.0,); y_types(::Stamp) = (q = Float64,); y_state(::Stamp, (; x)) = (q = x.q,)
function x_deriv(::Stamp, (; x, t))
    if t isa Float64 && SN[] < N
        i = (SN[] += 1); ST[i] = t; SW[i] = time_ns(); SC[i] = Base.cumulative_compile_time_ns()[1]
    end
    (q = 1.0,)
end
struct Late <: AbstractComponent; at::Float64; end          # x' = 1 until `at`, rough past it
x_init(::Late) = (q = 0.0,); y_types(::Late) = (q = Float64,); y_state(::Late, (; x)) = (q = x.q,)
x_deriv(l::Late, (; x, t)) = (q = t < l.at ? 1.0 : 1e4 * sin(2e5 * t),)
struct Stopper <: AbstractComponent; at::Float64; end
x_init(::Stopper) = (q = 0.0,); m_init(::Stopper) = (f = NO_STOP,); y_types(::Stopper) = (stop = StopFlag,)
y_state(::Stopper, (; m)) = (stop = m.f,); x_deriv(::Stopper, _) = (q = 1.0,); stop_reason(::Stopper) = "time"
state_events(s::Stopper) = (go = StateEvent((c, (; x)) -> x.q >= c.at, (_, _) -> (m = (f = STOP_REQUESTED,),)),)
struct Delay{C} <: AbstractComponent; c::C; at::Float64; end  # Zeno and Flip, quiet until `at`
x_init(::Delay) = (q = 0.0,); m_init(::Delay) = (n = 0, on = false); y_types(::Delay) = (q = Float64,)
y_state(::Delay, (; x)) = (q = x.q,); x_deriv(::Delay, _) = (q = 1.0,)
state_events(::Delay{Zeno}) = (z = StateEvent((d, (; x, m)) -> x.q - (m.n == 0 ? d.at : 1e-5), (_, (; x, m)) -> (x = (q = 0.0,), m = (n = m.n + 1, on = false))),)
state_events(::Delay{Flip}) = (a = StateEvent((d, (; x, m)) -> x.q > d.at && !m.on, (_, (; m)) -> (m = (n = m.n + 1, on = true),)),
                               b = StateEvent((_, (; m)) -> m.on, (_, (; m)) -> (m = (n = m.n, on = false),)))
struct Vec <: AbstractComponent end
x_init(::Vec) = (q = SVector(0.0, 0.0, 0.0),); u_types(::Vec) = (v = SVector{3,Float64},); y_types(::Vec) = (q = SVector{3,Float64},)
y_state(::Vec, (; x)) = (q = x.q,); x_deriv(::Vec, (; u)) = (q = u.v,)

withstamp(comps; kw...) = Group(merge(comps, (; stamp = Stamp())); kw...)
tanks_s(n) = withstamp(many(:c, [Tank() for _ in 1:n]); input_wires = Tuple("a$i" => "c$i/u" for i in 1:n))
afterwards(at, g) = Dev(function (d, h)                      # a device that first acts at `at`
    while running(h)
        s = wait_next_snapshot(h); running(h) || break
        s === nothing && continue
        s.t >= at && (g(h, s); d.n += 1)
    end
end)
names(n) = ntuple(i -> "a$i", Val(n))
sc = ARGS[1]
kw = (;); cond = set(); ikw = (;); rkw = (;); tend = 0.6; devs = (); beside = nothing
sg(ps...; at = 0.3) = afterwards(at, (h, s) -> stage!(h, map(p -> p => s.t, ps)...))
base_loops() = (m = loops(4); m)
root = withstamp((; o = Osc(1.0), a = Rot(2.0)))
if sc == "first"
elseif sc == "first_ticks"; root = withstamp((; o = Osc(1.0), d = Ctl{1}(0.5), e = Ctl{2}(0.5)); local_wires = ("o/r" => "d/r", "o/r" => "e/r"), sample_times = (d = Absolute(1//1000), e = Absolute(1//4)))
elseif sc == "first_32"; root = withstamp(many(:c, [i % 2 == 0 ? Osc(i / 10) : Rot(i / 10) for i in 1:40]))
elseif sc == "event"; root = withstamp((; s = Saw{Bool}(3.0)))
elseif sc == "localized"; root = withstamp((; s = Saw{Float64}(3.0)))
elseif sc == "event_ticks"; root = withstamp((; s = Saw{Float64}(3.0), o = Osc(1.0), d = Ctl{1}(0.5)); local_wires = ("o/r" => "d/r",), sample_times = (d = Absolute(1//100),))
elseif sc == "events20"; root = withstamp(many(:s, [Saw{Bool}(3.0 + i / 100) for i in 1:20]))
elseif sc == "lateticks"; root = withstamp((; o = Osc(1.0), d = Ctl{1}(0.5), e = Ctl{2}(0.5)); local_wires = ("o/r" => "d/r", "o/r" => "e/r"), sample_times = (d = Absolute(1//100), e = Absolute(1//2, 3//10)))
elseif sc in ("stage1", "stage2dev"); root = tanks_s(2); cond = zeros_u(2)
    devs = sc == "stage1" ? ((sg("a1"), ("a1",)),) : ((sg("a1"; at = 0.2), ("a1",)), (sg("a2"; at = 0.4), ("a2",)))
elseif sc == "stage4"; root = tanks_s(4); cond = zeros_u(4); devs = ((sg("a1", "a2", "a3", "a4"), names(4)),)
elseif sc == "stage40"; root = tanks_s(40); cond = zeros_u(40); devs = ((afterwards(0.3, (h, s) -> (nm = names(40); stage!(h, ntuple(i -> nm[i] => s.t, Val(40))...))), names(40)),)
elseif sc == "stage300"; root = tanks_s(300); cond = zeros_u(300); tend = 4.0; devs = ((afterwards(0.3, (h, s) -> (nm = names(300); stage!(h, ntuple(i -> nm[i] => s.t, Val(300))...))), names(300)),)
elseif sc == "stagevec"; root = withstamp((; v = Vec(), c = Tank()); input_wires = ("a" => "v/v", "b" => "c/u")); cond = set(u = (a = SVector(0.0, 0.0, 0.0), b = 0.0))
    devs = ((afterwards(0.3, (h, s) -> stage!(h, "a" => SVector(s.t, s.t, s.t), "b" => s.t)), ("a", "b")),)
elseif sc == "harness_stage"; root = tanks_s(2); cond = zeros_u(2); beside = sim -> (sleep(0.3); stage!(sim, "a1" => 1.0))
elseif sc == "thin"; root = withstamp((; o = Osc(1.0))); ikw = (; log_max = 200)
elseif sc == "logpage"; root = withstamp((; many(:w, [Wide{64}() for _ in 1:160])...)); ikw = (; log_max = Inf); tend = 1.2
elseif sc == "tracepage"; root = tanks_s(40); cond = zeros_u(40); tend = 3.0; devs = ((afterwards(0.0, (h, s) -> (nm = names(40); stage!(h, ntuple(i -> nm[i] => s.t, Val(40))...))), names(40)),)
elseif sc == "latest_dev"; devs = ((Dev((d, h) -> (sleep(0.3); while running(h); latest(h); d.n += 1; sleep(0.005); end)), ()),)
elseif sc == "monitor"; beside = sim -> (sleep(0.3); s = latest(sim); signal(s, "o", :r); gather(s, reads(q = get_output("o", "r[1]"))))
elseif sc == "gather_dev"; devs = ((afterwards(0.3, (h, s) -> gather(h, s)), Read((; q = get_output("o", "r[1]")))),)
elseif sc == "reject"; root = withstamp((; l = Late(0.3))); kw = (; algorithm = BS3(), h_min = 1//10^7)
elseif sc == "floor"; root = withstamp((; l = Late(0.3))); kw = (; algorithm = BS3(reltol = 1e-10, abstol = 1e-12), h_min = 1//10^4)
elseif sc == "chatter"; root = withstamp((; z = Delay(Zeno(), 0.3)))
elseif sc == "firing"; root = withstamp((; z = Delay(Flip(), 0.3)))
elseif sc == "report"; devs = ((afterwards(0.3, (h, s) -> report!(h, MalformedDatum("x"))), ()),)
elseif sc == "mismatch"; root = tanks_s(2); cond = zeros_u(2); devs = ((afterwards(0.3, (h, s) -> stage!(h, "a1" => 1, "a2" => 2.0)), ("a1",)),)
elseif sc == "crash"; devs = ((afterwards(0.3, (h, s) -> error("boom")), ()),)
elseif sc == "pause"; beside = sim -> (sleep(0.3); pause!(sim); sleep(0.05); resume!(sim))
elseif sc == "pace"; beside = sim -> (sleep(0.2); pace!(sim, 2.0); sleep(0.1); pace!(sim, 1.0))
elseif sc == "compiling_event"; root = withstamp((; s = Saw{Bool}(2.0)))     # the first firing at 0.5 s while another task compiles
    beside = sim -> (sleep(0.15 + 0.3); for n in 41:44; Base.invokelatest(@eval(() -> (nm = ntuple(i -> i => 1.0i, Val($n)); sum(map(last, nm)) + length(string(NamedTuple{ntuple(i -> Symbol(:z, i), Val($n))}(map(last, nm))))))); end)
elseif sc == "stop"; beside = sim -> (sleep(0.3); stop!(sim))
elseif sc == "modelstop"; root = withstamp((; s = Stopper(0.3)))
elseif sc == "redefine"; beside = sim -> (sleep(0.45); @eval begin struct Fresh <: AbstractComponent end; Redstone.y_state(::Fresh, _) = (q = 1.0,); Redstone.x_deriv(::Fresh, _) = (q = 1.0,); Base.hash(::Fresh) = UInt(1); end; Base.invokelatest(() -> build(Group((; f = Tank()); input_wires = ("a" => "f/u",)))))
elseif sc == "replay"; root = tanks_s(4); cond = zeros_u(4)
else error(sc) end
sim = Simulation(root; Δt_frame = DT, (sc in ("first_ticks", "lateticks", "event_ticks") ? (; Δt_base = DT) : (;))..., kw...)
for (d, faces) in devs; attach!(sim, d, faces isa Tuple ? Claim(faces) : faces); end
Base.cumulative_compile_timing(true)
if sc == "replay"
    twin = Simulation(root; Δt_frame = DT); init!(twin, cond); for k in 1:600; k % 3 == 0 && stage!(twin, "a1" => k + 0.5, "a3" => 1.0); step!(twin); end
    rec = trace(twin); SN[] = 0
    t0 = time_ns(); replay!(sim, rec; pace = 1)
else
    t0 = time_ns(); init!(sim, cond; ikw...); t_init = time_ns() - t0
    task = beside === nothing ? nothing : Threads.@spawn beside(sim)
    run!(sim; pace = 1, t_end = tend, rkw...)
    task === nothing || wait(task)
end
p = latest(sim).status.pacer
frames = latest(sim).frame
st = zeros(UInt64, frames); c = zeros(UInt64, frames)
for i in 1:SN[]
    x = ST[i] * 1000; r = round(x)
    abs(x - r) < 1e-6 && continue
    k = floor(Int, x) + 1
    k <= frames && st[k] == 0 && (st[k] = SW[i]; c[k] = SC[i])
end
@printf("%-5s %-14s frames %4d peak_debt %8.2f ms reanchors %d forgiven %8.2f ms |", TREE, sc, frames, p.peak_debt * 1e3, p.reanchors, p.forgiven * 1e3)
hits = 0; anchor = Int(st[1]) - 0
for k in 2:frames
    (st[k] == 0 || st[k-1] == 0) && continue
    gap = (Int(st[k]) - Int(st[k-1])) / 1e6; comp = (Int(c[k]) - Int(c[k-1])) / 1e6
    if (comp > 0.05 || gap > 1.6)
        global hits += 1
        hits <= 7 && @printf(" f%d: gap %.2f comp %.2f;", k - 1, gap, comp)
    end
end
println(hits > 7 ? " ... $hits" : "")
