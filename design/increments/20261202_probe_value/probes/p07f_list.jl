const B = (:build_port_type_refusals,)
run_mutant("M00 control, no edit", "src/declare.jl", "first(instances(E))", "first(instances(E))", B)
run_mutant("M31 carrier framed by P() catch", "src/declare.jl",
    "        P()\n    catch err\n        _passes_chain(err) && rethrow()",
    "        P()\n    catch err\n        _passes_frame(err) && rethrow()", B)
run_mutant("M32 carrier rewrapped by _refusing", "src/declare.jl",
    "        call()\n    catch err\n        _passes_chain(err) && rethrow()",
    "        call()\n    catch err\n        _passes_frame(err) && rethrow()", B)
