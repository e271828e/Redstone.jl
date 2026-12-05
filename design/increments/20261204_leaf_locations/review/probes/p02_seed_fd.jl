# P02: seeds at every depth and every way in, against a finite difference of the
# probe's own functions (no framework code in the oracle).
module P02
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))
import Redstone: probe_value

@enum Mode2 MA MB MC
struct Pt{T}; a::T; n::Int; end
struct EF{T}; a::T; e::Mode2; b::T; end
struct FixedMix{T}; v::T; c::Float64; w::SVector{2,T}; d::Float64; end
struct Deep2{T}
    s::SVector{2,Pt{T}}
    m::SMatrix{2,2,Tuple{T,Int},4}
    f::FixedMix{T}
    nt::NamedTuple{(:p, :q),Tuple{T,Tuple{T,T}}}
    e::EF{T}
end
probe_value(::Type{Deep2{Float64}}) = deep2(0.0)
deep2(z) = Deep2(SVector(Pt(0.3 + z, 1), Pt(-0.7 + z, 2)),
                 SMatrix{2,2,Tuple{Float64,Int},4}((0.11, 1), (0.21, 2), (0.12, 3), (0.22, 4)),
                 FixedMix(1.3, 2.5, SVector(0.4, -0.6), 4.5),
                 (p = 0.8, q = (0.9, -1.1)), EF(0.25, MB, 1.75))

gfun(d) = 2 * d.s[2].a^2 + 3 * sin(d.m[1, 2][1]) + 5 * d.m[2, 1][1] * d.s[1].a + 7 * d.f.v +
          11 * d.f.w[2]^3 + 13 * d.nt.q[2] + 17 * d.nt.p * d.nt.q[1] + (d.e.e == MB ? 19 : 23) * d.e.b +
          d.f.c + d.e.a^2
struct DC2 <: AbstractComponent end
x_init(::DC2) = (q = 0.0,)
u_types(::DC2) = (d = Deep2{Float64},)
y_types(::DC2) = (q = Float64, o = FixedMix{Float64}, pt = SVector{2,Pt{Float64}})
yfun(q, d) = (q = q, o = FixedMix(d.f.v * q, d.f.c, SVector(d.s[1].a, d.nt.q[1]^2), d.f.d),
              pt = SVector(Pt(d.m[1, 1][1], 1), Pt(q * d.e.a, 2)))
y_feedthrough(::DC2, (; x, u)) = yfun(x.q, u.d)
x_deriv(::DC2, (; x, u)) = (q = gfun(u.d) - x.q,)

inner() = Group((; c1 = DC2(), c2 = DC2()); input_wires = ("in" => ("c1/d", "c2/d"),))
outer() = Group((; g = inner()); input_wires = ("in" => "g/in",))

# The probe's own leaf setter, independent of the framework.
setleaf(v, chain::Tuple{}, new) = new
function setleaf(v, chain::Tuple, new)
    step, rest = first(chain), Base.tail(chain)
    if step isa Symbol
        if v isa NamedTuple
            return merge(v, NamedTuple{(step,)}((setleaf(getfield(v, step), rest, new),)))
        end
        vals = Any[getfield(v, f) for f in fieldnames(typeof(v))]
        k = Base.fieldindex(typeof(v), step)
        vals[k] = setleaf(vals[k], rest, new)
        return typeof(v)(vals...)
    elseif v isa Tuple
        return Base.setindex(v, setleaf(v[only(step)], rest, new), only(step))
    else
        return Base.setindex(v, setleaf(v[step...], rest, new), step...)
    end
end
getleaf(v, chain) = foldl((acc, s) -> s isa Symbol ? getfield(acc, s) : acc[s...], chain; init = v)

uchains = (sa2 = (:s, (2,), :a), m12 = (:m, (1, 2), (1,)), m21 = (:m, (2, 1), (1,)), m11 = (:m, (1, 1), (1,)),
           sa1 = (:s, (1,), :a), fv = (:f, :v), fw2 = (:f, :w, (2,)), fw1 = (:f, :w, (1,)),
           ntq2 = (:nt, :q, (2,)), ntq1 = (:nt, :q, (1,)), ntp = (:nt, :p), ea = (:e, :a), eb = (:e, :b))
spell(chain) = join([s isa Symbol ? ".$s" : "[" * join(s, ",") * "]" for s in chain])
ychains = (q = (:q,), ov = (:o, :v), oc = (:o, :c), ow1 = (:o, :w, (1,)), ow2 = (:o, :w, (2,)), od = (:o, :d),
           pt1 = (:pt, (1,), :a), pt2 = (:pt, (2,), :a))

function fd(q1, q2, d; h = 1e-6)
    nu, ny = length(uchains), length(ychains)
    B = zeros(2, nu); D = zeros(ny, nu); C = zeros(ny, 2)
    for (j, ch) in enumerate(values(uchains))
        x0 = getleaf(d, ch)
        dp, dm = setleaf(d, ch, x0 + h), setleaf(d, ch, x0 - h)
        B[1, j] = B[2, j] = (gfun(dp) - gfun(dm)) / 2h
        for (i, yc) in enumerate(values(ychains))
            D[i, j] = (Float64(getleaf(yfun(q1, dp), yc)) - Float64(getleaf(yfun(q1, dm), yc))) / 2h
        end
    end
    for (i, yc) in enumerate(values(ychains))
        C[i, 1] = (getleaf(yfun(q1 + h, d), yc) - getleaf(yfun(q1 - h, d), yc)) / 2h
    end
    (A = [-1.0 0.0; 0.0 -1.0], B = B, C = C, D = D)
end

function tapset(face_prefix)
    u = NamedTuple{keys(uchains)}(Tuple(get_input_face("in" * spell(ch)) for ch in values(uchains)))
    y = NamedTuple{keys(ychains)}(Tuple(get_output("c1", spell(ch)[2:end]) for ch in values(ychains)))
    taps(x = (q1 = get_state("c1", :q), q2 = get_state("c2", :q)), u = u, y = y)
end

const Q1 = Ref(0.0)
function compare(tag, lin, ref, d)
    ok = true
    for M in (:A, :B, :C, :D)
        got, want = getfield(lin, M), getfield(ref, M)
        good = size(got) == size(want) && isapprox(got, want; atol = 1e-6, rtol = 1e-6)
        ok &= good
        good || (println("  $tag $M MISMATCH"); display(got); display(want))
    end
    u0 = [getleaf(d, ch) for ch in values(uchains)]
    (lin.u₀ == u0) || (ok = false; println("  $tag u₀ MISMATCH $(lin.u₀) vs $u0"))
    y0 = [Float64(getleaf(yfun(Q1[], d), yc)) for yc in values(ychains)]
    (lin.y₀ == y0) || (ok = false; println("  $tag y₀ MISMATCH $(lin.y₀) vs $y0"))
    println(rpad(tag, 50), ok ? "OK" : "FAIL")
end

d0 = deep2(0.0)
d1 = deep2(0.05)
point(d, q1, q2) = combine(set(u = (in = d,)), at("c1", set(x = (q = q1,))), at("c2", set(x = (q = q2,))))

sim = Simulation(inner(); Δt_frame = 1//10)
init!(sim, point(d0, 0.7, -0.4))
for width in (Redstone.LINEARIZE_WIDTH, 1, 3)
    Q1[] = 0.7; compare("flat default point width=$width", linearize(sim, tapset(""); width = width), fd(0.7, -0.4, d0), d0)
end
Q1[] = 0.2; compare("flat about", linearize(sim, tapset(""); about = point(d1, 0.2, 0.3)), fd(0.2, 0.3, d1), d1)

osim = Simulation(outer(); Δt_frame = 1//10)
init!(osim, combine(set(u = (in = d0,)), at("g", at("c1", set(x = (q = 0.7,)))), at("g", at("c2", set(x = (q = -0.4,))))))
Q1[] = 0.7; compare("at(\"g\") default point", linearize(osim, at("g", tapset(""))), fd(0.7, -0.4, d0), d0)
Q1[] = 0.2; compare("at(\"g\") about", linearize(osim, at("g", tapset(""));
                                     about = combine(set(u = (in = d1,)), at("g", at("c1", set(x = (q = 0.2,)))),
                                                     at("g", at("c2", set(x = (q = 0.3,)))))), fd(0.2, 0.3, d1), d1)
# a Model, not a Simulation
model = Model(inner(); Δt_frame = 1//10)
init!(model, point(d0, 0.7, -0.4))
Q1[] = 0.7; compare("Model default point", linearize(model, tapset("")), fd(0.7, -0.4, d0), d0)

# a type with an invariant (b = -a enforced by its constructor), seeded at `.a`
struct Anti{T}; a::T; b::T; Anti{T}(a, b) where {T} = new{T}(a, -a); end
Anti(a::T, b::T) where {T} = Anti{T}(a, b)
probe_value(::Type{Anti{Float64}}) = Anti(0.0, 0.0)
struct AntiReader <: AbstractComponent end
x_init(::AntiReader) = nothing
u_types(::AntiReader) = (v = Anti{Float64},)
y_types(::AntiReader) = (a = Float64, b = Float64, s = Float64)
y_feedthrough(::AntiReader, (; u)) = (a = u.v.a, b = u.v.b, s = u.v.a * u.v.b)
asim = Simulation(fed(AntiReader(), :v); Δt_frame = 1//10)
init!(asim, set(u = (in = Anti(0.6, 0.0),)))
alin = linearize(asim, taps(u = (a = get_input_face("in.a"), b = get_input_face("in.b")),
                            y = (a = get_output("c", :a), b = get_output("c", :b), s = get_output("c", :s))))
println("invariant type: D = ", alin.D, " y₀ = ", alin.y₀, " u₀ = ", alin.u₀)
# the same slot under two spellings, through a tuple inside an SMatrix
err = failure(() -> linearize(sim, taps(x = (q1 = get_state("c1", :q),),
                                        u = (a = get_input_face("in.m[1,2][1]"), b = get_input_face("in.m[3][1]")))))
d = only(diagnostics(err)); println("dup: ", d.reason, " ", d.label, " of ", d.duplicate_of)
# Int and enum leaves, a function leaf, the fixed leaves: refusals
err = failure(() -> linearize(sim, taps(x = (q1 = get_state("c1", :q),),
            u = (n = get_input_face("in.s[1].n"), i = get_input_face("in.m[1,1][2]"), e = get_input_face("in.e.e"), f = get_input_face("in.e.e.x"), c = get_input_face("in.f.c"), dd = get_input_face("in.f.d")))))
for dg in sort(diagnostics(err); by = x -> x.label)
    println("refusal ", dg.label, ": ", typeof(dg).name.name, " ", dg.reason, " step=", repr(getfield(dg, :step)),
            " declared=", getfield(dg, :declared), " field=", getfield(dg, :field))
    println("   ", message(dg))
end
end
