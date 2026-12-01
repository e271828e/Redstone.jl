# Iteration build: only the pages named in ARGS, no API page, warnings only.
using Documenter, Redstone
using CairoMakie
CairoMakie.enable_only_mime!("png")
set_theme!(size = (720, 420), fontsize = 13, linewidth = 1.5,
           Axis = (xgridcolor = (:black, 0.08), ygridcolor = (:black, 0.08)))
root = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3b/docs"
pages = ["tutorial/$(name).md" for name in ARGS]
t0 = time()
makedocs(; root, source = "src", build = "/Users/miguel/.julia/dev/Redstone.jl-worktrees/tutorial_3b_probes/build_dev",
    sitename = "dev", modules = [Redstone], doctest = false, checkdocs = :none, pagesonly = true,
    warnonly = true, pages = pages, format = Documenter.HTML(; prettyurls = false))
println("BUILD SECONDS: ", time() - t0)
