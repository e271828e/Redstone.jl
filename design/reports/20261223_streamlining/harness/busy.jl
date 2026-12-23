isempty(ARGS) || @eval using Redstone
println("ready"); flush(stdout)
k = 0
while true   # compiles a new method over and over
    global k += 1
    @eval f(x::Val{$k}) = sum(sin(x_i + $k) * exp(x_i) for x_i in 1.0:9.0) + prod(Float64[i^2 for i in 1:$(k % 7 + 3)])
    @eval f(Val($k))
end
