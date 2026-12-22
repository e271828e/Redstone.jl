# Checks on the prototype: `julia --project=<tree>/test checks.jl <tree>`, where
# `<tree>` is a copy at `2fb080ef` with the prototype's patch applied.
include(joinpath(abspath(only(ARGS)), "test", "RedstoneTests.jl"))
@eval RedstoneTests begin
struct Tank2 <: AbstractComponent; level::Float64; end
x_init(c::Tank2) = c.level; y_types(::Tank2) = Float64; y_state(::Tank2, (; x)) = x
x_deriv(::Tank2, (; x)) = 1.0 - 2sqrt(x)
struct Edge <: AbstractComponent; end      # throws once the state has moved
x_init(::Edge) = 1.0; y_types(::Edge) = Float64; y_state(::Edge, (; x)) = x
x_deriv(::Edge, (; x)) = x == 1.0 ? -1.0 : error("moved")
lengths(m) = [(a[2], a[3]) for a in m.stepper.attempts]
function extra()
    m = Model(Group((; e = Edge())); Δt_frame = 1, h_min = 1//1000, algorithm = Watched()); init!(m)
    err = failure(() -> frame!(m, 1)); println("PROBE THROW: ", first(split(sprint(showerror, err), '\n')))
    for (name, c, frame, tol) in (("tank", Tank2(1.0), 100, BS3()), ("kepler", Kepler(), 2, BS3(reltol = 1e-6, abstol = 1e-9)))
        m = Model(Group((; c)); Δt_frame = frame, h_min = 1//2^40, algorithm = Watched(tol)); init!(m)
        frame!(m, 1); l = lengths(m); println(name, ": first ", l[1], " attempts ", length(l), " rejected ", count(x -> !x[2], l))
    end
    alg = BS3(reltol = 1e-6, abstol = 1e-9)
    s = Simulation(Group((; c = Kepler())); Δt_frame = 2, h_min = 1//2^40, algorithm = Watched(alg)); init!(s)
    c = checkpoint(s); println("carried before the first step: ", checkpoint_stepper(s.model.stepper))
    step!(s); a = copy(s.model.stepper.attempts); xa = copy(s.model.exec.xbuf); empty!(s.model.stepper.attempts)
    restore!(s, c); step!(s); println("restored run identical: ", isequal(a, s.model.stepper.attempts) && xa == s.model.exec.xbuf)
    for T in (Float64, LinearizeDual)
        m = Model(Group((; c = Kepler())), T; Δt_frame = 2, h_min = 1//2^40, algorithm = alg); init!(m)
        go(m) = (reset_stepper!(m.stepper); propose!(m.stepper, m, 2.0))
        go(m); x = copy(m.exec.xbuf); t = m.exec.clock.t; p = go(m); al(m) = @allocated go(m); al(m)
        println(T === Float64 ? "Float64" : "Dual", ": estimate ", p, " bytes ", al(m), " state and clock put back ", x == m.exec.xbuf && t == m.exec.clock.t)
    end
end
end
RedstoneTests.extra()
