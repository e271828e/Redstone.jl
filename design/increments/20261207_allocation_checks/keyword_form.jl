# Trial probe (roadmap_test_suite.md, R18): `allocated_bytes` with keyword
# arguments passed on, against the form that takes positional ones alone. Run
# as forms.jl is.
const SINK = Ref{Any}()
@noinline keep_result(f::F, args::Vararg{Any,N}) where {F,N} =
    (Base.donotdelete(@noinline f(args...)); nothing)
allocated_bytes(f::F, args::Vararg{Any,N}) where {F,N} = @allocated keep_result(f, args...)

@noinline keep_kw(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} =
    (Base.donotdelete(@noinline f(args...; kwargs...)); nothing)
with_kw(f::F, args::Vararg{Any,N}; kwargs...) where {F,N} = @allocated keep_kw(f, args...; kwargs...)

mutable struct Run; t::Float64; n::Int; end
advance!(r::Run; t_end = 1.0) = (while r.t < t_end; r.t += 0.25; r.n += 1; end; nothing)   # clean
step_frames!(r::Run; frames = 1, log = false) = (r.n += frames; log && (SINK[] = [r.n]); nothing)
fresh(x; scale = 1.0) = Ref(scale * x)                 # allocates its result alone
clean_value(x; scale = 1.0) = scale * x
positional(r::Run) = (r.n += 1; nothing)

function rows()
    r = Run(0.0, 0)
    advance!(r; t_end = 2.0); step_frames!(r; frames = 3); step_frames!(r; frames = 3, log = true)
    fresh(1.0; scale = 2.0); clean_value(1.0; scale = 2.0); positional(r)
    wrapped = r -> advance!(r; t_end = 2.0)
    wrapped(r)
    n = 7
    println(rpad("call", 52), lpad("keywords passed on", 20), lpad("small function", 16))
    row(label, a, b) = println(rpad(label, 52), lpad(a, 20), lpad(b, 16))
    row("advance!(r; t_end = 2.0), clean", with_kw(advance!, r; t_end = 2.0), allocated_bytes(wrapped, r))
    row("step_frames!(r; frames = n), clean, n a local", with_kw(step_frames!, r; frames = n),
        allocated_bytes((r, n) -> step_frames!(r; frames = n), r, n))
    row("step_frames!(r; frames = 3, log = true), allocates", with_kw(step_frames!, r; frames = 3, log = true),
        allocated_bytes(r -> step_frames!(r; frames = 3, log = true), r))
    row("fresh(1.0; scale = 2.0), allocates its result", with_kw(fresh, 1.0; scale = 2.0),
        allocated_bytes(x -> fresh(x; scale = 2.0), 1.0))
    row("clean_value(1.0; scale = 2.0), clean", with_kw(clean_value, 1.0; scale = 2.0),
        allocated_bytes(x -> clean_value(x; scale = 2.0), 1.0))
    row("positional(r), clean, no keyword at the site", with_kw(positional, r), allocated_bytes(positional, r))
    row("fresh(1.0), no keyword at the site", with_kw(fresh, 1.0), allocated_bytes(fresh, 1.0))
end
rows()
