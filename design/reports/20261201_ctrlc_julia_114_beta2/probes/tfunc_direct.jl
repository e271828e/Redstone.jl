# The compiler's field-read rule, called directly on a NamedTuple type whose names
# are a free type variable: once on the plain type, once on a partially known value
# of it. Then how inference types the constructor's result on this Julia.
#   julia --startup-file=no tfunc_direct.jl
const C = Base.Compiler
𝕃 = C.typeinf_lattice(C.NativeInterpreter())
T = NamedTuple{N, Tuple{Float64, Float64}} where N
fields = Any[Float64, C.Const(1.0)]
ps = VERSION < v"1.14-" ? C.PartialStruct(𝕃, T, fields) :
                          C.PartialStruct(𝕃, T, Union{Nothing,Bool}[false, false], fields)
println("VERSION ", VERSION)
println("field index of :d1 in the unwrapped type: ", C._getfield_fieldindex(Base.unwrap_unionall(T), C.Const(:d1)))
println("getfield_tfunc on the plain type:         ", C.getfield_tfunc(𝕃, T, C.Const(:d1)))
println("getfield_tfunc on the PartialStruct:      ", C.getfield_tfunc(𝕃, ps, C.Const(:d1)))
build(names) = NamedTuple{names}((rand(), 1.0))
println("inference types the constructor's result: ", only(Base.code_typed(build, (Tuple{Symbol,Symbol},); optimize = false))[1].ssavaluetypes[end-1])
