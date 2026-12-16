# The lifecycle tests over and over until the deadline, beside a task that
# collects often, so that a throw meets a collection often. `VEH_DLL` adds the
# handler that runs before Windows walks the stack.
# libuv turns Windows' crash dumps off; error mode 0 turns them back on.
Sys.iswindows() && ccall((:SetErrorMode, "kernel32"), stdcall, UInt32, (UInt32,), 0)
include(joinpath(@__DIR__, "..", "test", "RedstoneTests.jl"))
using Test
const DEADLINE = parse(Float64, ARGS[1])
const VEH = get(ENV, "VEH_DLL", "")
if !isempty(VEH)
    personality = cglobal((:__julia_personality, "libjulia-internal"))
    println("handler installed: ", ccall((:install, VEH), Cint, (Ptr{Cvoid},), personality))
end
# The interactive thread collects, and flushes the testset names.
Threads.@spawn :interactive while true
    GC.gc(false); flush(stdout); sleep(0.001)
end
function hunt()
    n = red = 0
    while n == 0 || time() < DEADLINE
        n += 1
        println("=== pass $n at $(time())")
        try
            @testset "lifecycle" begin RedstoneTests.test_lifecycle() end
        catch err
            err isa Test.TestSetException || rethrow()
            red += 1
            println("=== red: $(err.fail) failed, $(err.error) errored")
        end
    end
    isempty(VEH) || println("safepoint faults claimed: ", ccall((:count, VEH), Clong, ()))
    println("=== done after $n, $red red, $(Base.gc_num().pause) collections"); flush(stdout)
end
hunt()
