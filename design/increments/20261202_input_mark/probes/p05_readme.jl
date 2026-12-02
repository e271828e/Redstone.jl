# Successor probe: the README's quick start, run, its refusal compared with the printed one.
text = read("README.md", String)
blocks = filter(b -> !occursin("Pkg", b), [m[1] for m in eachmatch(r"```julia\n(.*?)```"s, text)])
module QS end
for b in blocks
    Base.include_string(QS, b)
end
err = try Base.invokelatest(QS.build, Base.invokelatest(QS.loop, "power")); nothing catch e; e end
shown = sprint(showerror, err)
printed = only(filter(startswith("  AlgebraicCycle: "), readlines("README.md")))
println(occursin(printed, shown) ? "README matches the run" : "MISMATCH:\n" * shown)
