# Trial probe (roadmap_test_suite.md, R16): spellings of `@allocated` that keep
# the measured call's result, on the call the bare macro reads 0 for. Run as
# forms.jl is.
const SINK = Ref{Any}()
fresh(x) = Ref(x)                                  # allocates 16 B for its result alone
plain(x) = x + 1.0                                 # clean, returns an isbits value
pair(x) = (x, x + 1.0)                             # clean, returns an isbits tuple
every(x) = (SINK[] = [x]; nothing)                 # allocates by a side effect

bare(f::F, args::Vararg{Any,N}) where {F,N} = @allocated f(args...)
kept(f::F, args::Vararg{Any,N}) where {F,N} = @allocated Base.donotdelete(f(args...))
stored(f::F, args::Vararg{Any,N}) where {F,N} = @allocated(SINK[] = f(args...))

# The call behind a barrier of its own, its result handed to `donotdelete` there.
@noinline keep(f::F, args::Vararg{Any,N}) where {F,N} = (Base.donotdelete(@noinline f(args...)); nothing)
behind(f::F, args::Vararg{Any,N}) where {F,N} = @allocated keep(f, args...)

function rows()
    println(rpad("call", 12), lpad("bare", 8), lpad("donotdelete", 13), lpad("stored", 8), lpad("behind", 8))
    for f in (fresh, plain, pair, every)           # a local of no concrete type
        f(1.0)
        println(rpad("$f(1.0)", 12), lpad(bare(f, 1.0), 8), lpad(kept(f, 1.0), 13), lpad(stored(f, 1.0), 8),
                lpad(behind(f, 1.0), 8))
    end
end
rows()
