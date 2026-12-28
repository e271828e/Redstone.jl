# With the argument `ulps=n` the probe's least length is `n` ulps of the clock, for the one of the source.
if any(startswith("ulps="), ARGS)
    n = parse(Float64, last(split(only(filter(startswith("ulps="), ARGS)), '=')))
    source = read(joinpath(pkgdir(Redstone), "src", "model.jl"), String)
    code = source[first(findfirst("@noinline function _start_stepper!", source)):end]
    code = code[1:last(findfirst("\nend\n", code))]
    @assert occursin("    ulp = eps(", code)
    Redstone.eval(Meta.parse(replace(code, "    ulp = eps(" => "    ulp = $n * eps(")))
end
