# Whether the constants fold and `_decide!` allocates nothing.
using Redstone, InteractiveUtils
import Redstone: RKStepper, StepController, BS3, _decide!, _control_constants, bind_stepper
names = isdefined(Redstone, :DP5) ? (BS3, Redstone.DP5) : (BS3,)
for A in names
    s = bind_stepper(A(), Float64, 3)
    ir = only(code_typed(_decide!, (typeof(s), Float64, Float64)))[1]
    println(A, " constants read at run time: ", occursin("_control_constants", string(ir)), "  lines ", length(ir.code))
    s.control.proposal = 0.1; s.control.memory = 0.5
    f(s, h, e) = _decide!(s, h, e); f(s, 0.1, 0.5); f(s, 0.1, 2.0)
    println("  bytes: ", (@allocated f(s, 0.1, 0.5)), " ", (@allocated f(s, 0.1, 2.0)))
    t = @elapsed for i in 1:10^7; _decide!(s, 0.1, 0.5); end
    println("  ns a call with history ", round(t * 100; digits = 2))
    t = @elapsed for i in 1:10^7; _decide!(s, 0.1, 2.0); end
    println("  ns a rejection ", round(t * 100; digits = 2))
end
