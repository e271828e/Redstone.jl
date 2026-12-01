# B7: the modes seam. A mode combination the component never reaches with its state: `Latched`
# sets `saturated` only once `q ≥ 1`, and its arm under `saturated` takes `sqrt(q - 1)`. At the
# probe point `q = 0`, so that arm, evaluated there, throws. Under the inputs-only alternative
# the mode stays at its probe value and the member is traced once.
#   cd ../classifier_selector && julia --startup-file=no --project=test ../classifier_selector_probes/b7_modes.jl
include(joinpath(pwd(), "test/repl.jl"))

struct Latched <: AbstractComponent end
x_init(::Latched) = (q = 0.0,)
m_init(::Latched) = (saturated = false,)
u_types(::Latched) = (a = Float64, b = Float64)
y_types(::Latched) = (y = Float64,)
y_direct(::Latched, (; x, m, u)) = (y = m.saturated ? sqrt(x.q - 1.0) * u.a : u.b,)
x_deriv(::Latched, (; u)) = (q = u.b,)

function refusal(model)
    try
        build(model); nothing
    catch err
        err isa DiagnosticError || rethrow()
        only(diagnostics(err))
    end
end
for through in (:a, :b)
    d = refusal(Group((; p = Latched(), g = Gain(1.0));
        local_wires = ("p/y" => "g/e", "g/out" => "p/$through"),
        input_wires = (through === :a ? "b" : "a") => "p/$(through === :a ? :b : :a)"))
    println(rpad("Latched, loop through $through", 30), "$(d.classification), dead $(d.dead), traced $(d.traced)")
end
