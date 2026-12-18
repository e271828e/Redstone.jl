using Redstone, REPL
tree = ARGS[1]
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
all_docs = sprint(show, MIME"text/plain"(), Docs.doc(Docs.Binding(Redstone, :Simulation)))
println("doc(binding) [what ?Simulation prints]: struct ", occursin("runtime that drives", all_docs),
        ", constructor ", occursin("Construct a simulation around", all_docs), ", chars ", length(all_docs))
sig_docs = sprint(show, MIME"text/plain"(), Docs.doc(Docs.Binding(Redstone, :Simulation), Tuple{Redstone.Model{Float64}}))
println("doc(binding, Tuple{Model{Float64}}): constructor ", occursin("Construct a simulation around", sig_docs))
