#!/usr/bin/env python3
# Apply one reviewer mutant to <root>/src: rv_mutant.py <root> <name>
import sys
root, which = sys.argv[1], sys.argv[2]

def sub(rel, old, new, count=1):
    p = f"{root}/src/{rel}"
    s = open(p).read()
    assert s.count(old) == count, (which, rel, s.count(old))
    open(p, "w").write(s.replace(old, new))

if which == "M1":    # a trial runs the flow too, overwriting ẋbuf
    sub("frame.jl", """    exec.clock.t = t_seg + θ * h′
    exec.bodies.sweep_1(); exec.bodies.sweep_2()
""", """    exec.clock.t = t_seg + θ * h′
    evaluate!(exec)
""")
elif which == "M2":  # no arrival evaluation: ẋbuf is the last stage's
    sub("frame.jl", """        _phase!(cursor, :arrival)        # never a stage: `evaluate!` counts within the phase
        evaluate!(model)
""", """        _phase!(cursor, :arrival)        # never a stage: `evaluate!` counts within the phase
""")
elif which == "M3":  # dense! ignores ẋ₁ and uses ẋ₀
    sub("stepper.jl", "w_ẋ₁ * ẋ₁[i]", "w_ẋ₁ * ẋ₀[i]")
elif which == "M4":  # a service's scratch binds the deployment's stepper
    sub("model.jl", "_materialize(model.deployment, T, model.exec.chunk_size, nothing)",
        "_materialize(model.deployment, T, model.exec.chunk_size, model.deployment.algorithm)")
elif which == "M5":  # the Model's restore drops the stepper's
    sub("model.jl", "        restore_stepper!(model.stepper, model_state.stepper)\n", "")
elif which == "M7":  # a rejection puts back the trial, not the start
    sub("model.jl", "copyto!(exec.xbuf, first(start_point(model.stepper)))",
        "copyto!(exec.xbuf, end_point(model.stepper))")
elif which == "M8":  # the epoch-caused fall-through keeps xₙ
    sub("frame.jl", """            # epoch-caused only: fall through to the step's end
            copyto!(exec.xbuf, end_point(model.stepper))
""", """            # epoch-caused only: fall through to the step's end
""")
elif which == "M9":  # the degenerate θ★ ≥ 1 end keeps the last trial's state
    sub("frame.jl", """            # `t_to`, or one whose clock rounds onto the end.
            copyto!(exec.xbuf, end_point(model.stepper))
""", """            # `t_to`, or one whose clock rounds onto the end.
""")
elif which == "M10": # the arrival state is not copied back before the arrival evaluation
    sub("frame.jl", """        # It stays in `ẋbuf` through the trials, since only the flow writes it.
        copyto!(exec.xbuf, end_point(model.stepper))
""", """        # It stays in `ẋbuf` through the trials, since only the flow writes it.
""")
elif which == "M6":  # the stepper's restore follows settled!, inside the stretch
    sub("model.jl", """        restore_stepper!(model.stepper, model_state.stepper)
        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
""", """        settled!(hooks)               # the restored boundary's snapshot (§11.2, §12.6)
        restore_stepper!(model.stepper, model_state.stepper)
""")
elif which == "M11": # only init!'s frozen-cell scratch binds a stepper
    sub("model.jl", """    nominal = _scratch(model, Float64)
    nominal_exec = nominal.exec
    nominal_exec.xbuf .= _drop_partials.(exec.xbuf)""", """    nominal = _materialize(model.deployment, Float64, model.exec.chunk_size, model.deployment.algorithm)
    nominal_exec = nominal.exec
    nominal_exec.xbuf .= _drop_partials.(exec.xbuf)""")
elif which == "M12": # the frame loop reads start_point after the attempt (an equivalence check)
    sub("frame.jl", """    (x₀, _) = start_point(model.stepper)       # the seam's retained pair (§10.2):
    h′ = h                                     # x₀ = x(t_seg) after each attempt
    while true
        t_seg = exec.clock.t
        h_accepted = integrate_step!(model, h′, t_limit, k, fresh)
""", """    h′ = h
    while true
        t_seg = exec.clock.t
        h_accepted = integrate_step!(model, h′, t_limit, k, fresh)
        (x₀, _) = start_point(model.stepper)
""")
elif which == "EARLY": # the validation reads a start_point taken before the first attempt
    sub("frame.jl", """    h′ = h
    while true
        t_seg = exec.clock.t
        h_accepted = integrate_step!(model, h′, t_limit, k, fresh)
""", """    (x₀, _) = start_point(model.stepper)
    h′ = h
    while true
        t_seg = exec.clock.t
        h_accepted = integrate_step!(model, h′, t_limit, k, fresh)
""")
    sub("frame.jl", "        copyto!(exec.xbuf, first(start_point(model.stepper)))\n        exec.clock.t = t_seg\n",
        "        copyto!(exec.xbuf, x₀)\n        exec.clock.t = t_seg\n")
elif which == "M14": # the arrival evaluation reads the validation's table (marked fresh)
    sub("frame.jl", """        _phase!(cursor, :arrival)        # never a stage: `evaluate!` counts within the phase
        evaluate!(model)
""", """        _phase!(cursor, :arrival)        # never a stage: `evaluate!` counts within the phase
        model.fresh = true
        evaluate!(model)
""")
else:
    raise SystemExit("unknown mutant " + which)
print("applied", which)
