# Does a parametric type with a field that is not concrete reach the structure
# step's walk clause and crash there, before placement can refuse it?
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, u_types, y_types, y_feedthrough, y_state, x_deriv, build,
                 diagnostics, DiagnosticError, Group, Pinned, leaf_types
fail(f) = try f(); nothing catch err; err end
show_diags(label, f) = (err = fail(f);
    println(label, " => ", err === nothing ? "builds" :
            err isa DiagnosticError ? [(nameof(typeof(d)), [n => getfield(d, n) for n in fieldnames(typeof(d))
                                          if n in (:site, :face, :name, :leaf, :reason, :position, :declared)])
                                       for d in diagnostics(err)] :
            sprint(showerror, err)[1:min(end, 400)]))
struct Opt{T}
    a::T
    v::Union{Nothing,T}
end
struct AbsOpt{T}
    a::T
    r::Real
end
for (label, P) in (("Opt", Opt), ("AbsOpt", AbsOpt))
    S = P{Float64}
    src = Symbol(label, :Out); dst = Symbol(label, :In)
    @eval begin
        struct $src <: AbstractComponent end
        x_init(::$src) = (x = 0.0,)
        x_deriv(::$src, (; x)) = (x = 1.0,)
        y_types(::$src) = (o = $S,)
        y_state(::$src, (; x)) = (o = $P(x.x, x.x),)
        struct $dst <: AbstractComponent end
        x_init(::$dst) = nothing
        u_types(::$dst) = (q = Pinned{$S},)
        y_types(::$dst) = (s = Float64,)
        y_feedthrough(::$dst, (; u)) = (s = u.q.a,)
    end
    show_diags("$label walked into pinned", () -> build(Group((; a = eval(src)(), b = eval(dst)());
                                                              local_wires = ("a/o" => "b/q",))))
    show_diags("$label leaf_types", () -> leaf_types(S))
end
