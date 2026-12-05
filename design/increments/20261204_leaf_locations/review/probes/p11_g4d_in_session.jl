# P11: mutant g4d (the `y` list uses the nominal sub-address's offsets with the
# seeded type) redefined in a session whose package loaded unmutated, then the
# suite's linearize file run under it.
include(joinpath(pwd(), "test", "RedstoneTests.jl"))
using Test
import Redstone
Core.eval(Redstone, quote
    function _seeded_tap(::Val{:y}, entry::CellRead, selector::GetOutput, read::MountedRead,
                         ::Build, act::Activation, diags::Vector{Diagnostic})
        leaf_type = _port_type(entry.addr)
        leaf_type <: Real ||
            return (push!(diags, _tap_violation(read, :vector_tap; declared = leaf_type)); nothing)
        seeded_type = _port_type(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))
        CellRead(CellAddr{seeded_type,length(entry.addr.offsets)}(entry.addr.offsets))
    end
end)
ts = @testset Test.DefaultTestSet "linearize under g4d" begin
    RedstoneTests.test_linearize()
end
c = Test.get_test_counts(ts)
println("== g4d in session: pass=$(c.passes + c.cumulative_passes) fail=$(c.fails + c.cumulative_fails) error=$(c.errors + c.cumulative_errors)")
