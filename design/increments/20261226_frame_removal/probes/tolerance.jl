# What the localization width buys under `BS3`, and what an adaptive run does with no `h_max`.
# One long frame stands for no frame, so the width in seconds is `localization_tol·Δt_frame`.
# From the repo's root: julia --project=test <this file>
include("models.jl")

const TRIALS = Ref(0)
Redstone.eval(quote
    function dense!(stepper::RKStepper, x̂, ẋ₁, θ::Float64, h′)
        $TRIALS[] += 1
        invoke(dense!, Tuple{AbstractStepper,Any,Any,Float64,Any}, stepper, x̂, ẋ₁, θ, h′)
    end
end)

const BIG = 1000
# The oscillator's upward crossings of 0.5: the clocks at which the event's count rises.
function crossings(; width, reltol, abstol, stop = 20.0)
    TRIALS[] = 0
    _, l = fly(osc, m -> modes(m, "c").count; stop, algorithm = BS3(; reltol, abstol), h_min = 1//10^8,
               Δt_frame = BIG, h_max = 1, localization_tol = width / BIG)
    [l[i][1] for i in 2:length(l) if l[i][2] > l[i-1][2]], TRIALS[]
end
reference, _ = crossings(; width = 1e-12, reltol = 1e-9, abstol = 1e-12)
println("first crossing, reference: ", reference[1])
println("== default BS3: width in seconds, error of the first two crossings, trials per event")
for width in (1e-3, 1e-4, 1e-5, 1e-6, 1e-7, 1e-8, 1e-9)
    found, trials = crossings(; width, reltol = 1e-3, abstol = 1e-6)
    println("width ", width, "  errors ", round.(found[1:2] .- reference[1:2]; sigdigits = 4),
            "  trials ", round(trials / length(found); digits = 1))
end

struct Ramp <: AbstractComponent end
x_init(::Ramp) = (q = 0.0,)
y_types(::Ramp) = (q = Float64,)
y_state(::Ramp, (; x)) = (q = x.q,)
x_deriv(::Ramp, _) = (q = 1.0,)
struct Decay <: AbstractComponent end
x_init(::Decay) = (q = 1.0,)
y_types(::Decay) = (q = Float64,)
y_state(::Decay, (; x)) = (q = x.q,)
x_deriv(::Decay, (; x)) = (q = -x.q,)
println("== no `h_max`, an end at 60 s: where the run ends (the frame of 1e6 s caps it here)")
for (name, make) in (("constant slope", Ramp), ("decay to rest", Decay), ("oscillator", osc))
    _, l = fly(make, m -> 0; stop = 60.0, algorithm = BS3(), h_min = 1//10^5, Δt_frame = 10^6)
    ts = first.(l)
    println(rpad(name, 16), " ends at ", ts[end], " s after ", length(ts) - 1, " steps, first step ", ts[2])
end
