using Redstone
const R = Redstone

struct Unit <: R.AbstractComponent end
R.x_init(::Unit) = 0.5
R.u_types(::Unit) = (e = Float64,)
R.y_types(::Unit) = (q = Float64,)
R.y_state(::Unit, (; x)) = (q = x,)
R.x_deriv(::Unit, (; x, u)) = u.e - x

# A user assembly whose tuple container is name-transparent: children `1`, `2`.
struct Bank{U<:Tuple} <: R.AbstractComponent
    units::U
end
R.transparent_container(::Bank) = :units
R.local_wires(::Bank) = ()
R.input_wires(b::Bank) = (R.input_passthrough(b, "1")..., R.input_passthrough(b, "2")...)
R.output_wires(b::Bank) = (R.output_passthrough(b, "1")..., R.output_passthrough(b, "2")...)

# The same container, not transparent: children `units/1`, `units/2`.
struct NamedBank{U<:Tuple} <: R.AbstractComponent
    units::U
end
R.local_wires(::NamedBank) = ()
R.input_wires(b::NamedBank) = (R.input_passthrough(b, "units/1")..., R.input_passthrough(b, "units/2")...)
R.output_wires(b::NamedBank) = (R.output_passthrough(b, "units/1")..., R.output_passthrough(b, "units/2")...)

function report(label, model)
    try
        b = R.build(model)
        s = b.structure
        println(label, ": builds")
        println("  paths        ", [c.path for c in s.components])
        println("  root inputs  ", s.root_inputs)
        b
    catch err
        println(label, ": BUILD REFUSED — ", first(split(sprint(showerror, err), '\n')))
        nothing
    end
end

function attempt(label, build, selector)
    try
        R._compile_reads(R.reads(r = selector), build); println("  ok       ", label)
    catch err
        d = first(R.diagnostics(err)); println("  REFUSED  ", label, "  reason=", d.reason)
    end
end

b = report("transparent tuple container", Bank((Unit(), Unit())))
b === nothing || attempt("get_state(\"1\")", b, R.get_state("1"))
b = report("named tuple container", NamedBank((Unit(), Unit())))
b === nothing || attempt("get_state(\"units/1\")", b, R.get_state("units/1"))

for key in ("a b", "a/b", "1", "a.b", "")
    g = R.Group(NamedTuple{(Symbol(key),)}((Unit(),)); input_wires = g -> R.input_passthrough(g, key))
    b = report("Group child keyed $(repr(key))", g)
    b === nothing || attempt("get_state($(repr(key)))", b, R.get_state(key))
end
