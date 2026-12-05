# P03: reads by hand (model, sim, snapshot), compiled, in `series`; a discrete
# store; the `x` list on a matrix state and a bare state; conditions on states.
module P03
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))

@enum Mode2 MA MB MC
struct Hnd; r::Base.RefValue{Int}; end
const HND = Hnd(Ref(7))
struct Pt{T}; a::T; n::Int; end
struct EF{T}; a::T; e::Mode2; f::typeof(sin); b::T; end
struct Empty end
struct Z{T}; a::T; z::SVector{0,T}; e::Empty; t0::Tuple{}; b::T; end
struct FixedMix{T}; v::T; c::Float64; w::SVector{2,T}; d::Float64; end

struct Src3 <: AbstractComponent end
x_init(::Src3) = (m = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0), r = 0.5)
y_types(::Src3) = (ef = EF{Float64}, pt = SVector{2,Pt{Float64}}, zz = Z{Float64}, fm = FixedMix{Float64}, h = Hnd,
                   nt = @NamedTuple{a::Tuple{Float64,Mode2}, b::SVector{2,Tuple{Int,Float64}}})
yfun(x) = (ef = EF(x.r, MC, sin, 2 * x.r), pt = SVector(Pt(x.m[1, 2], 3), Pt(x.m[2, 1], 4)),
           zz = Z(x.r, SVector{0,typeof(x.r)}(), Empty(), (), 3 * x.r), fm = FixedMix(x.m[2, 2], 9.5, SVector(x.r, -x.r), 8.5),
           h = HND, nt = (a = (x.m[1, 1], MB), b = SVector((1, x.r), (2, 4 * x.r))))
y_state(::Src3, (; x)) = yfun(x)
xdfun(x, r_in) = (m = SMatrix{2,2}(-x.m[1, 1], x.m[1, 2] * x.r, sin(x.m[2, 1]), x.m[2, 2]^2), r = r_in - x.r^2)
x_deriv(::Src3, (; x)) = xdfun(x, 0.0)

struct Bare <: AbstractComponent end
x_init(::Bare) = SVector(0.1, 0.2, 0.3)
y_types(::Bare) = (y = Float64,)
y_state(::Bare, (; x)) = (y = x[2],)
x_deriv(::Bare, (; x)) = SVector(x[2] * x[3], -x[1], x[1]^2)

struct Store3 <: AbstractComponent end
s_init(::Store3) = (t = (1, (2.5, true)), p = Pt(1.5, 2), v = SVector(3.0, 4.0), m = MB)
y_types(::Store3) = (n = Int,)
y_state(::Store3, (; s)) = (n = s.t[1],)
s_update(::Store3, (; s)) = s

root() = Group((; c = Src3(), b = Bare(), d = Store3()))

leaves_of(port_type) = leaf_names(port_type)
function selector_set(path, port, T)
    names = leaves_of(T)
    sels = Pair{Symbol,Any}[]
    for (i, n) in enumerate(names)
        push!(sels, Symbol("l$i") => get_output(path, string(port, isempty(n) || startswith(n, "[") ? n : "." * n)))
    end
    sels
end
getleaf(v, chain) = foldl((acc, s) -> s isa Symbol ? getfield(acc, s) : acc[s...], chain; init = v)

model = Model(root(); Δt_frame = 1//10, Δt_base = 1//10)
init!(model)
sim = Simulation(root(); Δt_frame = 1//10, Δt_base = 1//10)
init!(sim)
x0 = (m = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0), r = 0.5)
want_ports = yfun(x0)
nbad = 0
for (port, T) in pairs(fieldtypes(typeof(want_ports)) |> t -> NamedTuple{keys(want_ports)}(t))
    # every leaf, every prefix of its chain: by hand on model, sim, snapshot; compiled
    for name in leaves_of(T)
        parsed = parse_leaf("h" * (isempty(name) || startswith(name, "[") ? name : "." * name))
        chain = first(resolve_leaf(T, last(parsed)))
        for k in 0:length(chain)
            sub = chain[1:k]
            spelled = string(port, join([s isa Symbol ? ".$s" : "[" * join(s, ",") * "]" for s in sub]))
            sel = get_output("c", spelled)
            want = getleaf(want_ports[port], sub)
            got = (gather(model, sel), gather(sim, sel), gather(latest(sim), sel),
                   only(gather_reads(_compile_reads(reads(a = sel), model.deployment.build), model.exec)))
            if !all(g -> g === want, got)
                global nbad += 1
                println("MISMATCH $spelled want=$(repr(want)) got=$(repr(got))")
            end
        end
    end
end
println("port reads by hand/compiled: bad=$nbad")
# zero-leaf parts
for s in ("zz.z", "zz.e", "zz.t0")
    sel = get_output("c", s)
    println(s, " => ", repr(gather(model, sel)), " ", repr(gather(latest(sim), sel)))
end
# opaque leaf refusals
for s in ("h.r", "ef.f.x", "ef.e.x", "zz.z[1]", "zz.t0[1]")
    r = try gather(model, get_output("c", s)) catch err; err isa DiagnosticError ? (diagnostic(err).reason) : typeof(err) end
    println("refusal $s => $r")
end
# series over a log: a sub-value, an enum, an opaque leaf, a tuple's element
run!(sim; t_end = 0.3)
cols = series(sim, reads(sub = get_output("c", "nt.b[2]"), en = get_output("c", "ef.e"), op = get_output("c", "h"),
                        fn = get_output("c", "ef.f"), tb = get_output("c", "nt.b[2][2]"), fm = get_output("c", "fm.w"),
                        zz = get_output("c", "zz.z"), whole = get_output("c", "nt")))
for k in keys(cols.columns)
    col = getfield(cols.columns, k)
    println("series $k :: ", typeof(col), " first=", repr(first(col)), " n=", length(col))
end
println("series consistency: ", all(i -> cols.columns.whole[i].b[2] === cols.columns.sub[i] && cols.columns.whole[i].b[2][2] === cols.columns.tb[i], eachindex(cols.columns.whole)))
# discrete store, compiled and by hand, unchanged
sreads = reads(t1 = get_state("d", "t[1]"), t21 = get_state("d", "t[2][1]"), t2 = get_state("d", "t[2]"),
               pa = get_state("d", "p.a"), pn = get_state("d", "p.n"), v2 = get_state("d", "v[2]"), m = get_state("d", :m),
               p = get_state("d", :p))
want_s = (t1 = 1, t21 = 2.5, t2 = (2.5, true), pa = 1.5, pn = 2, v2 = 4.0, m = MB, p = Pt(1.5, 2))
println("store compiled: ", gather_reads(_compile_reads(sreads, model.deployment.build), model.exec) === want_s,
        " by hand model: ", gather(model, sreads) === want_s, " sim: ", gather(sim, sreads) === want_s)
# state reads: matrix and bare, by hand and compiled
st = reads(m12 = get_state("c", "m[1,2]"), m3 = get_state("c", "m[3]"), r = get_state("c", :r), m = get_state("c", :m),
           b2 = get_state("b", "[2]"), bx2 = get_state("b", "x[2]"), b = get_state("b", :x))
println("state by hand: ", gather(model, st))
println("state compiled: ", gather_reads(_compile_reads(st, model.deployment.build), model.exec))
# conditions on states land at the location
init!(model, combine(at("c", set(x = (r = 0.9,))), at("b", set(x = SVector(7.0, 8.0, 9.0)))))
println("after condition: ", gather(model, reads(r = get_state("c", :r), m = get_state("c", :m), b = get_state("b", :x))))
init!(model, at("c", set(x = (m = SMatrix{2,2}(5.0, 6.0, 7.0, 8.0),))))
println("after m condition: ", gather(model, reads(r = get_state("c", :r), m = get_state("c", :m))))
# x list: matrix state and bare state, against FD of the probe's own functions
xt = taps(x = (m11 = get_state("c", "m[1,1]"), m12 = get_state("c", "m[1,2]"), m21 = get_state("c", "m[2,1]"),
               m22 = get_state("c", "m[2,2]"), r = get_state("c", :r), b1 = get_state("b", "[1]"),
               b2 = get_state("b", "x[2]"), b3 = get_state("b", "[3]")),
          y = (fmv = get_output("c", "fm.v"), fmc = get_output("c", "fm.c"), pt1 = get_output("c", "pt[1].a"),
               nta = get_output("c", "nt.a[1]"), ntb = get_output("c", "nt.b[2][2]"), by = get_output("b", :y)))
init!(model, combine(at("c", set(x = (m = SMatrix{2,2}(1.0, 2.0, 3.0, 4.0), r = 0.5))), at("b", set(x = SVector(0.1, 0.2, 0.3)))))
lin = linearize(model, xt)
xv = [1.0, 2.0, 3.0, 4.0, 0.5, 0.1, 0.2, 0.3]  # m11 m21 m12 m22 in column-major is m11,m21,m12,m22
order = [1, 3, 2, 4, 5, 6, 7, 8]                # taps: m11, m12, m21, m22
function xdot_vec(v)
    m = SMatrix{2,2}(v[1], v[2], v[3], v[4]); x = (m = m, r = v[5]); b = SVector(v[6], v[7], v[8])
    d = xdfun(x, 0.0); db = SVector(b[2] * b[3], -b[1], b[1]^2)
    [d.m[1, 1], d.m[2, 1], d.m[1, 2], d.m[2, 2], d.r, db...]
end
function y_vec(v)
    m = SMatrix{2,2}(v[1], v[2], v[3], v[4]); y = yfun((m = m, r = v[5]))
    [y.fm.v, y.fm.c, y.pt[1].a, y.nt.a[1], y.nt.b[2][2], v[7]]
end
h = 1e-6
Afd = zeros(8, 8); Cfd = zeros(6, 8)
for j in 1:8
    e = zeros(8); e[j] = h
    Afd[:, j] = (xdot_vec(xv + e) - xdot_vec(xv - e)) / 2h
    Cfd[:, j] = (y_vec(xv + e) - y_vec(xv - e)) / 2h
end
Afd = Afd[order, order]; Cfd = Cfd[:, order]
println("A matches FD: ", isapprox(lin.A, Afd; atol = 1e-6), "  C matches FD: ", isapprox(lin.C, Cfd; atol = 1e-6),
        "  x₀: ", lin.x₀ == xv[order])
err = failure(() -> linearize(model, taps(x = (a = get_state("c", "m[1,2]"), b = get_state("c", "m[3]"),
                                            c = get_state("b", "[2]"), e = get_state("b", "x[2]")))))
println([(x.label, x.reason, x.duplicate_of) for x in diagnostics(err)])
end
