# older_trees.jl: the calls that the trees compared may spell in two ways. Any tree may be the old one.
import Redstone: StateEvent, Model, Simulation, run!

# The trees before D-566 read the policy off the guard's return type and take no keyword.
state_event(guard, handler; localized) =
    hasfield(StateEvent, :localized) ? StateEvent(guard, handler; localized) : StateEvent(guard, handler)

# The older trees advance by frames of `Δt_frame`, and a frame of one step stands for a step here.
const BY_FRAMES = isdefined(Redstone, :frame!)
step_length(h) = BY_FRAMES ? (Δt_frame = h,) : (h_max = h,)
step_model!(m, n) = BY_FRAMES ? foreach(k -> Redstone.frame!(m, k), 1:n) : foreach(_ -> Redstone.step!(m), 1:n)

# With a lead the loop runs ahead of its schedule, which the earliest stamp could then not set. The trees that take
# no `lead` wait at every frame.
const EVERY_STEP = :lead in Base.kwarg_decl(only(methods(run!, (Simulation,)))) ? (; lead = 0) : (;)
