# Probe at 4a7e0a23: what placement does today with abstract port types,
# abstract fields, and a non-isbits u_types entry fed by a wire.
using Redstone, StaticArrays
import Redstone: AbstractComponent, x_init, s_init, u_types, y_types, y_state, y_feedthrough,
                 build, diagnostics, DiagnosticError, Group
fail(f) = try f(); nothing catch err; err end
show_diags(label, f) = (err = fail(f);
    println(label, " => ", err === nothing ? "builds" :
            err isa DiagnosticError ? [(typeof(d).name.name, getfield.(Ref(d), filter(n -> n in (:site, :name, :reason, :position, :declared), fieldnames(typeof(d))))) for d in diagnostics(err)] :
            sprint(showerror, err)[1:min(end, 300)]))

struct Emit{P} <: AbstractComponent; v::Any; end
x_init(::Emit) = nothing
y_types(::Emit{P}) where {P} = (o = P,)
y_feedthrough(e::Emit, _) = (o = e.v,)
struct Take{P} <: AbstractComponent end
x_init(::Take) = nothing
u_types(::Take{P}) where {P} = (q = P,)
y_types(::Take) = (s = Float64,)
y_feedthrough(::Take, _) = (s = 1.0,)
struct AbsField; x::Real; end
struct UnionField; x::Union{Nothing,Float64}; end

show_diags("abstract port Real", () -> build(Group((; a = Emit{Real}(1.0)))))
show_diags("port Union{Nothing,Float64}", () -> build(Group((; a = Emit{Union{Nothing,Float64}}(1.0)))))
show_diags("port AbsField", () -> build(Group((; a = Emit{AbsField}(AbsField(1.0))))))
show_diags("port UnionField", () -> build(Group((; a = Emit{UnionField}(UnionField(1.0))))))
show_diags("u_types Vector fed Vector", () -> build(Group((; a = Emit{Vector{Float64}}([1.0]), b = Take{Vector{Float64}}()); local_wires = ("a/o" => "b/q",))))
show_diags("u_types Vector fed Float64", () -> build(Group((; a = Emit{Float64}(1.0), b = Take{Vector{Float64}}()); local_wires = ("a/o" => "b/q",))))
show_diags("root UnionField", () -> build(Group((; b = Take{UnionField}()); input_wires = ("in" => "b/q",))))
show_diags("root Symbol", () -> build(Group((; b = Take{Symbol}()); input_wires = ("in" => "b/q",))))
println("ismutabletype(BigFloat)=", ismutabletype(BigFloat), " fields=", fieldtypes(BigFloat))
println("ismutabletype(BigInt)=", ismutabletype(BigInt))
println("Rational{BigInt} fields=", fieldtypes(Rational{BigInt}))
f = let k = 2.0; x -> k * x; end
println("closure isbits=", isbitstype(typeof(f)), " mutable=", ismutabletype(typeof(f)))
