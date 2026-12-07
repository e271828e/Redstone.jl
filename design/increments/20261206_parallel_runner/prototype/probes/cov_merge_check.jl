# Checks that CoverageTools merges the workers' .cov files into one count per line, summed across processes.
# Run with --project=<probes>/covenv from the worktree root after a driver run under --code-coverage=@.
using CoverageTools
covs = filter(endswith(".cov"), readdir("src"; join = true))
pids = unique(match(r"\.(\d+)\.cov$", c)[1] for c in covs)
println("src .cov files: ", length(covs), " from ", length(pids), " processes: ", join(pids, ", "))
by_file = Dict{String,Vector{String}}()
for c in covs
    push!(get!(by_file, replace(c, r"\.\d+\.cov$" => ""), String[]), c)
end
println("src files with .cov from every process: ", count(v -> length(v) == length(pids), values(by_file)), " of ", length(by_file))
counts(c) = [let s = strip(first(line, 9)); s == "-" ? nothing : parse(Int, s) end for line in eachline(c)]
results = process_folder("src")
function compare(results, by_file)
checked = 0; mismatched = 0; multi = 0
for fc in results
    files = get(by_file, fc.filename, String[])
    isempty(files) && continue
    per = counts.(files)
    for (i, merged) in enumerate(fc.coverage)
        vals = [p[i] for p in per if i <= length(p) && p[i] !== nothing]
        expected = isempty(vals) ? nothing : sum(vals)
        count(v -> v !== nothing && v > 0, vals) > 1 && (multi += 1)
        expected === nothing || merged == expected || (mismatched += 1; mismatched <= 5 && println("mismatch ", fc.filename, ":", i, " merged=", merged, " expected=", expected))
        checked += 1
    end
end
println("lines checked: $checked; lines run in more than one process: $multi; merged != sum of processes: $mismatched")
end
compare(results, by_file)
LCOV.writefile(joinpath(ARGS[1], "cov_probe_lcov.info"), results)
covered, total = get_summary(results)
println("lines covered $covered of $total")
