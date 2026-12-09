# What each fixture of the Dual sweep declares, one TSV row per covered fixture.
# Run from the worktree's root under the gate's flags:
#   julia ... --project=test ../dual_sweep_probes/shapes.jl OUT.tsv
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using .RedstoneTests: Redstone
const R = Redstone
suite = RedstoneTests

kids(comp) = try R.children("", comp) catch; [] end
is_assembly(comp) = !isempty(kids(comp))

shape(v) = v === nothing ? "-" :
           v isa NamedTuple ? (isempty(v) ? "(;)" : "(" * join(("$k::$(nameof(typeof(x)))" for (k, x) in pairs(v)), ",") * ")") :
           "bare::" * string(nameof(typeof(v)))
tshape(v) = v isa NamedTuple ? (isempty(v) ? "(;)" : "(" * join(("$k::$(tname(x))" for (k, x) in pairs(v)), ",") * ")") :
            "bare::" * tname(v)
function tname(@nospecialize(t))
    t isa Type || return string(t)
    t isa DataType || return string(t)
    n = string(nameof(t))
    isempty(t.parameters) ? n : n * "{" * join((tname(p) for p in t.parameters), ",") * "}"
end
stage(fn, comp) = R.has_stage(fn, comp) ? string(nameof(fn)) : ""
safe(f) = try f() catch err "ERR:" * string(nameof(typeof(err))) end

out = ARGS[1]
open(out, "w") do io
    println(io, join(("name", "kind", "tier", "x", "s", "m", "ws", "u", "y", "stages",
                      "sample_times", "state_events", "stop_reason", "pinned", "nofeedthrough"), '\t'))
    for name in sort(names(suite; all = true))
        isdefined(suite, name) || continue
        T = getfield(suite, name)
        T isa DataType && isconcretetype(T) && T <: R.AbstractComponent &&
            parentmodule(T) === suite && nameof(T) === name || continue
        comp = try T() catch err; err isa MethodError || rethrow(); continue end
        name === :InterruptInside && continue
        nominal = try R.build(comp); true catch; false end
        nominal || continue
        if is_assembly(comp)
            println(io, join((name, "assembly", "", "", "", "", "", "", "", "", "", "", "", "", ""), '\t'))
            continue
        end
        x = safe(() -> R.x_init(comp)); s = safe(() -> R.s_init(comp)); m = safe(() -> R.m_init(comp))
        tier = x !== nothing ? "C" : s !== nothing ? "D" : "?"
        u = safe(() -> R.u_types(comp)); y = safe(() -> R.y_types(comp))
        ustr = u isa String ? u : tshape(u); ystr = y isa String ? y : tshape(y)
        ws = R._declares_workspace(comp) ? "ws" : ""
        stages = join(filter(!isempty, [stage(f, comp) for f in (R.y_state, R.y_feedthrough, R.x_deriv, R.s_update, R.x_projection)]), ",")
        st = safe(() -> R.sample_times(comp)); se = safe(() -> R.state_events(comp)); sr = safe(() -> R.stop_reason(comp))
        stn = st isa NamedTuple ? join(keys(st), ",") : string(st)
        sen = se isa NamedTuple ? join(keys(se), ",") : string(se)
        pinned = occursin("Pinned", ustr * ystr) ? "pinned" : ""
        nofeed = occursin("NoFeedthrough", ustr) ? "nofeed" : ""
        println(io, join((name, "leaf", tier, x isa String ? x : shape(x), s isa String ? s : shape(s),
                          m isa String ? m : shape(m), ws, ustr, ystr, stages, stn, sen,
                          sr isa String ? (isempty(sr) ? "" : "stop") : "", pinned, nofeed), '\t'))
    end
end
println("wrote ", out)
