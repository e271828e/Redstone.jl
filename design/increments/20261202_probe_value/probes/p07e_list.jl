const B = (:build_port_type_refusals,)
const D = (:diagnostics_kind_set,)
run_mutant("M00 control, no edit", "src/declare.jl", "first(instances(E))", "first(instances(E))", (B..., D...))
run_mutant("M09 no type check", "src/declare.jl",
    "value isa P || throw(ProbeValueMiss(", "true || throw(ProbeValueMiss(", B)
run_mutant("M11 refusal raw", "src/declare.jl",
    "throw(ProbeValueMiss(:refused, P, err, nothing))", "rethrow()", B)
run_mutant("M15 inner not carried", "src/build.jl",
    "reason = err.reason, inner = err.inner,", "reason = err.reason, inner = declared,", B)
run_mutant("M16 cause not carried", "src/build.jl",
    "cause = err.cause, observed = err.observed))", "observed = err.observed))", B)
run_mutant("M17 observed not carried", "src/build.jl",
    "cause = err.cause, observed = err.observed))", "cause = err.cause))", B)
run_mutant("M30 carrier framed by outer synthesize", "src/declare.jl",
    "        probe_value(P)\n    catch err\n        _passes_chain(err) && rethrow()",
    "        probe_value(P)\n    catch err\n        _passes_frame(err) && rethrow()", B)
run_mutant("M31 carrier framed by P() catch", "src/declare.jl",
    "        P()\n    catch err\n        _passes_chain(err) && rethrow()",
    "        P()\n    catch err\n        _passes_frame(err) && rethrow()", B)
