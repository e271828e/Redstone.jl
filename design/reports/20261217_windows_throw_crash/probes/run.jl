julia = joinpath(Sys.BINDIR, Base.julia_exename())
for (name, flags) in (("plain", ``), ("handler", `-L $(joinpath(@__DIR__, "handler.jl"))`)), k in 1:4
    out = IOBuffer(); t = time()
    p = run(pipeline(ignorestatus(`$julia -t 4 --startup-file=no $flags $(joinpath(@__DIR__, "mwe.jl"))`); stdout = out, stderr = out))
    println("MWE $VERSION $name $k: exit 0x", string(UInt32(p.exitcode & 0xffffffff); base = 16), " after ", round(Int, time() - t), " s | ", replace(strip(String(take!(out))), r"\s*\n\s*" => " / "))
    flush(stdout)
end
