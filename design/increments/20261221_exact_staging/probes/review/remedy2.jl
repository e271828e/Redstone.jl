# Each staging mismatch's remedy, and whether the cast it names succeeds.
using Redstone, StaticArrays, ForwardDiff
import Redstone: message, EntryTypeMismatch
@enum Gear down up
cases = Any[
    (4, Float64), (1.5f0, Float64), (true, Float64), (1 // 3, Float64), (big"1.5", Float64),
    (1.0, Int), (1.5, Int), (1.0e20, Int), (NaN, Int), (2, Bool), (0.5, Bool), (2^40, Int32),
    (0.1, Float32), (1.0, ComplexF64), (1.0 + 2.0im, Float64),
    (SVector(1.0f0, 2.0f0, 3.0f0), SVector{3,Float64}), (SVector(1.0, 2.0), SVector{3,Float64}),
    ((1.0, 2.0, 3.0), SVector{3,Float64}), ([1.0, 2.0, 3.0], SVector{3,Float64}),
    (1, Gear), (up, Int), ("high", Float64), (Some(1.0), Float64), (nothing, Float64),
    (4.0, Float64),
    (pi, Float64), (big(10)^400, Float64), (big(1)/3, Float64), (1.0e10, Float16), (Int8(3), Float32),
    (ForwardDiff.Dual(1.0, 1.0), Float64), (SVector(1.0f0, 2.0f0), SVector{2,Float64}), (1.0, Int),
]
for (value, declared) in cases
    text = message(EntryTypeMismatch(:a, value, declared))
    remedy = split(text, " — "; limit = 2)[end]
    cast = match(r"write the cast, `(.*)`", text)
    outcome = if cast === nothing
        "no cast named"
    else
        expr = replace(cast.captures[1], "value" => "VALUE")
        global VALUE = value
        try
            got = eval(Meta.parse(expr))
            typeof(got) === declared ? "cast ok -> $(repr(got))" : "cast gives $(typeof(got))"
        catch err
            "CAST THROWS $(typeof(err))"
        end
    end
    println(rpad("$(repr(value))::$(typeof(value)) -> $declared", 58), " | ", outcome, " | ", remedy)
end
