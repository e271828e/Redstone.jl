#!/usr/bin/env julia
#
# Row-citation checker for the design document and its companions (rewrite plan
# P0.3). Complements check_refs.jl, which owns `§` citations and anchors and
# declares `row N` out of scope.
#
# Two checks:
#
#   1. Validity — every `D-nnn` / `D-nnn–D-mmm` entry citation, and every
#      citation still in the retired `row N` / `rows N–M` / `rows N and M`
#      spelling, in every scanned file, names an entry that exists in
#      log.md (`### D-nnn` headings; D-nnn preserves the
#      retired table's row N). Pass B swept the corpus to the `D-nnn` form, so
#      a surviving `row N` is a regression and fails the run — the retired
#      spelling stays parsed only so the report can name it.
#   2. Coverage (design document only) — the set of rows design.md cites must be a
#      superset of the committed baseline tools/row_baseline.txt. Phase 2 may
#      consolidate duplicate citations of a row, but a row dropping out of the
#      design document entirely means an argument lost its pointer. Rows newly cited are
#      reported, not errors. After an approved change to the covered set, run
#      with --rebaseline to regenerate the file.
#
# The validity check also runs over every `.jl` file of the source
# (`sourcefiles` in slugs.jl), for `D-nnn` alone: a comment there may count a
# matrix's rows, so the retired spelling is not looked for.
#
# Usage:  julia design/tools/check_rows.jl [--rebaseline]
# Exits nonzero if a citation dangles or the design document's coverage shrank.

include(joinpath(@__DIR__, "slugs.jl"))

const DESIGN = normpath(joinpath(@__DIR__, ".."))
const DOCUMENT = "design.md"
const DECISIONS = "log.md"
const BASELINE = joinpath(@__DIR__, "row_baseline.txt")

const FILES = [DOCUMENT,
               DECISIONS,   # rows cite each other; those pointers dangle too
               "rules/code_rules.md", # the code rules and the work order: plain
               "pending.md",          # citations, never linkified
               "companions/event_visibility_walkthrough.md",
               "companions/inbound_periphery_walkthrough.md",
               "companions/trim_environment_walkthrough.md",
               "companions/frozen_discrete_walkthrough.md",
               "companions/linearization_walkthrough.md",
               "companions/handle_walk_walkthrough.md",
               "companions/localization_validation_walkthrough.md",
               "companions/step_walkthrough.md",
               "companions/migration_outline.md",
               "companions/flight_case_studies.md",
               "companions/library_inventory.md",
               "companions/examples_inventory.md",
               "companions/longitudinal_aircraft.md",
               "companions/limited_integrator_variants.md",
               "companions/pid_anti_windup.md",
               "companions/lqr_tracker.md",
               "companions/feedthrough_table.md",
               "companions/linear_systems.md",
               "companions/bits_only_signals.md",
               "companions/store_at_rest_walkthrough.md",
               "companions/fused_evaluation_lineage.md",
               "companions/dual_model_uses.md",
               "companions/time_quantities.md",
               "increments/roadmap_api_audit.md",
               "increments/roadmap_publication_garbage.md",
               "increments/roadmap_input_feedthrough.md",
               "increments/roadmap_test_suite.md",
               "increments/roadmap_user_guide.md"]

# One citation group: "row 80", "rows 185–187", "rows 7 and 37", "rows 33, 34
# and 55". The inner token is a number or an (en- or hyphen-dashed) range.
const GROUP = r"\brows?\s+(\d+(?:\s*[–-]\s*\d+)?(?:(?:,\s*|,?\s+and\s+)\d+(?:\s*[–-]\s*\d+)?)*)"
const TOKEN = r"(\d+)(?:\s*[–-]\s*(\d+))?"

# Entry citations in the post-table format: "D-037", "D-166–D-168".
const DGROUP = r"\bD-(\d+)(?:\s*[–-]\s*D-(\d+))?"

# linkify.jl links a range's endpoints, leaving the dash between two reference
# links; unwrapping them first is what keeps `D-166–D-168` reading as the range
# it is, so a range's interior entries still count as cited.
const LINKED = r"\[(D-\d+)\]\[d-\d+\]"

"All row numbers cited by one group match, ranges expanded."
function expand(group::AbstractString)
    out = Int[]
    for m in eachmatch(TOKEN, group)
        lo = parse(Int, m[1])
        hi = m[2] === nothing ? lo : parse(Int, m[2])
        lo <= hi || error("descending range \"$(m.match)\"")
        append!(out, lo:hi)
    end
    return out
end

"Row numbers defined by the decision log's entry headings."
function definedrows()
    rows = Set{Int}()
    for line in eachline(joinpath(DESIGN, DECISIONS))
        m = match(r"^### D-(\d+) — ", line)
        m === nothing || push!(rows, parse(Int, m[1]))
    end
    isempty(rows) && error("no entry headings found in $DECISIONS")
    return rows
end

"""
Check the `D-nnn` citations on one line, ranges expanded, adding each to `cited`
and each that names no entry to `bad`. Returns how many the line holds.
"""
function entries!(bad, cited, defined, file, lineno, line)
    n = 0
    for g in eachmatch(DGROUP, line)
        lo = parse(Int, g[1])
        hi = g[2] === nothing ? lo : parse(Int, g[2])
        lo <= hi || error("descending range \"$(g.match)\" at $file:$lineno")
        for r in lo:hi
            n += 1
            push!(cited, r)
            r in defined || push!(bad, (file, lineno, "D-$r"))
        end
    end
    return n
end

function main(rebaseline::Bool)
    defined = definedrows()
    println("decision log: ", length(defined), " rows (max ", maximum(defined), ")")

    bad = Tuple{String,Int,String}[]
    legacy = Tuple{String,Int,String}[]
    cited_by_document = Set{Int}()
    for file in FILES
        path = joinpath(DESIGN, file)
        cited = Set{Int}()
        n = 0
        for (lineno, rawline) in enumerate(eachline(path))
            line = replace(rawline, LINKED => s"\1")
            for g in eachmatch(GROUP, line)
                push!(legacy, (file, lineno, g.match))
                for r in expand(g[1])
                    n += 1
                    push!(cited, r)
                    r in defined || push!(bad, (file, lineno, "row $r"))
                end
            end
            n += entries!(bad, cited, defined, file, lineno, line)
        end
        # The per-line pass cannot see a retired spelling split across a line
        # break ("rows\n106–107"); this whole-file pass catches exactly those —
        # matches containing a newline, everything else being already counted.
        whole = replace(read(path, String), LINKED => s"\1")
        for g in eachmatch(GROUP, whole)
            occursin('\n', g.match) || continue
            lineno = count(==(UInt8('\n')), codeunits(whole)[1:g.offset-1]) + 1
            push!(legacy, (file, lineno, replace(g.match, r"\s+" => " ")))
            for r in expand(g[1])
                n += 1
                push!(cited, r)
                r in defined || push!(bad, (file, lineno, "row $r"))
            end
        end
        file == DOCUMENT && (cited_by_document = cited)
        println("  ", rpad(file, 42), lpad(n, 4), " citations, ",
                lpad(length(cited), 3), " distinct rows")
    end

    source = sourcefiles(DESIGN)
    sourcecited = Set{Int}()
    ns = 0
    for file in source, (lineno, rawline) in enumerate(eachline(joinpath(DESIGN, file)))
        ns += entries!(bad, sourcecited, defined, file, lineno, replace(rawline, LINKED => s"\1"))
    end
    println("  ", rpad("source, $(length(source)) .jl files", 42), lpad(ns, 4), " citations, ",
            lpad(length(sourcecited), 3), " distinct rows")

    if rebaseline
        write(BASELINE, join(sort(collect(cited_by_document)), "\n") * "\n")
        println("baseline regenerated: ", length(cited_by_document), " rows")
    elseif isfile(BASELINE)
        baseline = Set(parse(Int, l) for l in eachline(BASELINE) if !isempty(l))
        lost = sort(collect(setdiff(baseline, cited_by_document)))
        gained = sort(collect(setdiff(cited_by_document, baseline)))
        isempty(gained) || println("newly cited by the design document (fine): ", gained)
        if !isempty(lost)
            println("COVERAGE SHRANK — rows no longer cited by the design document: ", lost)
            return 1
        end
    else
        println("no baseline (", BASELINE, ") — run with --rebaseline to create it")
    end

    if !isempty(legacy)
        println("\nRETIRED SPELLING (", length(legacy),
                ") — Pass B converted these to `D-nnn`; re-run tools/sweep_rows.jl:")
        for (file, lineno, tok) in legacy
            println("  $file:$lineno: $tok")
        end
    end

    if isempty(bad) && isempty(legacy)
        println("OK — every decision citation names an existing entry.")
        return 0
    end
    if !isempty(bad)
        println("\nDANGLING (", length(bad), "):")
        for (file, lineno, tok) in bad
            println("  $file:$lineno: $tok")
        end
    end
    return 1
end

exit(main("--rebaseline" in ARGS))
