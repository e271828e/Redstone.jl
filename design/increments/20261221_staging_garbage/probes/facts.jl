# facts.jl: Julia facts the shim rests on, on this Julia (no Redstone).
using InteractiveUtils
mutable struct Cell{B}
    @atomic state::UInt8
    batch::B
end
struct Holder{B,A}
    faces::Vector{Symbol}
    n::Int
    addrs::A
    blank::B
    cell::Cell{B}
end
B = Tuple{NTuple{300,Float64},NTuple{300,Bool}}
blank = (ntuple(_ -> 0.0, 300), ntuple(_ -> false, 300))
const h = Holder{B,Tuple{}}([:a], 4096, (), blank, Cell{B}(0x00, blank))
println("jl_cpu_pause: ", (ccall(:jl_cpu_pause, Cvoid, ()); "ok"))
word(c) = Ptr{UInt8}(pointer_from_objref(c))
r = GC.@preserve h unsafe_replace!(word(h.cell), 0x00, 0x02, :acquire, :monotonic)
println("replace: ", r, " state now ", @atomic h.cell.state)
sym(s) = Symbol(s)
sym("abc"); println("Symbol(::String) bytes: ", @allocated sym("abc"))
readn(@nospecialize(x::Holder)) = x.n
readf(@nospecialize(x::Holder)) = x.faces
readc(@nospecialize(x::Holder)) = x.cell
keep(f, x) = (Base.donotdelete(f(x)); nothing)
measure(f, x) = (keep(f, x); @allocated keep(f, x))
println("untyped read of an Int field: ", measure(readn, h), " B; of a Vector field: ", measure(readf, h), " B; of the cell: ", measure(readc, h), " B")
celltype(@nospecialize(x::Holder)) = (c = x.cell; T = typeof(c); (Int(fieldoffset(T, 2)), Int(fieldoffset(fieldtype(T, 2)::DataType, 2)), Int(fieldoffset(fieldtype(fieldtype(T, 2)::DataType, 1)::DataType, 7))))
println("layout read off the runtime type: ", celltype(h), " ", measure(celltype, h), " B")
function timeit(f, x); acc = 0; t0 = time_ns(); for _ in 1:10^6; acc += f(x)[3]; end; (time_ns() - t0) / 1e6, acc; end
timeit(celltype, h); println("  ", timeit(celltype, h)[1], " ns a call")
readn2(@nospecialize(x::Holder)) = x.n + 1
println("readn2 IR calls: ", filter(l -> occursin("call", l), split(sprint(code_llvm, readn2, (Holder,)), '\n')))
# does a field read of the inline batch copy at the site, ahead of a release store?
function take_field(c::Cell{B}) where {B}
    b = c.batch
    GC.@preserve c unsafe_store!(word(c), 0x00, :release)
    b[1][1] + b[1][300]
end
function take_load(c::Cell{B}) where {B}
    b = GC.@preserve c unsafe_load(Ptr{B}(word(c) + fieldoffset(Cell{B}, 2)))
    GC.@preserve c unsafe_store!(word(c), 0x00, :release)
    b[1][1] + b[1][300]
end
for f in (take_field, take_load)
    ir = sprint(code_llvm, f, (Cell{B},); context = :color => false)
    lines = split(ir, '\n')
    rel = findfirst(l -> occursin("store atomic", l) && occursin("release", l), lines)
    loads = findall(l -> occursin(r"load double|memcpy", l), lines)
    println(f, ": release store at line ", rel, ", value loads/memcpy at ", loads)
end
