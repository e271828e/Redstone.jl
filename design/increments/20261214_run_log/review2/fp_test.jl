include("defs.jl")
println(read(`footprint -p $(getpid())`, String)[1:min(end,800)])
@show footprint()
