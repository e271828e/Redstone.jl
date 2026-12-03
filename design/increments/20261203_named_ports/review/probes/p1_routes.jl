# Charter bullet 1: the check at construction against every route.
# Run from the review worktree:
#   JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes --project=test -L test/repl.jl <this>
using Test
include(joinpath(pwd(), "test", "utils.jl"))
const L = Redstone.Library

function outcome(label, f)
    r = try
        v = f()
        "OK  -> $(typeof(v))"
    catch err
        "ERR -> $(typeof(err)): $(sprint(showerror, err) |> s -> first(s, 160))"
    end
    println(rpad(label, 52), r)
end

params = [
    ("count 2", 2), ("count 0", 0), ("count -1", -1), ("Int32(2)", Int32(2)), ("UInt8(2)", UInt8(2)),
    ("true (a Bool)", true), ("2.0", 2.0), ("()", ()), ("(:a,)", (:a,)), ("(:a, :b)", (:a, :b)),
    ("(:a, :a)", (:a, :a)), ("(:a, 1)", (:a, 1)), ("(1, 2)", (1, 2)), ("(1, :a)", (1, :a)),
    ("(\"a\", \"b\")", ("a", "b")), (":a (bare symbol)", :a), ("Tuple{} (a type)", Tuple{}),
    ("(:a, (:b,))", (:a, (:b,))), ("(Symbol(\"\"),)", (Symbol(""),)), ("(Symbol(\"a/b\"),)", (Symbol("a/b"),)),
    ("(:in1, :in1)", (:in1, :in1)), ("(:y, :u)", (:y, :u)),
]

for (label, P) in params
    println("== P = $label")
    outcome("  Junction{Float64,Float64,P}(+)", () -> Junction{Float64, Float64, P}(+))
    outcome("  Junction{Float64,Float64,P}(Float64) (Type fold)", () -> Junction{Float64, Float64, P}(Float64))
    outcome("  Junction{Float64,Float64,P,typeof(+)}(+)", () -> Junction{Float64, Float64, P, typeof(+)}(+))
    outcome("  SumJunction{Float64,P}()", () -> SumJunction{Float64, P}())
    outcome("  Or{P}()", () -> Or{P}())
    outcome("  And{P}()", () -> And{P}())
    outcome("  Pack{Float64,P}()", () -> Pack{Float64, P}())
    outcome("  Unpack{Float64,P}()", () -> Unpack{Float64, P}())
end

println("== Other routes")
outcome("Or{:armed}()", () -> Or{:armed}())
outcome("Pack{Float64,2,2}() (three params, no fold)", () -> Pack{Float64, 2, 2}())
outcome("Pack{Float64,(:h,:V),2}(pack)", () -> Pack{Float64, (:h, :V), 2}(L.pack))
outcome("Pack{Float64,(:h,:V),3}(pack) (disagree)", () -> Pack{Float64, (:h, :V), 3}(L.pack))
outcome("Pack{Float64,2,3}(pack) (disagree)", () -> Pack{Float64, 2, 3}(L.pack))
outcome("Pack{Float64,(:h,:V)}(pack)", () -> Pack{Float64, (:h, :V)}(L.pack))
outcome("Junction(+) bare", () -> Junction(+))
outcome("Junction{Float64}(+)", () -> Junction{Float64}(+))
outcome("Junction{Float64,Float64}(+)", () -> Junction{Float64, Float64}(+))
outcome("Unpack{Float64}()", () -> Unpack{Float64}())
outcome("Unpack()", () -> Unpack())
outcome("Unpack{Float64,0}.instance (singleton bypass)", () -> Unpack{Float64, 0}.instance)
outcome("SumJunction{Float64,(:a,:b)}(+) (fold given)", () -> SumJunction{Float64, (:a, :b)}(+))
outcome("SumJunction{Float64,(:a,:b)}(-) (other fold, alias type)", () -> SumJunction{Float64, (:a, :b)}(-))
outcome("convert(Junction{...,0,...}, j)", () -> convert(Junction{Float64, Float64, 0, typeof(+)}, SumJunction{Float64, 2}()))
println("== typeof checks")
println(typeof(Pack{Float64, (:h, :V)}()))
println(typeof(Pack{Float64, 2}()))
println(Pack{Float64, (:h, :V)}() isa Pack{Float64, (:h, :V)})
println("isconcretetype(Pack{Float64,2}) = ", isconcretetype(Pack{Float64, 2}))
println("isconcretetype(SumJunction{Float64,2}) = ", isconcretetype(SumJunction{Float64, 2}))
