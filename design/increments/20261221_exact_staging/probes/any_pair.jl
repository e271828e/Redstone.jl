using Redstone, Redstone.Library
using Redstone: stage!, Simulation, Group, init!, set, step!
sim = Simulation(Group((; g = Library.SumJunction{Float64,2}()); input_wires = ("a"=>"g/in1","b"=>"g/in2")); Δt_frame=1//10)
init!(sim, set(u=(a=0.0,b=0.0)))
bytes(s, p) = (stage!(s, p); @allocated stage!(s, p))
bytes_c(s, p::P) where P = (stage!(s, p); r = Ref{Any}(); n = @allocated(r[] = stage!(s, p)); n)
typed = "a" => 1.0
anyp = Pair{String,Any}("a", 1.0)
sub = SubString("xa", 2) => 1.0
for (n, p) in (("Pair{String,Float64}", typed), ("Pair{String,Any} holding a Float64", anyp), ("SubString key", sub), ("Int value", "a" => 1))
    bytes_c(sim, p); println(n, ": ", bytes_c(sim, p), " B")
end
dict = Dict{String,Any}("a" => 1.0, "b" => 2.0)
f(s, d) = stage!(s, d...)
f(sim, dict); println("splatted Dict{String,Any}, all values exact: ", @allocated(f(sim, dict)), " B")
