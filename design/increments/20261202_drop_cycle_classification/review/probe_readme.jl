# Runs the README's quick-start block as written, then compares `build(loop("power"))`'s
# printed error with the README's printed block, line by line.
readme = read(joinpath(ARGS[1], "README.md"), String)
blocks = [m.captures[1] for m in eachmatch(r"```julia\n(.*?)```"s, readme)]
quick = only(b for b in blocks if occursin("loop(feedback)", b))
include_string(Main, quick)
printed = only(m.captures[1] for m in eachmatch(r"```\njulia> build\(loop\(\"power\"\)\)\n(.*?)```"s, readme))
err = try build(loop("power")); nothing catch e; e end
actual = "ERROR: " * sprint(showerror, err) * "\n"
println(actual == printed ? "README block MATCHES the run" : "MISMATCH\n--- readme\n$printed--- run\n$actual")
println("signal y = ", signal(sim, "plant", :y), "  state = ", state(sim, "plant"))
