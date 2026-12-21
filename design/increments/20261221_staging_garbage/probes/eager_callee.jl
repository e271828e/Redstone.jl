# eager_callee.jl: does compiling a function compile a callee it calls statically
# on a branch it never took? Times the callee's first call, through `invokelatest`
# so no top-level thunk compiles it first.   julia --startup-file=no eager_callee.jl
for name in (:heavy, :heavy2)
    @eval @noinline $name(x::Float64) = begin
        s = 0.0
        $([:(s += sin(x * $i) * cos(x + $i) / (1 + x^$(i % 5)) + exp(-abs(x - $i))) for i in 1:400]...)
        s
    end
end
function caller(flag::Bool, x::Float64)
    flag && return heavy(x)
    0.0
end
t_caller = @elapsed Base.invokelatest(caller, false, 1.0)   # `heavy` never runs
t_after = @elapsed Base.invokelatest(heavy, 2.0)
t_cold = @elapsed Base.invokelatest(heavy2, 2.0)
ms(s) = round(1e3s; digits = 2)
println("caller's first call ", ms(t_caller), " ms; then the callee's first call ", ms(t_after),
        " ms; its twin, never reached by a compiled caller, ", ms(t_cold), " ms")
