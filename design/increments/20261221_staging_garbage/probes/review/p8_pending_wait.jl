# p8_pending_wait.jl: a candidate pin that `pending` waits out a stage in flight,
# on the real code and on two mutants defined in-process: the read tries, and the
# read takes nothing. From review_wt's root:
#   JULIA_LOAD_PATH="@" julia -t auto --project=test --startup-file=no ../review/p8_pending_wait.jl
module P8
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
two_root_inputs() = Group((; s = Sum(sa = 1.0, sb = 1.0)); input_wires = ("a" => "s/a", "b" => "s/b"))
function read_pattern()
    sim = Simulation(two_root_inputs(); Δt_frame = 1//10)
    handle = attach!(sim, Pad("d"), Enumerated("a", "b"))
    init!(sim, set(u = (a = 0.0, b = 0.0)))
    stage!(handle, "a" => 1.0)
    cell = handle.writer.cell
    Redstone._wait_busy!(cell)                  # a stage in flight, as another task holds it
    reader = @async pending(handle, 1)
    yield()
    parked = !istaskdone(reader)
    Redstone._leave!(cell, Redstone.CELL_PENDING)
    done = timedwait(() -> istaskdone(reader), 60.0; pollint = 0.01) === :ok
    (parked, done, fetch(reader) === Some(1.0))
end
tally(label) = (rs = [read_pattern() for _ in 1:30];
    println(label, " (", Threads.nthreads(), " threads): parked ", count(r -> r[1], rs), "/30, value ", count(r -> r[3], rs), "/30"))
read_pattern(); tally("real code")
@eval Redstone function _copy_slot!(@nospecialize(cell::StagingCell), bit_at::Int, value_at::Int,
                     destination::Ptr{UInt8}, value_size::UInt)
    GC.@preserve cell begin
        _try_pending!(cell) || return false
        address = _cell_address(cell)
        staged = unsafe_load(address + bit_at) != 0x00
        staged && destination != C_NULL && unsafe_copyto!(destination, address + value_at, value_size)
        _leave!(cell, CELL_PENDING)
        staged
    end
end
read_pattern(); tally("pending_tries")
@eval Redstone function _copy_slot!(@nospecialize(cell::StagingCell), bit_at::Int, value_at::Int,
                     destination::Ptr{UInt8}, value_size::UInt)
    GC.@preserve cell begin
        unsafe_load(_cell_address(cell)) == CELL_EMPTY && return false
        address = _cell_address(cell)
        staged = unsafe_load(address + bit_at) != 0x00
        staged && destination != C_NULL && unsafe_copyto!(destination, address + value_at, value_size)
        staged
    end
end
read_pattern(); tally("reader_no_take")
end
