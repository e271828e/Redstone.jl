using Redstone
const R = Redstone

nt(names, values) = NamedTuple{Symbol.(names)}(values)

# A primitive with a dotted port, a spaced state field, and a port holding an odd field.
struct OddNames <: R.AbstractComponent end
R.x_init(::OddNames) = nt(("q r", "w"), (0.5, 1.0))
R.y_types(::OddNames) = nt(("a.b", "ok", "inner"), (Float64, Float64, typeof(nt(("x.y", "z"), (1.0, 2.0)))))
R.y_state(::OddNames, (; x)) = nt(("a.b", "ok", "inner"), (x.w, x.w, nt(("x.y", "z"), (x.w, x.w))))
R.x_deriv(::OddNames, (; x)) = nt(("q r", "w"), (-x[1], -x.w))

# A bare state.
struct BareState <: R.AbstractComponent end
R.x_init(::BareState) = 0.5
R.y_types(::BareState) = (q = Float64,)
R.y_state(::BareState, (; x)) = (q = x,)
R.x_deriv(::BareState, (; x)) = -x

function attempt(label, build, selector)
    try
        R._compile_reads(R.reads(r = selector), build)
        println("  ok       ", label)
    catch err
        d = first(R.diagnostics(err))
        println("  REFUSED  ", label, "  reason=", d.reason,
                hasproperty(d, :step) ? "  step=$(repr(d.step))" : "",
                hasproperty(d, :field) ? "  field=$(repr(d.field))" : "")
    end
end

function build_of(label, model)
    try
        sim = R.Simulation(model; Δt_frame = 1//10)
        println(label, ": builds")
        sim.model.deployment.build
    catch err
        println(label, ": BUILD REFUSED")
        showerror(stdout, err); println()
        nothing
    end
end

b = build_of("primitive with port `a.b`, state `q r`, port field `x.y`", R.Group((; c = OddNames()); output_wires = ("c/a.b" => "a.b",)))
if b !== nothing
    attempt("get_output(c, \"a.b\")", b, R.get_output("c", "a.b"))
    attempt("get_output(c, :var\"a.b\")", b, R.get_output("c", Symbol("a.b")))
    attempt("get_output(c, \"ok\")", b, R.get_output("c", "ok"))
    attempt("get_output_face(\"a.b\") at the root", b, R.get_output_face("a.b"))
    attempt("get_output(c, \"inner.x.y\")", b, R.get_output("c", "inner.x.y"))
    attempt("get_output(c, \"inner.z\")", b, R.get_output("c", "inner.z"))
    attempt("get_state(c, \"q r\")", b, R.get_state("c", "q r"))
    attempt("get_state(c, :var\"q r\")", b, R.get_state("c", Symbol("q r")))
    attempt("get_state(c, \"w\")", b, R.get_state("c", "w"))
end

b = build_of("faces `.th`, `[1]` and `th`", R.Group((; c = BareState());
        output_wires = ("c/q" => ".th", "c/q" => "[1]", "c/q" => "th")))
if b !== nothing
    attempt("get_output_face(\".th\")", b, R.get_output_face(".th"))
    attempt("get_output_face(:var\".th\")", b, R.get_output_face(Symbol(".th")))
    attempt("get_output_face(\"[1]\")", b, R.get_output_face("[1]"))
    attempt("get_output_face(\"th\")", b, R.get_output_face("th"))
end

b = build_of("bare state", R.Group((; c = BareState())))
if b !== nothing
    attempt("get_state(c, \"\")", b, R.get_state("c", ""))
    attempt("get_state(c, \"x\")", b, R.get_state("c", "x"))
end

println("isidentifier:")
for s in ("x", "θ", "x!", "end", "true", "false", "@x", "1x", "a b", "x.y", "", "_", "x′", "a₊b")
    println("  ", repr(s), " → ", Base.isidentifier(s))
end
