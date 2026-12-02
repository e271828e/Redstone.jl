# Which zero-argument fixtures build now with a root input HEAD's chain could not value.
const WT = joinpath(@__DIR__, "..", "probe_value")
cd(WT)
include(joinpath(WT, "test", "RedstoneTests.jl"))
using Redstone, StaticArrays
const R = RedstoneTests
head_ok(P) = P <: Real || P <: Enum || (P <: StaticArray && eltype(P) <: Real) ||
             hasmethod(P, Tuple{}) ||
             which(Redstone.probe_value, Tuple{Type{P}}).module !== Redstone
for name in sort(names(R; all = true))
    isdefined(R, name) || continue
    T = getfield(R, name)
    (T isa DataType && isconcretetype(T) && T <: Redstone.AbstractComponent && parentmodule(T) === R) || continue
    comp = try T() catch; continue end
    b = try Redstone.build(comp) catch; continue end
    bad = [(f, P) for (f, P) in zip(b.structure.root_inputs, b.structure.root_types) if !head_ok(P)]
    isempty(bad) || println(name, " => ", bad)
end
