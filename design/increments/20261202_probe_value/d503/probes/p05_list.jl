# One mutant per pin of D-503 and the two wordings. Each runs the routed files
# that pin it: test_build.jl and test_diagnostics.jl, whole.
const B = (:test_build, :test_diagnostics)
const D = "src/declare.jl"

run_mutant("X00 control, no edit", D, "first(instances(E))", "first(instances(E))", B)

# The name's default is taken (RQuat, Attitude, Banded{1}, Pegged{1}).
run_mutant("X01 name's branch removed", D,
    "    if unparameterized !== P && hasmethod(unparameterized, Tuple{})",
    "    if false", B)
# The type's own `P()` wins where both exist.
run_mutant("X02 name consulted first", D,
    "    hasmethod(P, Tuple{}) && return _call_default(P, P)\n    unparameterized = P.name.wrapper\n",
    "    unparameterized = P.name.wrapper\n    if unparameterized !== P && hasmethod(unparameterized, Tuple{})\n        first_value = _call_default(unparameterized, P)\n        first_value isa P && return first_value\n    end\n    hasmethod(P, Tuple{}) && return _call_default(P, P)\n", B)
# The value is kept only where it is of the declared type.
run_mutant("X03 name's value kept whatever its type", D,
    "        value isa P && return value",
    "        return value", B)
# Another type is no miss: no `:wrong_type`.
run_mutant("X04 name's other type a :wrong_type miss", D,
    "        value isa P && return value",
    "        value isa P || throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))\n        return value", B)
# A throw out of the name's method is framed, not passed over to the fields.
run_mutant("X05 name's throw falls to the fields", D,
    "        value = _call_default(unparameterized, P)",
    "        value = try _call_default(unparameterized, P) catch; nothing end", B)
# The frame records the name called.
run_mutant("X06 called not recorded", D,
    "called = callee === P ? nothing : callee,",
    "called = nothing,", B)
# The chain's carriers pass the name's catch.
run_mutant("X07 name's catch frames the carrier", D,
    "        value = _call_default(unparameterized, P)",
    "        value = try unparameterized() catch err; _passes_frame(err) && rethrow(); throw(DiagnosticError(UserCodeFraming(fn = \"x\", inner = P, cause = err))) end", B)
# The face's refill in `cell_layout` and the path's in `at_component` keep `called`.
run_mutant("X08 cell_layout drops called", "src/build.jl",
    "                                                      called = framing.called,\n", "", B)
run_mutant("X09 at_component drops called", D,
    "                                                  called = framing.called,\n", "", B)
# The rendering of the name's frame.
run_mutant("X10 name's frame spelled as P()", "src/diagnostics.jl",
    "    callee = d.called === nothing ? \"`\$(d.inner)()`\" :",
    "    callee = true ? \"`\$(d.inner)()`\" :", B)
# The lift's first wording: the rebuild, not the cell type's constructor.
run_mutant("X11 lift names the constructor", "src/diagnostics.jl",
    "return where_ran * \"rebuilding `\$(d.inner)` from the probe value `\$(d.inputs)` at \" *\n               \"the activation's scalar threw",
    "return where_ran * \"the constructor of `\$(d.inner)` threw while the build lifted the probe value `\$(d.inputs)` at \" *\n               \"the activation's scalar", B)
# The lift's second wording: the two remedies.
run_mutant("X12 lift names no remedy", "src/diagnostics.jl",
    " — give the type and its parts constructors \" *\n               \"that take any scalar, or mark the consuming entry `Pinned` to keep the \" *\n               \"input at `Float64` (§8.2, §9.3, §13.2)\"",
    " (§8.2, §9.3, §13.2)\"", B)
