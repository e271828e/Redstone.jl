# Clean calls with unusual key and value types: does each allocate nothing or carry a finding?
using Redstone, Redstone.Library, StaticArrays
import Redstone: stage!, Simulation, Group, AbstractComponent, init!, set, step!, attach!, AbstractDevice,
    AbstractBinding, loop, is_input, claims, x_init, u_types, y_types, y_feedthrough
struct Sink <: AbstractComponent end
x_init(::Sink) = nothing
u_types(::Sink) = (a = Float64, k = Int, on = Bool, c = SVector{3,Float64})
y_types(::Sink) = (y = Float64,)
y_feedthrough(::Sink, (; u)) = (y = u.a,)
struct Dev <: AbstractDevice end
loop(::Dev, handle) = nothing
struct Bind <: AbstractBinding end
is_input(::Bind) = true
claims(::Bind) = ("a", "k", "on", "c")
root() = Group((; m = Sink()); input_wires = ("a"=>"m/a","k"=>"m/k","on"=>"m/on","c"=>"m/c"))
u0 = set(u=(a=0.0,k=0,on=false,c=SVector(0.0,0.0,0.0)))
dsim = Simulation(root(); Δt_frame=1//10); handle = attach!(dsim, Dev(), Bind()); init!(dsim, u0)
hsim = Simulation(root(); Δt_frame=1//10); init!(hsim, u0)

struct MyKey <: AbstractString; s::String; end
Base.ncodeunits(k::MyKey) = ncodeunits(k.s)
Base.codeunit(k::MyKey, i::Integer) = codeunit(k.s, i)
Base.isvalid(k::MyKey, i::Integer) = isvalid(k.s, i)
Base.iterate(k::MyKey, i::Int = 1) = iterate(k.s, i)

ring(cell) = length((@atomic cell.batch).ring)
function probe(t, cell, ws)
    finding = try
        before = ring(cell); stage!(t, ws...); ring(cell) != before
    catch err
        err isa Redstone.DiagnosticError ? true : (println("  THROWS ", typeof(err)); return)
    end
    b = if finding && t isa Simulation
        -1
    else
        stage!(t, ws...)  # warm
        bytes = Ref{Any}(); @allocated(bytes[] = stage!(t, ws...))
    end
    step!(t isa Simulation ? t : dsim)
    println(rpad(string(typeof.(ws)), 70), " finding=", finding, " bytes=", b,
            (!finding && b > 0) ? "   <-- OUTSIDE THE PARTITION" : "")
end
cases = Any[
    ("a" => 1.0,),
    (:a => 1.0,),
    (SubString("xa", 2) => 1.0,),
    ('a' => 1.0,),
    (MyKey("a") => 1.0,),
    (Pair{Any,Float64}("a", 1.0),),
    (Pair{Union{String,Symbol},Float64}("a", 1.0),),
    ("c" => SVector(1.0, 2.0, 3.0),),
    ("c" => SVector(1f0, 2f0, 3f0),),
    ("a" => Some(1.0),),
    ("a" => nothing,),
    (Pair{String,Union{Float64,Nothing}}("a", 1.0),),
    ("on" => true,),
    ("k" => Int32(1),),
]
for (name, t, cell) in (("handle", handle, handle.diag_cell), ("harness", hsim, hsim.data_plane.harness_diag))
    println("== ", name)
    for ws in cases
        @atomic cell.batch = Redstone.EMPTY_DIAG
        Base.invokelatest(probe, t, cell, ws)
    end
end
