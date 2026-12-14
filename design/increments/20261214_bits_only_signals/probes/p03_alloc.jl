# Allocation reading of D-518's two loop-adjacent changes, the enum block's start
# and the seed's lost second job: phase bodies at Float64 and LinearizeDual, the
# quiet boundaries and evaluate!. From wt:
#   JULIA_LOAD_PATH="@" julia --project=test --startup-file=no ../probes/p03_alloc.jl
module P03
using Test
include(joinpath(@__DIR__, "..", "wt", "test", "repl.jl"))
include(joinpath(@__DIR__, "..", "wt", "test", "utils.jl"))

# An enum at a port, in a mode store, in a discrete store and at a root input.
struct GearHold <: AbstractComponent end
s_init(::GearHold) = (g = down, n = 0)
u_types(::GearHold) = (cmd = Gear,)
y_types(::GearHold) = (g = Gear, n = Float64)
s_update(::GearHold, (; s, u)) = (g = u.cmd, n = s.n + 1)
y_feedthrough(::GearHold, (; s)) = (g = s.g, n = float(s.n))

struct GearRead <: AbstractComponent end
x_init(::GearRead) = (x = 0.0,)
u_types(::GearRead) = (g = Gear, h = Float64)
y_types(::GearRead) = (y = Float64,)
x_deriv(::GearRead, (; x, u)) = (x = u.g === up ? u.h : -x.x,)
y_state(::GearRead, (; x)) = (y = x.x,)

enum_model() = Group((; m = GearMode(), d = GearHold(), r = GearRead(), q = Query(height_field()),
                        src = OffsetAtT());
                     local_wires = ("m/gear" => "r/g", "src/terrain" => "q/datum", "q/h" => "r/h"),
                     input_wires = ("cmd" => "d/cmd",))

function read_model(label, model, initial = set())
    for T in (Float64, LinearizeDual)
        sim = Simulation(build(model; activations = (Float64, LinearizeDual)); Δt_frame = 1//10,
                         Δt_base = 1//10)
        T === Float64 && init!(sim, initial)
        m = T === Float64 ? sim.model : Model(sim.model.deployment, T)
        T === Float64 || init!(m, initial)
        bodies = phase_bodies(m)
        readings = Pair{Symbol,Int}[]
        for name in (:sweep_1, :sweep_2, :rhs, :ticks)
            body = bodies[name]
            body(); body(0)
            push!(readings, name => allocated_bytes(body) + allocated_bytes(body, 1))
        end
        boundary!(m, 1); offtick_boundary!(m); evaluate!(m)
        push!(readings, :boundary => allocated_bytes(boundary!, m, 1))
        push!(readings, :offtick => allocated_bytes(offtick_boundary!, m))
        push!(readings, :evaluate => allocated_bytes(evaluate!, m))
        blocks = keys(m.exec.table.blocks)
        println(rpad(label, 12), rpad(string(T === Float64 ? "Float64" : "LinearizeDual"), 15),
                "blocks=", blocks, " ", readings)
    end
end

read_model("grid", grid_model())
read_model("enum", enum_model(), set(u = (cmd = down,)))
end
