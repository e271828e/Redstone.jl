# Verify F2's fix: a transparent NamedTuple field var"a/b" is refused; an identifier-named
# transparent field still builds with its rate sugar. Run from the worktree with --project=test.
module PF2
include(joinpath(pwd(), "test", "repl.jl"))
failure(f) = try f(); nothing catch err; err end
struct SlashTrans{U} <: AbstractComponent; var"a/b"::U; end
local_wires(::SlashTrans) = ()
transparent_container(::SlashTrans) = Symbol("a/b")
sample_times(::SlashTrans) = (var"a/b" = Relative(2),)
err = failure(() -> build(SlashTrans((x = TickCounter(),))))
for d in diagnostics(err)
    println("var\"a/b\": ", nameof(typeof(d)), " ", (d.path, d.site, d.name, d.declaration))
    println("  ", message(d))
end
struct GoodTrans{U} <: AbstractComponent; units::U; end
local_wires(::GoodTrans) = ()
transparent_container(::GoodTrans) = :units
sample_times(::GoodTrans) = (units = Relative(2),)
b = build(GoodTrans((x = TickCounter(), y = TickCounter())))
println("identifier-named transparent field: built, paths ", [c.path for c in b.structure.components])
struct WrongKey{U} <: AbstractComponent; units::U; end
local_wires(::WrongKey) = ()
transparent_container(::WrongKey) = :units
sample_times(::WrongKey) = (unitz = Relative(2),)
err2 = failure(() -> build(WrongKey((x = TickCounter(),))))
println("misspelled sugar key: ", [(nameof(typeof(d)), getfield(d, :reason)) for d in diagnostics(err2)])
end
