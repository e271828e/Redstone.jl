# An isbits store value that a cause refuses and that opens a misnamed field:
# Appendix C says it is not walked for names, so one IllegalStoreField alone.
include(joinpath(@__DIR__, "p01_defs.jl"))
struct OddChar
    var"x y"::Float64
    c::Char
end
@assert isbitstype(OddChar)
err = failure(() -> build(Group((; a = SStore(OddChar(1.0, 'a'))))))
for d in diagnostics(err)
    println(typeof(d).name.name, " ", message(d))
end
