# Build the API page alone for one tree and report whether the constructor's
# docstring renders.   julia --project=<env> docs_api.jl <tree> <outdir>
using Documenter
tree, out = ARGS
using Redstone
startswith(realpath(pathof(Redstone)), realpath(tree)) || error("wrong tree")
makedocs(; root = joinpath(tree, "docs"), source = "src", build = out, sitename = "probe",
         modules = [Redstone], pages = ["api.md"], pagesonly = true, doctest = false,
         checkdocs = :none, warnonly = true, remotes = nothing,
         format = Documenter.HTML(prettyurls = false, size_threshold = nothing))
html = read(joinpath(out, "api.html"), String)
println("constructor docstring on page: ", occursin("Construct a simulation around", html))
println("struct docstring on page: ", occursin("The runtime that drives", html))
md = string(@doc Simulation)
println("?Simulation shows constructor: ", occursin("Construct a simulation around", md),
        ", struct: ", occursin("The runtime that drives", md))
meta = Docs.meta(Redstone)[Docs.Binding(Redstone, :Simulation)]
println("doc keys: ", meta.order)
