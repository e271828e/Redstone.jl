# `_condition`'s result type over every combination of deadzone and expo, data types and levels.
using Redstone
const C = Redstone._condition
params = Any[nothing, 0.1, 0.1f0, 1 // 10]
datas = Any[Int, Int32, Bool, Float16, Float32, Float64, BigFloat, Rational{Int}]
levels = (-1.7, -1.0, -0.55, -0.05, 0.0, 0.05, 0.55, 1.0, 1.7)
bad = 0; total = 0; notes = Set{String}()
for dz in params, ex in params, D in datas, level in levels
    D <: Integer && !isinteger(level) && continue
    D === Bool && !(level in (0.0, 1.0)) && continue
    value = D <: Rational ? rationalize(Int, level) : D(level)
    entry = (face = "a", deadzone = dz, expo = ex)
    entry = NamedTuple(k => v for (k, v) in pairs(entry) if v !== nothing)
    got = try
        C(value, entry)
    catch err
        push!(notes, "THROWS $(typeof(err)) for $D, dz=$(repr(dz)), ex=$(repr(ex))"); continue
    end
    global total += 1
    expected = (dz === nothing && ex === nothing) ? typeof(value) : typeof(float(value))
    if typeof(got) !== expected
        global bad += 1
        push!(notes, "$D dz=$(repr(dz)) ex=$(repr(ex)) level=$level -> $(typeof(got)), expected $expected")
    end
    # The docstring's claim: a value keeps its datum field's type unless an integer under a parameter.
    claim = (dz === nothing && ex === nothing) || !(D <: Integer) ? typeof(value) : :float
    claim === :float || typeof(got) === claim || push!(notes, "DOCSTRING CLAIM FALSE: $D under dz=$(repr(dz)) ex=$(repr(ex)) -> $(typeof(got))")
end
println("calls ", total, ", result type not float(value)'s ", bad)
foreach(println, sort(collect(notes)))
