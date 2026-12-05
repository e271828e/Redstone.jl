# P10: the mutant g4d run through the suite's linearize file, with the package
# precompiled unmutated: the `y` list's method is redefined in the session, so
# the workload does not stop the load and the suite's own tests meet the mutant.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test
import Redstone
@eval Redstone function _seeded_tap(::Val{:y}, entry::CellRead, selector::GetOutput, read::MountedRead,
                                    ::Build, act::Activation, diags::Vector{Diagnostic})
    leaf_type = _port_type(entry.addr)
    leaf_type <: Real ||
        return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type));
                nothing)
    seeded_type = _port_type(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))
    CellRead(CellAddr{seeded_type,length(entry.addr.offsets)}(entry.addr.offsets))
end
ts = @testset Test.DefaultTestSet "linearize under g4d" begin
    RedstoneTests.test_linearize()
end
