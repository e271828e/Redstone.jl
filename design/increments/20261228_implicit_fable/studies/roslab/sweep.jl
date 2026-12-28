include("common.jl")
done = isfile("results.csv") ? Set(join(split(l, ",")[[1, 3, 4, 5]], ",") for l in eachline("results.csv")) : Set{String}()
jobs = []
for Q in allprobs
    P, ref = loadref(Q.name)
    V = Pair{String,NamedTuple}["exact" => (;), "soft" => (; jac=P.soft), "couple" => (; jac=P.couple), "stiff" => (; jac=P.stiff),
         "fd" => (; jac=:fd), "ft0" => (; ft=:zero), "age2" => (; age=2), "age5" => (; age=5), "age20" => (; age=20), "ageinf" => (; age=typemax(Int)),
         "ctrlI" => (; ctrl=:I), "ctrlG" => (; ctrl=:G), "ctrlPKG" => (; ctrl=:PKG)]
    for T in M.METHODS, (rt, at) in TOLS, (v, kw) in V
        v == "ft0" && !P.timedep && continue
        v in ("soft", "couple", "stiff") && isempty(getfield(P, Symbol(v))) && continue
        join((P.name, T.name, rt, v), ",") in done && continue      # restarts keep the rows written
        push!(jobs, (P, ref, T, rt, at, v, kw))
    end
end
sort!(jobs; by = j -> -length(j[1].x0))
println(length(jobs), " runs")
io = open("results.csv", "a"); isempty(done) && println(io, HEAD); lk = ReentrantLock()
@time Threads.@threads :greedy for i in eachindex(jobs)
    P, ref, T, rt, at, v, kw = jobs[i]
    s, e = try runone(P, ref, T, rt, at; kw...) catch ex; (M.Stats(status=:threw), NaN) end
    lock(lk) do; println(io, row(P, T, rt, v, s, e)); i % 50 == 0 && flush(io); end
end
close(io)
