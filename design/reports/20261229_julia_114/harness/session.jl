# session.jl: compile time of a first session, alone, beside the stand-ins and beside packages.
using Test
include(joinpath(pwd(), "test", "test_precompile.jl"))
println("## Julia ", VERSION)
const PLAIN = replace(DECLARE_THEN_SESSION, PACKAGE_METHODS => "", r"(?m)^(Base\.promote_rule|\(::Type\{T\}\)\(::CountLike|Base\.convert\(::Type\{T\}, ::CountLike|Base\.:\(:\)|Base\.:>=).*$" => "")
occursin("CountLike", PLAIN) && error("a stand-in is left")
timed(script) = "Base.cumulative_compile_timing(true)\nusing Redstone\n" * script * "\nprint(\"\\nCT=\", Base.cumulative_compile_time_ns()[1] / 1e9)"
function seconds(script)
    out = read(`$(fresh_julia()) -e $(timed(script))`, String)
    round(parse(Float64, last(split(out, "CT="))); digits = 3)
end
# The stand-ins' own compile time, their definitions alone.
cases = ["session alone" => PLAIN, "session beside the stand-ins" => DECLARE_THEN_SESSION,
         "definitions alone" => DECLARATIONS, "definitions and stand-ins" => DECLARATIONS * PACKAGE_METHODS]
values = Dict(label => Float64[] for (label, _) in cases)
for _ in 1:4, (label, script) in cases; push!(values[label], seconds(script)); end
for (label, _) in cases
    v = sort(values[label]); println(rpad(label, 32), "median ", (v[2] + v[3]) / 2, "  range ", v[1], " to ", v[end])
end
