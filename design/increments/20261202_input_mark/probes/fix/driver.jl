# Fixer's mutant driver, adapted from the reviewer's: each mutant is a set of
# exact replacements, applied alone in a scratch copy, run on its routed runner
# under the gate's flags, then restored.
#   julia --startup-file=no driver.jl <copy dir> M18Tt M19 ...
const ROOT = ARGS[1]
const OUT = @__DIR__
const TIP_SCHEMA = read(joinpath(OUT, "descriptor_tip.json"), String)
const MUTANTS = Dict(
    "N13b" => ("DiscreteLQRTracker fetches the whole roster in y_feedthrough", ["library"],
               [("src/library.jl", "function y_feedthrough(c::DiscreteLQRTracker, (; s, u))\n    p = direct_parameters(c, u)",
                 "function y_feedthrough(c::DiscreteLQRTracker, (; s, u))\n    p = parameters(c, u)")]),
    "M18Tt" => ("the PID drops the mark on Tt alone", ["library"],
               [("src/library.jl", "map(name -> name in PID_INTEGRAL_PARAMETERS ?", "map(name -> name === :Ki ?")]),
    "M19" => ("the trackers drop the mark on z", ["library"],
              [("src/library.jl", "z = NoFeedthrough{SVector{NZ, Float64}}", "z = SVector{NZ, Float64}")]),
    "M20" => ("the trackers drop their integral parameters' marks", ["library"],
              [("src/library.jl", "NoFeedthrough{types[name]} : types[name]", "types[name] : types[name]")]),
    "N07" => ("classify_tier no longer refuses a NoFeedthrough under NoFeedthrough", ["build"],
              [("src/assembly.jl", "(_withholds(P) || _holds_marker(P)) &&", "_holds_marker(P) &&")]),
    "N01" => ("bundle_read_reason calls any y_feedthrough read of u no_feedthrough", ["build"],
              [("src/declare.jl", "family === :y_feedthrough && field === :u && !isempty(withheld) ?",
                "family === :y_feedthrough && field === :u ?")]),
    "N03" => ("invoke_probed drops the type check on the u arm", ["build"],
              [("src/declare.jl", "err.type === typeof(bundle.u) && err.field in withheld_faces(comp)",
                "err.field in withheld_faces(comp)")]),
    "N02" => ("_species drops the received-names check on the u arm", ["build"],
              [("src/model.jl", "collect(fieldnames(err.type)) == received) || return err",
                "true) || return err")]),
    "M06" => ("_species loses its withheld-face arm", ["build"],
              [("src/model.jl", "(family === :y_feedthrough && :u in legal_names && err.field in withheld &&",
                "(false && family === :y_feedthrough && :u in legal_names && err.field in withheld &&")]),
    "S05" => ("the schema reverted to the tip's PrimitiveFace", ["descriptor"],
              [("src/descriptor.json", nothing, TIP_SCHEMA)]),
)

summary_line(log) = (ls = filter(l -> occursin(r"tests did not pass|Test Summary|^\s+(build|library|descriptor|diagnostics)\s+\|", l), readlines(log)); isempty(ls) ? "no summary" : join(last(ls, 2), " / "))

for id in ARGS[2:end]
    label, files, edits = MUTANTS[id]
    originals = Dict(path => read(joinpath(ROOT, path), String) for (path, _, _) in edits)
    log = joinpath(OUT, "$id.log")
    try
        texts = copy(originals)
        for (path, old, new) in edits
            if old === nothing
                texts[path] = new
                continue
            end
            n = count(old, texts[path])
            n == 1 || error("$id: `$old` occurs $n times in $path")
            texts[path] = replace(texts[path], old => new)
        end
        for (path, text) in texts
            write(joinpath(ROOT, path), text)
        end
        cmd = Cmd(`julia -t auto --startup-file=no --check-bounds=yes --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl $files`;
                  env = merge(ENV, Dict("JULIA_LOAD_PATH" => "@")), dir = ROOT)
        elapsed = @elapsed status = open(log, "w") do io
            success(run(pipeline(ignorestatus(cmd); stdout = io, stderr = io)))
        end
        open(joinpath(OUT, "results.tsv"), "a") do io
            println(io, join((id, label, join(files, " "), status ? "SURVIVED" : "KILLED", round(Int, elapsed), summary_line(log)), '\t'))
        end
    finally
        for (path, text) in originals
            write(joinpath(ROOT, path), text)
        end
    end
end
