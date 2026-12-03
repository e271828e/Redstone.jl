# Round 2: the mutants whose needles changed with the rulings, and the new ones.
# Each runs test_build and test_diagnostics whole. The two that remove the
# vararg filter overflow the stack and are run in their own processes from
# p07_overflow_*.jl; red is read off the exit.
const B = (:test_build, :test_diagnostics)
const D = "src/declare.jl"

run_mutant("X00 control, no edit", D, "first(instances(E))", "first(instances(E))", B)
run_mutant("X01 name's branch removed", D,
    "    if unparameterized !== P && _states_default(unparameterized)",
    "    if false", B)
run_mutant("X02 name consulted first", D,
    "    _states_default(P) && return _call_default(P, P)\n    unparameterized = P.name.wrapper\n",
    "    unparameterized = P.name.wrapper\n    if unparameterized !== P && _states_default(unparameterized)\n        first_value = _call_default(unparameterized, P)\n        first_value isa P && return first_value\n    end\n    _states_default(P) && return _call_default(P, P)\n", B)
run_mutant("X03 name's value kept whatever its type", D,
    "        value isa P && return value",
    "        return value", B)
run_mutant("X04 name's other type a :wrong_type miss", D,
    "        value isa P && return value",
    "        value isa P || throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))\n        return value", B)
run_mutant("X05 name's throw falls to the fields", D,
    "        value = _call_default(unparameterized, P)",
    "        value = try _call_default(unparameterized, P) catch; nothing end", B)
run_mutant("X07 name's catch frames the carrier", D,
    "        value = _call_default(unparameterized, P)",
    "        value = try unparameterized() catch err; _passes_frame(err) && rethrow(); throw(DiagnosticError(UserCodeFraming(fn = \"x\", inner = P, cause = err))) end", B)
# The filter refuses a keyword method too (too strict).
run_mutant("Y3 filter refuses keyword methods", D,
    "!which(callee, Tuple{}).isva",
    "!which(callee, Tuple{}).isva && isempty(Base.kwarg_decl(which(callee, Tuple{})))", B)
# Seam 1's one sentence, reverted to the type's spelling.
run_mutant("Y4 frame spells `P()` again", "src/diagnostics.jl",
    "    where_ran * \"a zero-argument method of `\$(d.fn)` threw while \" * during * \" for \" *\n    \"`\$(d.inner)`; a method",
    "    where_ran * \"`\$(d.inner)()` threw while \" * during * \" for \" *\n    \"`\$(d.inner)`; a method", B)
# The throwing `P()`'s remedy, pinned by a raiser that is no vararg method.
run_mutant("Y5 frame names no remedy", "src/diagnostics.jl",
    "\"`\$(d.inner)`; a method `probe_value(::Type{\$(d.inner)})` can state its probe value \" *\n    \"instead (§9.3, §13.2)\"",
    "\"`\$(d.inner)` (§9.3, §13.2)\"", B)
