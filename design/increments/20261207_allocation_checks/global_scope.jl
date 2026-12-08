# Trial probe (roadmap_test_suite.md, R16): what a user reads at global scope,
# as at the REPL, on a phase body that allocates nothing. Default flags:
#
#   julia --startup-file=no --project=test -L test/repl.jl ../allocation_trial_probes/global_scope.jl
using BenchmarkTools
using Redstone.Library: Constant, Integrator, FirstOrderLag

model = Group((; r = Constant(1.0), lag = FirstOrderLag(τ = 0.5), plant = Integrator());
              local_wires = ("r/y" => "lag/u", "lag/y" => "plant/u"))
sim = Simulation(model; Δt_frame = 1//100)
bodies = phase_bodies(sim)
rhs = bodies.rhs
rhs(); rhs(0); bodies.rhs(); bodies.rhs(0)

println("BenchmarkTools, the body interpolated:   @ballocated \$rhs()            = ", @ballocated $rhs())
println("BenchmarkTools, a field read interpolated: @ballocated \$(bodies.rhs)() = ", @ballocated $(bodies.rhs)())
println("BenchmarkTools, nothing interpolated:    @ballocated rhs()             = ", @ballocated rhs())
println("BenchmarkTools, nothing interpolated:    @ballocated bodies.rhs()      = ", @ballocated bodies.rhs())
println("Base, a simple call on a global:         @allocated rhs()              = ", @allocated rhs())
println("Base, a simple call with an argument:    @allocated rhs(1)             = ", @allocated rhs(1))
println("Base, the callee a field read:           @allocated bodies.rhs()       = ", @allocated bodies.rhs())
println("Base, the callee a field read:           @allocated bodies.rhs(1)      = ", @allocated bodies.rhs(1))

x = ones(3)
x[1] + x[2]
println("the user's example:  @ballocated \$x[1] + \$x[2] = ", @ballocated($x[1] + $x[2]),
        "   @ballocated x[1] + x[2] = ", @ballocated(x[1] + x[2]),
        "   @allocated x[1] + x[2] = ", @allocated(x[1] + x[2]))
add(v) = v[1] + v[2]
add(x)
println("the same as a simple call:  @allocated add(x) = ", @allocated(add(x)), "   @ballocated add(x) = ",
        @ballocated(add(x)), "   @ballocated add(\$x) = ", @ballocated(add($x)))
