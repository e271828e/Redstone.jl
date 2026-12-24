# Print every comment and unexported docstring over the limits of
# `code_rules.md`'s comment rules. Run from the repository root:
#   julia --startup-file=no design/tools/comment_check.jl [path...]
# The paths are files or folders, `src` by default.

const TRAP_LINES = 3
const HEADER_LINES = 6
const DOCSTRING_LINES = 2
# The long trap comments `code_rules.md` names, by the definition under them.
const ADMITTED = ("_advance!", "interrupt_self", "interrupt_parked")
const CITATION = r"§\d|D-\d|Appendix [A-Z]"
# What a tag line holds beside prose: the mark, citations, file names and joiners.
const TAG_ONLY = r"# Design:|§[\d.]+|D-\d+|Appendix [A-Z]|`[\w/.]+\.md`|\band\b|[#,.;\s]"

api_names() = Set(String(last(split(first(split(strip(line), '(')), '.')))
                  for m in eachmatch(r"```@docs\n(.*?)```"s, read("docs/src/api.md", String))
                  for line in split(m[1], '\n') if !isempty(strip(line)))

"The name a definition line defines, or `nothing` where the line defines none."
function defined_name(line::AbstractString)
    m = match(r"^(?:(?:Base\.)?@\w+ +)*(?:function |struct |mutable struct |abstract type |const |macro )?((?:\w+\.)*[\p{L}_][\p{L}\p{N}_!′]*)", line)
    m === nothing ? nothing : String(last(split(m[1], '.')))
end

function check(path::String, api::Set{String})
    lines = readlines(path)
    findings = String[]
    report(i, n, what) = push!(findings, "$path:$i  $what, $n lines")
    i = 1
    while i <= length(lines)
        stripped = strip(lines[i])
        if startswith(stripped, "#")
            j = i
            while j < length(lines) && startswith(strip(lines[j + 1]), "#")
                j += 1
            end
            # A banner and a tag's citation lines are labels, not prose.
            n = count(l -> !startswith(strip(l), "# ---") && !isempty(strip(replace(l, TAG_ONLY => ""))),
                      lines[i:j])
            below = j < length(lines) ? something(defined_name(lines[j + 1]), "") : ""
            limit = i == 1 ? HEADER_LINES : TRAP_LINES
            below in ADMITTED || n <= limit || report(i, n, i == 1 ? "file header" : "comment")
            i = j + 1
        elseif startswith(lines[i], "\"")
            j = i
            if startswith(lines[i], "\"\"\"") && count("\"\"\"", lines[i]) == 1
                j = something(findnext(l -> occursin("\"\"\"", l), lines, i + 1), length(lines))
            end
            name = j < length(lines) ? defined_name(lines[j + 1]) : nothing
            if name !== nothing && !(name in api)
                text = filter(l -> !isempty(strip(replace(l, "\"\"\"" => ""))), lines[i:j])
                # A diagnostic kind keeps its length until the exported-name audit.
                kind = occursin(r"struct \w+ <: (Diagnostic|Warning)", lines[j + 1])
                kind || length(text) <= DOCSTRING_LINES ||
                    report(i, length(text), "docstring of `$name`")
                any(l -> occursin(CITATION, l), text) &&
                    report(i, length(text), "citation in the docstring of `$name`")
            end
            i = j + 1
        else
            i += 1
        end
    end
    findings
end

function main(args)
    api = api_names()
    files = String[]
    for arg in (isempty(args) ? ["src"] : args)
        isdir(arg) ? append!(files, sort!([joinpath(root, f) for (root, _, fs) in walkdir(arg)
                                           for f in fs if endswith(f, ".jl")])) : push!(files, arg)
    end
    findings = reduce(vcat, [check(f, api) for f in files]; init = String[])
    foreach(println, findings)
    println(isempty(findings) ? "OK" : "$(length(findings)) over the limits")
    exit(isempty(findings) ? 0 : 1)
end

main(ARGS)
