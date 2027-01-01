# Generates the web pages of the design document and the log, which the docs site serves under
# `design/`. `julia --project=docs docs/design.jl` builds them alone, in docs/build/design, where
# they open from disk. make.jl builds them with the site.
#
# The document gives a page per chapter and appendix, the log a page per 50 entries. What stands
# outside a chapter, such as the introduction of a Part, goes on the contents page. The build
# fails when a link has no target or when a page does not carry the text of its source.

using pandoc_jll: pandoc

include("glossary.jl")
include(joinpath(@__DIR__, "..", "design", "tools", "slugs.jl"))

const DESIGN = joinpath(@__DIR__, "..", "design")
const SOURCE = "https://github.com/e271828e/Redstone.jl/blob/$(get(ENV, "GITHUB_SHA", "master"))/"
const LOG_GROUP = 50

# --- splitting the sources into pages

"The address key of a heading: `s13-4`, `sD-7`, `d-577`, or its slug where it has no number."
function address(h)
    h.number === nothing || return "s" * replace(h.number, "." => "-")
    m = match(r"^D-(\d+) ", h.text)
    return m === nothing ? h.slug : "d-" * m[1]
end

"The page that a heading of the design document opens, or `nothing` if it opens none."
function design_page(h)
    h.level == 1 && return "index.html"
    return h.level == 2 && h.number !== nothing ? "$(h.number).html" : nothing
end

"The page that a heading of the log opens, or `nothing` if it opens none."
function log_page(h)
    m = match(r"^D-(\d+) ", h.text)
    m === nothing && return h.level == 1 ? "log.html" : nothing
    first = LOG_GROUP * fld(parse(Int, m[1]) - 1, LOG_GROUP) + 1
    return "log-$(lpad(first, 3, '0')).html"
end

"""
    split_pages(name, page_of) -> (pages, definitions)

The pages of `design/<name>`, each `(; file, name, part, text, headings)`, where a heading is
`(; level, id, text, number, slug)` and `part` is the level-1 heading that the page stands under.
`definitions` is the block of link definitions at the source's end.
"""
function split_pages(name, page_of)
    path = joinpath(DESIGN, name)
    body, definitions = split(read(path, String), r"^<!-- citation link definitions.*$"m)
    rest = Iterators.Stateful(headings(path))
    pages = NamedTuple[]
    buffers = Dict{String,IOBuffer}()
    page = part = nothing
    infence = false
    for line in eachline(IOBuffer(body); keep = true)
        startswith(line, "```") && (infence = !infence)
        if !infence && occursin(r"^#{1,6} ", line)
            h = popfirst!(rest)
            h.level == 1 && (part = (; h..., id = address(h)))
            file = something(page_of(h), page === nothing ? nothing : page.file)
            if !haskey(buffers, file)
                buffers[file] = IOBuffer()
                push!(pages, (; file, name, part, headings = NamedTuple[]))
            end
            page = pages[findfirst(p -> p.file == file, pages)]
            push!(page.headings, (; h..., id = address(h)))
        end
        write(buffers[page.file], line)
    end
    isempty(rest) || error("$name: headings left over after the split")
    return [(; p..., text = String(take!(buffers[p.file]))) for p in pages], String(definitions)
end

# --- from Markdown to HTML

function to_html(markdown, shift = 0)
    cmd = `$(pandoc()) -f gfm-gfm_auto_identifiers+tex_math_dollars -t html --math-method=mathml
           --wrap=none --shift-heading-level-by=$shift`
    return read(pipeline(IOBuffer(markdown), cmd), String)
end

escape(s) = replace(s, "&" => "&amp;", "<" => "&lt;", ">" => "&gt;", "\"" => "&quot;")
unescape(s) = replace(s, "&lt;" => "<", "&gt;" => ">", "&quot;" => "\"", "&#39;" => "'",
                      "&amp;" => "&")

"The text of some HTML, without its formulas."
plain(html) = unescape(replace(html, r"<math.*?</math>"s => "", r"<[^>]*>" => ""))

"A heading's text as HTML, its code in code font."
heading_html(h) = replace(escape(h.text), r"`([^`]*)`" => s"<code>\1</code>")
plain_title(h) = replace(h.text, "`" => "")

"The letters and digits of a Markdown source, without what its markup adds."
function source_letters(markdown)
    text = replace(markdown, r"^```.*$"m => "```", r"<a id=\"[^\"]*\"></a>" => "")
    # A list renders without its numbers. A line of prose can start with a number too, and keeps it.
    next = 1
    text = replace(text, r"^ *\d+\. "m => function (number)
        n = parse(Int, match(r"\d+", number).match)
        n in (1, next) || return number
        next = n + 1
        return ""
    end)
    # Code keeps its brackets and dollars, so the markup goes from the rest alone.
    pieces = map(eachmatch(r"```.*?```|``.*?``|`[^`]*`|[^`]+"s, text)) do m
        startswith(m.match, "`") && return m.match
        return replace(m.match, r"\$\$.*?\$\$"s => "", r"\$(?=\S)[^$]*?(?<=\S)\$(?!\d)" => "",
                       r"\]\([^()\s]*\)" => "]", r"\]\[[sd][\w-]*\]" => "]")
    end
    return filter(c -> isletter(c) || isdigit(c), unescape(join(pieces)))
end

"A page's text as HTML, checked against its source, its links sent to the pages they name."
function render(page, definitions, destination)
    html = to_html(page.text * "\n\n" * definitions, startswith(page.file, r"index|log\.") ? 0 : -1)
    html = replace(html, r"<a href=\"#cb[\d-]+\"[^>]*></a>" => "", r" id=\"cb[\d-]+\"" => "")
    letters = filter(c -> isletter(c) || isdigit(c), plain(html))
    source = source_letters(page.text)
    if letters != source
        same = something(findfirst(((a, b),) -> a != b, collect(zip(letters, source))),
                         min(length(letters), length(source)) + 1)
        near(s) = first(chop(s; head = max(0, same - 41), tail = 0), 80)
        error("$(page.file): the text differs from $(page.name), ",
              "…$(near(letters))… for …$(near(source))…")
    end
    html = replace(html, r"<a href=\"([^\"]*)\"" => function (a)
        href = match(r"\"([^\"]*)\"", a)[1]
        startswith(href, "http") && return a
        startswith(href, "../src/") && return "<a href=\"$SOURCE$(href[4:end])\""
        key = startswith(href, "#") ? page.name * href : href
        haskey(destination, key) || error("$(page.file): no target for the link $href")
        to = destination[key]
        class = occursin("#g-", to) ? "term" : "cite"
        return "<a class=\"$class\" href=\"$to\""
    end)
    hs = Iterators.Stateful(page.headings)
    html = replace(html, r"<h([1-6])>(.*?)</h\1>" => function (t)
        h = popfirst!(hs)
        return string(t[1:3], " id=\"", h.id, "\">", t[5:end-5], "<a class=\"self\" href=\"#",
                      h.id, "\" aria-label=\"Address of this heading\">#</a>", t[end-4:end])
    end)
    isempty(hs) || error("$(page.file): a heading did not render")
    return html
end

# --- what the scripts load

"A Julia value of strings, vectors and dictionaries as JSON."
json(s::AbstractString) =
    string('"', replace(s, "\\" => "\\\\", "\"" => "\\\"", "\n" => " "), '"')
json(v::AbstractVector) = string("[", join(json.(v), ","), "]")
json(d::AbstractDict) =
    string("{", join((json(k) * ":" * json(d[k]) for k in sort!(collect(keys(d)))), ","), "}")

"What a pop-up shows for each address: the title of a section or an entry, a term's definition."
function popups(pages)
    status = Dict(m[1] => m[2] for p in pages if p.file == "log.html"
                  for m in eachmatch(r"^\| \[(D-\d+)\]\S* \|.*\| (.*?) \|$"m, p.text))
    shown = Dict{String,String}()
    for p in pages, h in p.headings
        shown[h.id] = heading_html(h)
        m = match(r"^(D-\d+) ", h.text)
        m === nothing && continue
        now = replace(status[m[1]], r"\[(D-\d+)\]\[d-\d+\]" => s"\1")
        startswith(now, "ratified") || (shown[h.id] *= "<br><b>$(escape(now))</b>")
    end
    entries = [e for g in glossary_groups(joinpath(DESIGN, "design.md")) for e in g.entries]
    html = to_html(join((e.text for e in entries), "\n\n"))
    definitions = [m[1] for m in eachmatch(r"<p>(.*?)</p>"s, html)]
    length(definitions) == length(entries) || error("a glossary entry is not one paragraph")
    for (e, d) in zip(entries, definitions)
        shown[e.id] = replace(d, "<a href=\"#" => "<a class=\"term\" href=\"D.html#")
    end
    return shown
end

"The records that the search looks through, one per heading and glossary term."
function records(page, html)
    squash(s) = strip(replace(plain(s), r"\s+" => " "))
    part = page.name == "log.md" ? "Log" : "Design"
    out = Vector{String}[]
    pieces = split(html, r"(?=<h[1-6] id=)"; keepempty = false)
    for (h, piece) in zip(page.headings, pieces)
        h.text in ("Contents", "Index") && continue
        address = "$(page.file)#$(h.id)"
        name = something(h.number, startswith(h.id, r"d-\d") ? h.id : "")
        body = split(piece, r"</h[1-6]>"; limit = 2)[2]
        entries = split(body, r"(?=<p><a id=\"g-)")
        push!(out, [address, part, lowercase(name), plain_title(h), squash(entries[1])])
        for e in entries[2:end]
            id = match(r"id=\"([^\"]*)\"", e)[1]
            term = match(r"<strong>(.*?)</strong>"s, e)[1]
            push!(out, ["$(page.file)#$id", "Glossary", "", squash(term), squash(e)])
        end
    end
    return out
end

# --- the page around the text

# An address within the current page carries no file, so following it loads nothing.
item(file, id, h, current) =
    string("<a href=\"", file == current && id !== nothing ? "" : file, id === nothing ? "" : "#$id", "\"",
           file == current && id === nothing ? " aria-current=\"page\"" : "", ">", h, "</a>")

page_title(p) = startswith(p.file, "log-") ?
    "Log, " * uppercase(p.headings[1].id) * " to " * uppercase(p.headings[end].id) :
    plain_title(p.headings[1])

"The side menu: the pages of the same source, with the headings of the current one."
function menu(page, pages)
    io = IOBuffer()
    print(io, "<ul>")
    part = nothing
    for p in pages
        p.name == page.name || continue
        if p.part != part && p.file ∉ ("index.html", "log.html") && p.name == "design.md"
            part = p.part
            print(io, "<li class=\"part\">",
                  item("index.html", part.id, heading_html(part), page.file), "</li>")
        end
        label = p.file == "index.html" ? "Contents" : p.file == "log.html" ? "Index" :
            startswith(p.file, "log-") ? page_title(p)[6:end] : heading_html(p.headings[1])
        print(io, "<li>", item(p.file, nothing, label, page.file))
        below = startswith(p.file, "log-") ? p.headings : p.headings[2:end]
        if p.file == page.file && p.file ∉ ("index.html", "log.html")
            print(io, "<ul>")
            for h in below
                print(io, "<li class=\"l", h.level, "\">",
                      item(p.file, h.id, heading_html(h), page.file), "</li>")
            end
            print(io, "</ul>")
        end
        print(io, "</li>")
    end
    print(io, "</ul>")
    return String(take!(io))
end

function document(page, html, pages)
    siblings = [p for p in pages if p.name == page.name]
    i = findfirst(p -> p.file == page.file, siblings)
    step(j, label) = checkbounds(Bool, siblings, j) ?
        "<a href=\"$(siblings[j].file)\"><small>$label</small>$(escape(page_title(siblings[j])))</a>" :
        "<span></span>"
    title = escape(page_title(page))
    tab(file, label, name) =
        "<a href=\"$file\"$(page.name == name ? " aria-current=\"true\"" : "")>$label</a>"
    heading = startswith(page.file, "log-") ? "<h1>$title</h1>\n" : ""
    return """
    <!DOCTYPE html>
    <html lang="en"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <title>$title · Redstone.jl design</title>
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Figtree:wght@400;600;800&family=JetBrains+Mono:wght@400;600&display=swap">
    <link rel="stylesheet" href="pages.css">
    <script src="popups.js" defer></script><script src="pages.js" defer></script>
    </head><body>
    <header>
    <button type="button" id="menu" aria-expanded="false" aria-controls="side">Menu</button>
    <nav aria-label="Sources">$(tab("index.html", "Design", "design.md"))$(tab("log.html", "Log", "log.md"))<a href="../index.html">Docs</a></nav>
    <input type="search" id="query" placeholder="Search, or type 13.4 or D-577" aria-label="Search the design document and the log" autocomplete="off" spellcheck="false">
    </header>
    <div id="results" role="region" aria-label="Search results" hidden></div>
    <nav id="side" aria-label="Pages">$(menu(page, pages))</nav>
    <main>
    <article>
    $heading$html</article>
    <nav class="steps" aria-label="Neighbouring pages">$(step(i - 1, "Previous"))$(step(i + 1, "Next"))</nav>
    </main>
    <div id="pop" role="dialog" aria-label="Definition" tabindex="-1" hidden></div>
    </body></html>
    """
end

function write_design(out)
    design, design_definitions = split_pages("design.md", design_page)
    log, log_definitions = split_pages("log.md", log_page)
    pages = [design; log]
    destination = Dict{String,String}()
    for p in pages
        for h in p.headings
            destination["$(p.name)#$(h.slug)"] = "$(p.file)#$(h.id)"
        end
        for m in eachmatch(r"<a id=\"([^\"]*)\"></a>", p.text)
            destination["$(p.name)#$(m[1])"] = "$(p.file)#$(m[1])"
        end
    end
    mkpath(out)
    found = Vector{String}[]
    for p in pages
        html = render(p, p.name == "log.md" ? log_definitions : design_definitions, destination)
        append!(found, records(p, html))
        write(joinpath(out, p.file), document(p, html, pages))
    end
    write(joinpath(out, "popups.js"), "const POPUPS = ", json(popups(pages)), ";\n")
    write(joinpath(out, "records.js"), "const RECORDS = ", json(found), ";\n")
    for asset in ("pages.css", "pages.js")
        cp(joinpath(@__DIR__, "design", asset), joinpath(out, asset); force = true)
    end
    return out
end

if abspath(PROGRAM_FILE) == @__FILE__
    println("open ", joinpath(write_design(joinpath(@__DIR__, "build", "design")), "index.html"))
end
