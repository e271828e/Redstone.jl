# Cold review probe: D-510's promise with no qualifier, on types the fixtures do not hold.
# Run from the worktree: julia --startup-file=no --project=test <this file>
module PD510
include(joinpath(pwd(), "test", "repl.jl"))
using Test
include(joinpath(pwd(), "test", "utils.jl"))

@enum Gear up down
struct Inner{T}; a::T; b::Tuple{T,T}; end
Redstone.probe_value(::Type{Inner{T}}) where {T} = Inner(zero(T), (zero(T), zero(T)))
struct Pt{T} <: FieldVector{2,T}; px::T; py::T; end
const NTU = @NamedTuple{θ::Float64, var"end"::Float64, x′::Float64}

struct Exotic <: AbstractComponent end
x_init(::Exotic) = (q = SVector(0.5, -0.25),)
u_types(::Exotic) = (w = Tuple{Float64,Inner{Float64}}, nt = NTU)
y_types(::Exotic) = (t = Tuple{Float64,Tuple{Float64,Float64}},
                     st = SVector{2,Tuple{Float64,Float64}},
                     m = SMatrix{2,2,Float64,4},
                     sn = SVector{2,NTU},
                     fv = Pt{Float64},
                     g = Gear, flag = Bool, n = Int,
                     deep = Inner{SVector{2,Float64}})
y_state(::Exotic, (; x)) = (t = (1.0, (2.0, 3.0)), st = SVector((4.0, 5.0), (6.0, 7.0)),
    m = SMatrix{2,2}(8.0, 9.0, 10.0, 11.0), sn = SVector(NTU((1.5, 2.5, 3.5)), NTU((4.5, 5.5, 6.5))),
    fv = Pt(12.0, 13.0), g = down, flag = true, n = 7,
    deep = Inner(SVector(14.0, 15.0), (SVector(16.0, 17.0), SVector(18.0, 19.0))))
x_deriv(::Exotic, (; x, u)) = (q = -x.q,)

struct ExoticS <: AbstractComponent end
s_init(::ExoticS) = (k = (1, (a = 2, b = (3, 4))), e = up, sym = :hello, v = SVector((1, 2), (3, 4)))
y_types(::ExoticS) = (n = Int,)
y_state(::ExoticS, (; s)) = (n = s.k[1],)
s_update(::ExoticS, (; s)) = s

struct BareX <: AbstractComponent end
x_init(::BareX) = SVector(1.0, 2.0)
m_init(::BareX) = Inner(1, (2, 3))
y_types(::BareX) = Float64
y_state(::BareX, (; x)) = x[1]
x_deriv(::BareX, (; x)) = -x

address(head, name) = isempty(name) || startswith(name, "[") ? string(head, name) : string(head, ".", name)

function check_every_leaf(sim)
    build_ = sim.model.deployment.build
    decls = activation(build_, Float64).decls
    selectors, expected, labels = Pair{Symbol,Any}[], Any[], String[]
    add!(selector, leaf, label) = (push!(selectors, Symbol(:r, length(selectors) + 1) => selector);
                                   push!(expected, leaf); push!(labels, label))
    for (ci, entry) in enumerate(build_.structure.components)
        for (port, P) in pairs(keyed_outs(decls[ci]))
            value = signal(sim, entry.path, port)
            names = leaf_names(P)
            allunique(names) || println("DUPLICATE leaf names in ", P, ": ", names)
            for (name, leaf) in zip(names, _leaf_values(value))
                add!(get_output(entry.path, address(port, name)), leaf, "out $(entry.path) $(address(port, name))")
            end
        end
        st = state(sim, entry.path)
        if st !== nothing
            for (field, value) in (st isa NamedTuple ? pairs(st) : (Symbol("") => st,)),
                (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
                add!(get_state(entry.path, address(field, name)), leaf, "state $(entry.path) $(address(field, name))")
            end
        end
    end
    for face in build_.structure.root_inputs
        value = signal(sim, "", face)
        for (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
            add!(get_input_face(address(face, name)), leaf, "root $(address(face, name))")
        end
    end
    err = try
        got = gather_reads(_compile_reads(reads(; selectors...), build_), sim.model.exec)
        for (label, g, e) in zip(labels, values(got), expected)
            isequal(g, e) || println("MISMATCH ", label, ": got ", g, " expected ", e)
        end
        println("checked ", length(expected), " leaves; all equal: ", all(isequal.(collect(values(got)), expected)))
        nothing
    catch err
        err
    end
    err === nothing || (println("REFUSED:"); for d in diagnostics(err); println("  ", message(d)); end)
    labels
end

sim = Simulation(Group((; e = Exotic(), s = ExoticS(), b = BareX());
                       input_wires = ("w" => "e/w", "nt" => "e/nt")); Δt_frame = 1//10, Δt_base = 1//10)
init!(sim, set(u = (w = (1.0, Inner(2.0, (3.0, 4.0))), nt = NTU((0.1, 0.2, 0.3)))))
labels = check_every_leaf(sim)
println(join(labels, "\n"))

# The modes store (m) and the nonfinite sweep's spelling of a bare x
println("m leaf names: ", leaf_names(typeof(m_init(BareX()))))
x_names = leaf_names(typeof(Redstone._keyed(SVector(1.0, 2.0), :x)))
println("nonfinite x names for a bare x: ", x_names)
for name in x_names
    v = try gather_reads(_compile_reads(reads(a = get_state("b", name)), sim.model.deployment.build), sim.model.exec).a catch err; sprint(showerror, err)[1:min(end, 300)] end
    println("  get_state(\"b\", \"$name\") -> ", v)
end
for name in leaf_names(typeof(m_init(BareX())))
    v = try gather_reads(_compile_reads(reads(a = get_mode("b", name)), sim.model.deployment.build), sim.model.exec).a catch err; sprint(showerror, err)[1:min(end, 300)] end
    println("  get_mode(\"b\", \"$name\") -> ", v)
end
end
