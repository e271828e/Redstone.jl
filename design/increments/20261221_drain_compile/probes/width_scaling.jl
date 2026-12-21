# How the drain's compile grows with a writer's width, which piece grows, and
# what a chunked scatter changes. One process, since each width is a type of
# its own. Per width `w` it opens three harness writers, so that each figure
# compiles a type nothing compiled before:
#   w      the pieces alone: the scatter `_apply!`, with its inference read
#          first through `code_typed`, then `_record_size` and `_store_entries!`,
#          then the scatter's time and bytes on a batch with every face touched
#   w + 2  the whole thunk with the trace off
#   w + 4  the whole thunk with the trace on
# Run from a tree whose doors compile nothing:
#   julia --project=test --startup-file=no width_scaling.jl <chunk>
# `chunk` is 0 for the tree's own scatter. Any other value replaces it with one
# that hands each run of `chunk` faces to a function barrier as three tuples.
# Compile figures are in ms, the scatter's in ns.

include(joinpath(pwd(), "test", "repl.jl"))
chunk = parse(Int, ARGS[1])
chunk == 0 || @eval Redstone begin
    @generated function _apply_chunk!(table, addrs::Tuple, staged::Tuple, mask::Tuple)
        statements = [:(mask[$i] && scatter_cell!(table, addrs[$i], staged[$i]))
                      for i in 1:fieldcount(mask)]
        quote
            $(Expr(:meta, :noinline))
            $(statements...)
            nothing
        end
    end
    @generated function _apply!(table, addrs::Tuple, batch::Batch)
        slice(source, faces) = Expr(:tuple, (:($source[$i]) for i in faces)...)
        statements = [:(_apply_chunk!(table, $(slice(:addrs, faces)), $(slice(:(batch.staged), faces)),
                                      $(slice(:(batch.mask), faces))))
                      for faces in Iterators.partition(1:fieldcount(fieldtype(batch, :mask)), $chunk)]
        quote
            $(statements...)
            nothing
        end
    end
end

wide(n) = Group(NamedTuple(Symbol(:s, i) => Sum(sa = 1.0, sb = 1.0) for i in 1:n);
                input_wires = Tuple(vcat(["a$i" => "s$i/a" for i in 1:n], ["b$i" => "s$i/b" for i in 1:n])))
wide_zero(n) = set(u = NamedTuple(Symbol(p, i) => 0.0 for p in ("a", "b") for i in 1:n))
ms(seconds) = round(1e3seconds; digits = 1)
function opened(n_faces; trace = true)
    sim = Simulation(wide(n_faces ÷ 2); Δt_frame = 1//1000)
    init!(sim, wide_zero(n_faces ÷ 2); trace)
    sim
end
function scatter_cost(table, addrs, batch)       # the least of 2000 calls, and one call's bytes
    least = typemax(UInt64)
    for _ in 1:2000
        t = time_ns()
        Redstone._apply!(table, addrs, batch)
        least = min(least, time_ns() - t)
    end
    (Int(least), @allocated Redstone._apply!(table, addrs, batch))
end

function measure(w)
    sim = opened(w)
    table, writer = sim.model.exec.table, sim.data_plane.harness
    apply_types = (typeof(table), typeof(writer.addrs), typeof(writer.blank))
    t_apply_typed = @elapsed code_typed(Redstone._apply!, apply_types)
    t_apply = @elapsed precompile(Redstone._apply!, apply_types)
    t_size = @elapsed precompile(Redstone._record_size, (typeof(writer.blank),))
    t_store = @elapsed precompile(Redstone._store_entries!, (Ptr{UInt8}, typeof(writer.blank)))
    dense = Redstone.Batch(writer.blank.staged, Tuple(fill(true, w))::typeof(writer.blank.mask))
    (ns, bytes) = scatter_cost(table, writer.addrs, dense)
    thunk_off = opened(w + 2; trace = false).data_plane.harness_drain
    t_off = @elapsed precompile(thunk_off, ())
    thunk_on = opened(w + 4).data_plane.harness_drain
    t_on = @elapsed precompile(thunk_on, ())
    println("chunk=$chunk faces=$w: _apply! ", ms(t_apply), " (code_typed first ", ms(t_apply_typed),
            "), _record_size ", ms(t_size), ", _store_entries! ", ms(t_store),
            "; thunk trace off ", ms(t_off), ", trace on ", ms(t_on),
            "; dense scatter ", ns, " ns, ", bytes, " B")
end

measure(4)                      # the warm-up: what every width shares compiles here
foreach(measure, (8, 16, 32, 64, 128, 256, 512))
