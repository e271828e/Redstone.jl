# Cold review: the doctests the Documenter build runs (docs/make.jl, doctest = whole_site),
# without the HTML build. Run from the worktree: julia --startup-file=no --project=docs <this file>
using Documenter, Redstone
DocMeta.setdocmeta!(Redstone, :DocTestSetup, :(using Redstone); recursive = true)
doctest(Redstone; manual = true)
