# The comment sweep's three proofs for a file, each against `HEAD`: the code is
# the same, the API docstrings are the same, the citations are the same.
#   julia --startup-file=no design/reports/20261214_comment_cleanup/sweep_check.jl src/file.jl...

const DOC = GlobalRef(Core, Symbol("@doc"))
is_doc(e) = e isa Expr && e.head === :macrocall && e.args[1] == DOC && length(e.args) == 4

strip_doc(x) = x
strip_doc(e::Expr) = is_doc(e) ? strip_doc(e.args[4]) :
    Expr(e.head, map(strip_doc, filter(a -> !(a isa LineNumberNode), e.args))...)

defined_name(x) = nothing
defined_name(s::Symbol) = s
defined_name(q::QuoteNode) = defined_name(q.value)
function defined_name(e::Expr)
    e.head === :struct && return defined_name(e.args[2])
    e.head in (:macrocall, :.) && return defined_name(e.args[end])
    e.head in (:function, :(=), :call, :where, :(::), :curly, :const, :macro, :(<:), :abstract) &&
        return defined_name(e.args[1])
    nothing
end

api_docstrings!(found, x, api) = found
function api_docstrings!(found, e::Expr, api)
    is_doc(e) && defined_name(e.args[4]) in api &&
        push!(found, string(defined_name(e.args[4])) => string(e.args[3]))
    foreach(a -> api_docstrings!(found, a, api), e.args)
    found
end

citations(text) = Set(m.match for m in eachmatch(r"§\d+(?:\.\d+)*|D-\d+|Appendix [A-Z]", text))

api = Set(Symbol(last(split(first(split(strip(line), '(')), '.')))
          for m in eachmatch(r"```@docs\n(.*?)```"s, read("docs/src/api.md", String))
          for line in split(m[1], '\n') if !isempty(strip(line)))

failed = false
for file in ARGS
    new, old = read(file, String), read(`git show HEAD:$file`, String)
    new_ast, old_ast = Meta.parseall(new), Meta.parseall(old)
    code = strip_doc(new_ast) == strip_doc(old_ast)
    docs = api_docstrings!(Pair{String,String}[], new_ast, api) ==
           api_docstrings!(Pair{String,String}[], old_ast, api)
    lost, gained = setdiff(citations(old), citations(new)), setdiff(citations(new), citations(old))
    println(rpad(file, 34), code ? "code identical" : "CODE DIFFERS", "   ",
            docs ? "API docstrings identical" : "API DOCSTRINGS DIFFER", "   ",
            isempty(lost) && isempty(gained) ? "citations identical" :
            "CITATIONS lost $(join(sort!(collect(lost)), " ")) gained $(join(sort!(collect(gained)), " "))")
    global failed |= !(code && docs && isempty(lost) && isempty(gained))
end
println(failed ? "FAILED" : "OK")
exit(failed ? 1 : 0)
