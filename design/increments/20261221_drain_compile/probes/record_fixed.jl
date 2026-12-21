# The part of the trace's write that costs the same at every width: `_record!`
# compiled for a fresh batch type once its two generated pieces are compiled,
# with the tree's own body and with the page's growth behind a function that
# takes no batch. Run from a tree whose doors compile nothing:
#   julia --project=test --startup-file=no record_fixed.jl stock|barrier|loops
# `loops` instead builds the two generated pieces' statements in a `for` loop,
# so no closure captures the batch's type. Every figure is in ms.

include(joinpath(pwd(), "test", "repl.jl"))
ARGS[1] == "barrier" && @eval Redstone begin
    @noinline function _next_page!(trc::RunTrace)
        push!(trc.pages, _reserved(Vector{UInt8}, (trc.page_bytes,)))
        trc.used = 0
        nothing
    end
    function _record!(trc::RunTrace, writer_index::Int, batch::Batch)
        bytes, n = _record_size(batch)
        trc.used + bytes > trc.page_bytes && _next_page!(trc)
        page = trc.pages[end]
        GC.@preserve page begin
            address = pointer(page) + trc.used
            unsafe_store!(Ptr{Int64}(address), trc.frames)
            unsafe_store!(Ptr{Int32}(address + 8), Int32(writer_index))
            unsafe_store!(Ptr{Int32}(address + 12), Int32(n))
            _store_entries!(address + 16, batch)
        end
        trc.used += bytes
        nothing
    end
end
ARGS[1] == "loops" && @eval Redstone begin
    @generated function _record_size(batch::Batch{V}) where {V}
        statements = Expr[]
        for i in 1:fieldcount(V)
            push!(statements, :(batch.mask[$i] && (n += 1; bytes += $(4 + sizeof(fieldtype(V, i))))))
        end
        quote
            n, bytes = 0, 16
            $(statements...)
            (bytes, n)
        end
    end
    @generated function _store_entries!(address::Ptr{UInt8}, batch::Batch{V}) where {V}
        statements = Expr[]
        for i in 1:fieldcount(V)
            T = fieldtype(V, i)
            push!(statements, :(if batch.mask[$i]
                                    unsafe_store!(Ptr{Int32}(address), Int32($i))
                                    unsafe_store!(Ptr{$T}(address + 4), batch.staged[$i])
                                    address += $(4 + sizeof(T))
                                end))
        end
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
function measure(w)
    sim = Simulation(wide(w ÷ 2); Δt_frame = 1//1000)
    init!(sim, wide_zero(w ÷ 2))
    batch_type = typeof(sim.data_plane.harness.blank)
    t_size = @elapsed precompile(Redstone._record_size, (batch_type,))
    t_store = @elapsed precompile(Redstone._store_entries!, (Ptr{UInt8}, batch_type))
    t_record = @elapsed precompile(Redstone._record!, (Redstone.RunTrace, Int, batch_type))
    t_thunk = @elapsed precompile(sim.data_plane.harness_drain, ())
    println(ARGS[1], " faces=$w: _record_size ", ms(t_size), ", _store_entries! ", ms(t_store),
            ", then _record! ", ms(t_record), ", then the thunk ", ms(t_thunk))
end
measure(4)                      # the warm-up
foreach(measure, (6, 8, 12, 14, 16, 20, 32, 64))
