#!/usr/bin/env julia
#
# Print each code block of a built Documenter page beside the output the build
# gave it, as text and in page order, with each figure's file name where it
# stands. A number in a tutorial page's prose is checked against this text
# (`increments/roadmap_tutorial.md`, rules 17 and 26).
#
#     julia design/tools/page_outputs.jl docs/build/tutorial/engage.html
#
# A block that ran prints its code and then its output. An `@repl` block prints
# its prompt lines and their results together. A block that is displayed and
# not run prints its code alone.

const ENTITIES = ("&lt;" => "<", "&gt;" => ">", "&quot;" => "\"", "&#39;" => "'", "&amp;" => "&")

# The text of an HTML fragment: its tags dropped, its entities decoded in one pass.
plain(fragment) = rstrip(replace(replace(fragment, r"<[^>]+>" => ""), ENTITIES...))

first_line(text) = first(split(strip(text), '\n'))

function print_page(io::IO, page::AbstractString)
    block = 0
    for item in eachmatch(r"<pre([^>]*)>(.*?)</pre>|<img src=\"([^\"]*)\"[^>]*>"s, page)
        pre_attributes, body, figure = item.captures
        if figure !== nothing
            println(io, "--- figure: ", figure, " ---\n")
        elseif occursin("documenter-example-output", pre_attributes)
            println(io, "--- output ---\n", plain(body), "\n")
        else
            parts = collect(eachmatch(r"<code([^>]*)>(.*?)</code>"s, body))
            isempty(parts) && continue
            block += 1
            if occursin("language-julia-repl", parts[1].captures[1])
                text = join((plain(part.captures[2]) for part in parts), "\n")
                println(io, "=== block ", block, " (repl): ", first_line(text), "\n", text, "\n")
            else
                text = plain(parts[1].captures[2])
                println(io, "=== block ", block, ": ", first_line(text), "\n--- code ---\n", text, "\n")
            end
        end
    end
end

length(ARGS) == 1 || error("usage: julia design/tools/page_outputs.jl <built page>.html")
print_page(stdout, read(ARGS[1], String))
