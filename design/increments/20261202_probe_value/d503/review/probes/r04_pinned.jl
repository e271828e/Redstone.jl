# Does `Pinned` on one consuming entry cure the lift's throw when the root input feeds two?
struct Fo{T}
    v::T
    Fo{T}(v) where {T} = T === Float64 ? new{T}(v) : throw(ArgumentError("Fo takes Float64 alone"))
end
struct Free{P} <: AbstractComponent end
x_init(::Free) = nothing
u_types(::Free{P}) where {P} = (q = P,)
y_types(::Free) = (s = Float64,)
y_feedthrough(::Free, _) = (s = 1.0,)
struct Pin{P} <: AbstractComponent end
x_init(::Pin) = nothing
u_types(::Pin{P}) where {P} = (q = Pinned{P},)
y_types(::Pin) = (s = Float64,)
y_feedthrough(::Pin, _) = (s = 1.0,)
catcherr(f) = try f(); nothing catch err; err end
two(a, b) = Group((; a = a, b = b); input_wires = ("in" => ("a/q", "b/q"),))
for (label, m) in (("free alone", Group((; a = Free{Fo{Float64}}()); input_wires = ("in" => "a/q",))),
                   ("pin alone", Group((; a = Pin{Fo{Float64}}()); input_wires = ("in" => "a/q",))),
                   ("free + pin", two(Free{Fo{Float64}}(), Pin{Fo{Float64}}())))
    r = catcherr(() -> build(m; activations = (Float64, ProbeDual)))
    println(label, " => ", r === nothing ? "builds" : first(split(sprint(showerror, r), '\n')))
end
