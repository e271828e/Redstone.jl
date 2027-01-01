# Reads the glossary, Appendix D of design/design.md, and generates docs/src/glossary.md from it.
# The page has one section per D.n group and one anchored paragraph per entry. It skips the
# meta-vocabulary group, which defines the design document's own conventions.
# design.jl reads the same entries for the pop-ups of the design pages.

# A reference-style cite of a section, appendix or decision entry.
const CITE = r"\[([^\]]+)\]\[(?:s[0-9A-Z-]*|d-\d+)\]"
# A parenthesised group with its leading whitespace.
const GROUP = r"(\s*)\(([^()]*)\)"

function strip_cites(text)
    # Hide glossary links so their parentheses do not read as groups.
    text = replace(text, r"\[([^\]]+)\]\(#(g-[a-z0-9_-]+)\)" => s"\x01\1\x02\2\x03")
    # Drop cites inside parentheses, then any group left empty.
    text = replace(text, GROUP => function (g)
        m = match(GROUP, g)
        occursin(CITE, m[2]) || return g
        inner = replace(m[2], Regex("[,;]?\\s*" * CITE.pattern) => "")
        inner = strip(lstrip(inner, [',', ';', ' ']))
        isempty(inner) ? "" : string(m[1], "(", inner, ")")
    end)
    # A cite left in running prose is part of the sentence; keep its text.
    text = replace(text, CITE => s"\1")
    text = replace(text, r"\x01([^\x02]*)\x02([^\x03]*)\x03" => s"[\1](#\2)")
    occursin(r"\]\[|\]\((?!#g-)", text) &&
        error("glossary: unrecognised link form in: ", text)
    return text
end

"""
    glossary_groups(document) -> Vector of (; title, entries)

The D.n groups in order. An entry is `(; id, text)`, its citations stripped and its links to
other entries kept as `(#g-...)`.
"""
function glossary_groups(document)
    lines = readlines(document)
    lo = findfirst(==("## Appendix D. Glossary"), lines)
    hi = findnext(l -> startswith(l, "## ") || startswith(l, "<!-- citation link"),
                    lines, lo + 1) - 1
    # Split the appendix into paragraphs, each joined into one line.
    paras = String[]
    buf = String[]
    for l in [lines[lo+1:hi]; ""]
        if isempty(strip(l))
            isempty(buf) || push!(paras, join(strip.(buf), " "))
            empty!(buf)
        else
            push!(buf, l)
        end
    end
    groups = @NamedTuple{title::String, entries::Vector{@NamedTuple{id::String, text::String}}}[]
    for p in paras
        if (m = match(r"^### D\.\d+ (.+)$", p)) !== nothing
            push!(groups, (; title = m[1], entries = []))
        elseif (m = match(r"^<a id=\"(g-[^\"]+)\"></a>(.*)$", p)) !== nothing
            push!(last(groups).entries, (; id = m[1], text = strip_cites(m[2])))
        end
    end
    return groups
end

function write_glossary(document, out)
    open(out, "w") do io
        println(io, "# Glossary\n")
        println(io, "This is the vocabulary the reference uses, generated from the ",
                "design's glossary.")
        for (title, entries) in glossary_groups(document)
            title == "Meta-vocabulary" && continue
            println(io, "\n## ", title)
            for (id, text) in entries
                text = replace(text, r"\]\(#(g-[a-z0-9_-]+)\)" => s"](@ref \1)")
                println(io, "\n[](@id ", id, ") ", text)
            end
        end
    end
    return out
end
