# Probe of chapters 7 and 8: GroundContact, approach, the descent, the log, replay and checkpoint.
import Redstone: Simulation, trim!, set, at, init!, step!, stage!, run!, lifecycle
import RedstoneExamples: Longitudinal, level_flight, piloted, hand_flown, sensor_noise_psd

solution = trim!(Simulation(Longitudinal(); Δt_frame = 1//100), level_flight(); baseline = set()).solution

import Redstone: AbstractComponent, StateEvent, x_init, m_init, u_types, y_types, y_state, state_events

struct GroundContact <: AbstractComponent
    h_ground::Float64
end
GroundContact(; h_ground = 0.0) = GroundContact(h_ground)

x_init(::GroundContact) = nothing
m_init(::GroundContact) = (contact = false,)
u_types(::GroundContact) = (h = Float64,)
y_types(::GroundContact) = (contact = Bool,)
y_state(::GroundContact, (; m)) = (contact = m.contact,)
contact_guard(gear::GroundContact, (; u)) = gear.h_ground - u.h
contact_handler(::GroundContact, _) = (m = (contact = true,),)
state_events(::GroundContact) = (touchdown = StateEvent(contact_guard, contact_handler),)

import Redstone: Group, input_passthrough, input_wires
import Redstone.Library: StopRequest

approach(solution; noise_psd = sensor_noise_psd) =
    Group((; vehicle = piloted(solution; noise_psd), gear = GroundContact(), stop = StopRequest(reason = "touchdown"));
          input_wires = g -> input_passthrough(g, "vehicle"; prefix = ""),
          local_wires = ("vehicle/h" => "gear/h", "gear/contact" => "stop/u"))

println("---- input_wires(approach(solution))")
show(stdout, MIME"text/plain"(), input_wires(approach(solution))); println()

t0 = time()
flight = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
init!(flight, at("vehicle", hand_flown(solution)))
step!(flight; t_plus = 5)
stage!(flight, "δe_pilot" => solution.δe - 0.02)
step!(flight; t_plus = 2)
stage!(flight, "δe_pilot" => solution.δe)
step!(flight; t_plus = 23)
stage!(flight, "engage" => true)
step!(flight; t_plus = 30)
println("to 60 s: ", time() - t0)
show(stdout, MIME"text/plain"(), flight); println()

import Redstone: checkpoint
descent_top = checkpoint(flight)
println("---- show checkpoint"); show(stdout, MIME"text/plain"(), descent_top); println()

t0 = time()
h_ref = 1000.0
while lifecycle(flight) !== :stopped
    global h_ref -= 0.15
    stage!(flight, "h_ref" => h_ref)
    step!(flight; t_plus = 1//10)
end
println("descent wall: ", time() - t0)
show(stdout, MIME"text/plain"(), flight); println()

import Redstone: termination, state, modes, series, reads, get_output, get_input_face
println("---- termination"); show(stdout, MIME"text/plain"(), termination(flight)); println()
@show termination(flight).t
@show state(flight, "vehicle/plant").h
@show modes(flight, "gear")
@show h_ref
s = series(flight, reads(h = get_output("vehicle/plant", :h), h_ref = get_input_face("h_ref")))
@show length(s.t) s.t[end-3:end] s.h[end-3:end]
@show diff(s.t)[[1, 100, 24000, 30000, end-5]]
@show termination(flight).t * 400

import Redstone: trace, replay!, restore!
println("---- trace"); show(stdout, MIME"text/plain"(), trace(flight)); println()
t0 = time()
replayed = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
replay!(replayed, trace(flight))
println("replay wall: ", time() - t0)
show(stdout, MIME"text/plain"(), replayed); println()
r = series(replayed, reads(h = get_output("vehicle/plant", :h), h_ref = get_input_face("h_ref")))
@show termination(replayed).t == termination(flight).t  r.t == s.t  r.h == s.h

t0 = time()
second = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
restore!(second, descent_top)
h_ref = 1000.0
while lifecycle(second) !== :stopped
    global h_ref -= 0.2
    stage!(second, "h_ref" => h_ref)
    step!(second; t_plus = 1//10)
end
println("second wall: ", time() - t0)
@show termination(second).t

# restore onto piloted
println("---- restore onto piloted")
other = Simulation(piloted(solution); Δt_frame = 1//400, Δt_base = 1//200)
try
    restore!(other, descent_top)
catch err
    msg = sprint(showerror, err); println(msg); println("length ", length(msg))
end
# memory of log_max = Inf
println("---- log_max = Inf")
GC.gc(); m0 = Base.gc_live_bytes()
full = Simulation(approach(solution); Δt_frame = 1//400, Δt_base = 1//200)
replay!(full, trace(flight); log_max = Inf)
GC.gc(); println("live MB delta: ", (Base.gc_live_bytes() - m0) / 1e6)
show(stdout, MIME"text/plain"(), full); println()
