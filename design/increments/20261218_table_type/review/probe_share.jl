# C5: the positional constructor builds a second simulation on a claimed model.
tree = ARGS[1]
include(joinpath(tree, "test", "repl.jl"))
const R = Redstone
chain() = Group((; p = Plant(), g1 = Gain(2.0), g2 = Gain(2.0));
                local_wires = ("p/y" => "g1/e", "g1/out" => "g2/e"), input_wires = ("u" => "p/u",))
model = Model(chain(); Δt_frame = 1//10)
first_sim = Simulation(model)
t = model.exec.table
run = R.Run(R.RunLog(true, true, R._whole_ranges(t.blocks), Symbol[], String[], 1, typemax(Int), t),
            nothing, nothing, nothing, 0, 0, false)
print("keyword ctor on the claimed model: ")
try Simulation(model); println("built") catch err; println("refused ", typeof(err).name.name) end
print("positional ctor on the claimed model: ")
second = try
    hasmethod(Simulation, Tuple{typeof(model),R.Control,R.Run}) ?
        Simulation(model, R.Control(-1.0), run) :
        Simulation(model, R.DataPlane(model.exec.act.layout), R.Control(-1.0), run)
catch err
    println("refused ", typeof(err).name.name); nothing
end
second === nothing || println("built; shares the model: ", second.model === first_sim.model,
                              ", join_timeout ", second.control.join_timeout)
