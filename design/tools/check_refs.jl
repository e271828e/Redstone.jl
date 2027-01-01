#!/usr/bin/env julia
#
# Cross-reference checker for the design document and its companion files.
#
# Four checks, all over design.md and every file in `ROSTER` below, and the first
# also over every `.jl` file of the source (`sourcefiles` in slugs.jl):
#
#   1. Citations — every `§N` / `§N.M` / `§X.N` / `Appendix X` names a heading
#      that exists in design.md. Citations inside fenced code blocks, code spans
#      and headings count too: the phase-2/3 sweeps rewrote them, and
#      log.md keeps all of its citations plain by design.
#   2. Anchors — every markdown link target (`#slug` in-file, `design.md#slug` or
#      `log.md#slug` cross-file, `../` prefixed from a companion)
#      resolves to a real heading anchor. In-file anchors are checked against the
#      file's own headings, which is what keeps the companions' self-references
#      (a walkthrough citing its own `§N`) honest.
#   3. Reference links (Phase 1.1 form, `[§9.4][s9-4]` + a generated definitions
#      block) — every label used outside code has a definition in the same file,
#      every definition's target resolves like an inline anchor, and every
#      definition is used (an unused one means the block is stale: re-run
#      linkify.jl). Labels are `s`- or `d`-prefixed by construction, and fenced
#      code is skipped, so array indexing in sketches never reads as a reference
#      link.
#   4. Source links — every link to a `.jl` file, `[`name`](../src/file.jl)`, names a
#      file that exists and a definition that it holds, and carries no line number.
#
# Plus one advisory, not an error: in the walkthroughs — the companions that cite
# their own numbered sections — a link labelled `§N` that points at the design
# document while the walkthrough itself has a section `N`. Often legitimate (the
# design document is usually what is meant), but it is the shape a mis-resolved self-reference takes, so the
# set is printed and any growth in it deserves a look. Current known set, all
# hand-verified as correct: companions/event_visibility_walkthrough.md l.20
# (§7). Anything beyond that line is new and needs the same hand check.
#
# Decision citations are ordinary links after the Pass B sweep — `D-037` is a
# `[D-037][d-037]` reference resolving into log.md — so checks 2
# and 3 cover them with no special case. check_rows.jl remains the guard on
# citation *existence* for both the `D-nnn` and the retired `row N` spellings.
#
# Usage:  julia design/tools/check_refs.jl
# Exits nonzero if anything dangles, or if the roster names a file that is not
# on disk — an absent file is an unchecked one, never a pass.

include(joinpath(@__DIR__, "slugs.jl"))

const DESIGN = normpath(joinpath(@__DIR__, ".."))
# Every file name below is relative to DESIGN, `companions/` included, so a
# link target is resolved against the citing file's own directory before it is
# compared (`resolve` in slugs.jl).
const DOCUMENT = "design.md"
const DECISIONS = "log.md"

# Every file scanned besides `design.md`, which the loop below splices on. This
# is the checked-file roster, not the `companions/` taxonomy: `log.md`,
# `rules/code_rules.md` and `pending.md` are members because
# their own citations can dangle, and dropping one silently unchecks that
# whole file.
# `log.md` is also `DECISIONS` above, in the other role — the anchor pool
# a link *into* the log resolves against.
const ROSTER = [DECISIONS,
                # The code rules. Checked here and in
                # check_rows.jl, but deliberately out of linkify.jl's roster,
                # which rewrites log.md and the companions
                # besides design.md: their citations stay plain.
                "rules/code_rules.md",
                "pending.md",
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
                "companions/store_at_rest_walkthrough.md",
                "companions/pid_anti_windup.md",
                "companions/lqr_tracker.md",
                "companions/feedthrough_table.md",
                "companions/linear_systems.md",
                "companions/bits_only_signals.md",
                "companions/fused_evaluation_lineage.md",
                "companions/dual_model_uses.md",
                "companions/time_quantities.md",
                "increments/roadmap_api_audit.md",
                "increments/roadmap_publication_garbage.md",
                "increments/roadmap_input_feedthrough.md",
                "increments/roadmap_test_suite.md",
                "increments/roadmap_user_guide.md"]

# The companions that cite their own numbered sections (see the advisory above).
const SELF_CITING = ["companions/event_visibility_walkthrough.md",
                     "companions/inbound_periphery_walkthrough.md"]

const CITATION = r"§([A-D]|\d+)(?:\.(\d+))?|Appendix ([A-D])(?![\w–—-])"
const ANCHOR = r"\]\(([^)#]*)#([^)]+)\)"
const LABELLED = r"\[§(\d+)\](?:\(([^)#]*)#|\[)"
const SOURCELINK = r"\[([^\]]*)\]\(([^)#\s]*\.jl)(#[^)]*)?\)"
const REFUSE = r"\]\[(s[A-D0-9][A-Za-z0-9-]*|d-\d+)\]"
const REFDEF = r"^\[(s[A-D0-9][A-Za-z0-9-]*|d-\d+)\]:\s*(\S*)#(\S+)\s*$"

"Explicit HTML anchor ids in a file (`<a id=\"…\">` — the glossary's g- anchors),
which are link targets exactly like heading slugs."
htmlids(path) = Set(m[1] for line in eachline(path)
                    for m in eachmatch(r"<a id=\"([^\"]+)\">", line))

"What is wrong with a link to a source file found in `file`, or `nothing`."
function sourcelink_fault(text, dest, line, file)
    line === nothing || return "a source link carries no line number"
    path = normpath(joinpath(DESIGN, dirname(file), dest))
    isfile(path) || return "no such source file"
    name = match(r"^`([^`]+)`$", text)
    name === nothing && return "a source link's text is a name in code font"
    source = read(path, String)
    escaped = "\\Q" * name[1] * "\\E(?![\\w!])"
    occursin(Regex("(?:\\b(?:struct|type|function|macro|const)|@enum)\\s+(?:\\w+\\.)*" * escaped), source) ||
        occursin(Regex("^(?:@\\w+\\s+)*(?:\\w+\\.)*" * escaped * "(?:\\{[^}\\n]*\\})?\\(", "m"), source) ||
        return "the file does not define the name"
    return nothing
end

function main()
    hs = headings(joinpath(DESIGN, DOCUMENT))
    numbers = keys(targets(hs))
    slugs = union(Set(h.slug for h in hs), htmlids(joinpath(DESIGN, DOCUMENT)))
    logslugs = union(Set(h.slug for h in headings(joinpath(DESIGN, DECISIONS))),
                     htmlids(joinpath(DESIGN, DECISIONS)))
    dup = collisions(hs)

    "Anchors a link destination may name, or `nothing` if it names no known file."
    function anchors(dest, file, own)
        dest == "" && return own
        target = resolve(dest, file)
        target == file ? own :
        target == DOCUMENT ? slugs :
        target == DECISIONS ? logslugs : nothing
    end

    println("outline of $DOCUMENT: ", length(numbers), " citable headings (",
            count(h -> startswith(h.text, "Part "), hs), " parts, ",
            count(n -> !occursin('.', n), numbers), " chapters/appendices, ",
            count(n -> occursin('.', n), numbers), " sections)")
    isempty(dup) || println("  slug suffixes in use: ", dup)

    bad = Tuple{String,Int,String,String}[]

    "Check the section citations on one line, returning how many it holds."
    function cite!(bad, file, lineno, line)
        n = 0
        for m in eachmatch(CITATION, line)
            n += 1
            id = m[3] !== nothing ? m[3] :
                 m[2] === nothing ? m[1] : "$(m[1]).$(m[2])"
            id in numbers || push!(bad, (file, lineno, m.match, "unknown section"))
        end
        return n
    end

    ambiguous = Tuple{String,Int,String}[]
    absent = String[]
    tc = ta = tr = 0
    for file in [DOCUMENT; ROSTER]
        path = joinpath(DESIGN, file)
        if !isfile(path)
            # Not fatal to the rest of the run — a reorganisation may leave the
            # roster one commit ahead of the tree — but never silent: an absent
            # file is an unchecked file, and a typo here would otherwise report
            # OK forever.
            push!(absent, file)
            println("  skipped (absent): ", file)
            continue
        end
        ownhs = headings(path)
        own = union(Set(h.slug for h in ownhs), htmlids(path))
        ownnums = file in SELF_CITING ?
                  Set(h.number for h in ownhs
                      if h.number !== nothing && !occursin('.', h.number)) :
                  Set{String}()
        nc = na = nr = 0
        defs = Dict{String,Tuple{Int,String,String}}()   # label => (lineno, dest, slug)
        uses = Dict{String,Int}()                        # label => first-use line
        infence = false
        for (lineno, line) in enumerate(eachline(path))
            startswith(line, "```") && (infence = !infence)
            nc += cite!(bad, file, lineno, line)
            for m in eachmatch(ANCHOR, line)
                na += 1
                dest, slug = m[1], m[2]
                pool = anchors(dest, file, own)
                if pool === nothing
                    push!(bad, (file, lineno, m.match, "unknown link destination"))
                elseif !(slug in pool)
                    push!(bad, (file, lineno, m.match, "unknown anchor"))
                end
            end
            for m in eachmatch(SOURCELINK, infence ? "" : line)
                fault = sourcelink_fault(m[1], m[2], m[3], file)
                fault === nothing || push!(bad, (file, lineno, m.match, fault))
            end
            for m in eachmatch(LABELLED, line)
                (m[2] === nothing || resolve(m[2], file) == DOCUMENT) && m[1] in ownnums &&
                    push!(ambiguous, (file, lineno, "§$(m[1])"))
            end
            infence && continue                          # ref links: prose only
            d = match(REFDEF, line)
            d !== nothing && (defs[d[1]] = (lineno, d[2], d[3]))
            for m in eachmatch(REFUSE, line)
                nr += 1
                haskey(uses, m[1]) || (uses[m[1]] = lineno)
            end
        end
        for (l, lineno) in uses
            haskey(defs, l) ||
                push!(bad, (file, lineno, "[$l]", "undefined reference label"))
        end
        for (l, (lineno, dest, slug)) in defs
            haskey(uses, l) ||
                push!(bad, (file, lineno, "[$l]", "unused definition — re-run linkify.jl"))
            pool = anchors(dest, file, own)
            if pool === nothing
                push!(bad, (file, lineno, "[$l]: $dest#$slug", "unknown link destination"))
            elseif !(slug in pool)
                push!(bad, (file, lineno, "[$l]: #$slug", "unknown anchor"))
            end
        end
        tc += nc; ta += na; tr += nr
        println("  ", rpad(file, 42), lpad(nc, 5), " citations ", lpad(na, 5),
                " anchors ", lpad(nr, 5), " refs")
    end
    # The source: its section citations alone, since anchors and reference
    # links are markdown, which a `.jl` file does not use.
    source = sourcefiles(DESIGN)
    ns = 0
    for file in source, (lineno, line) in enumerate(eachline(joinpath(DESIGN, file)))
        ns += cite!(bad, file, lineno, line)
    end
    tc += ns
    println("  ", rpad("source, $(length(source)) .jl files", 42), lpad(ns, 5), " citations")
    println("total: ", tc, " citations, ", ta, " anchors, ", tr, " reference links")

    if !isempty(ambiguous)
        println("\nself-vs-document advisory (", length(ambiguous),
                " walkthrough citations resolved to design.md while naming a section",
                " number the walkthrough also has):")
        for (file, lineno, tok) in ambiguous
            println("  $file:$lineno: $tok")
        end
    end

    if !isempty(absent)
        println("\nABSENT (", length(absent),
                ") — named by the roster, not on disk, so wholly unchecked:")
        for file in absent
            println("  ", file)
        end
    end

    if isempty(bad) && isempty(absent)
        println("OK — every citation and every anchor resolves.")
        return 0
    end
    if !isempty(bad)
        println("\nDANGLING (", length(bad), "):")
        for (file, lineno, tok, why) in bad
            println("  $file:$lineno: $tok — $why")
        end
    end
    return 1
end

exit(main())
