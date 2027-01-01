using Documenter, Redstone

# The home page is the README, copied at build time so the two never diverge.
cp(joinpath(@__DIR__, "..", "README.md"), joinpath(@__DIR__, "src", "index.md");
   force = true)

# The schema of record is served beside the pages, at the address its `$id` names.
cp(joinpath(@__DIR__, "..", "src", "descriptor.json"), joinpath(@__DIR__, "src", "descriptor.json");
   force = true)

# The glossary page is generated from the design document's Appendix D.
include("design.jl")
write_glossary(joinpath(@__DIR__, "..", "design", "design.md"),
               joinpath(@__DIR__, "src", "glossary.md"))

DocMeta.setdocmeta!(Redstone, :DocTestSetup, :(using Redstone); recursive = true)

# The tutorial's plot theme, the one setup its pages do not show. A figure renders as a PNG
# at twice its size in pixels, so its weight does not grow with the length of the log.
using CairoMakie
CairoMakie.enable_only_mime!("png")
set_theme!(size = (720, 420), fontsize = 13, linewidth = 1.5,
           Axis = (xgridcolor = (:black, 0.08), ygridcolor = (:black, 0.08)))

# With page names as arguments, as in `julia --project=docs docs/make.jl engage approach`,
# the build covers those tutorial pages alone, for work on a page. It goes to
# `docs/build_pages`, checks no docstring and deploys nothing, and a link to a page left
# out only warns.
named_pages = ["tutorial/$name.md" for name in ARGS]
whole_site = isempty(named_pages)

makedocs(;
    sitename = "Redstone.jl",
    authors = "Miguel Alonso <miguel883@gmail.com>",
    modules = [Redstone],
    doctest = whole_site,
    checkdocs = whole_site ? :exports : :none,
    warnonly = !whole_site,
    build = whole_site ? "build" : "build_pages",
    pagesonly = true,
    pages = !whole_site ? named_pages : [
        "Home" => "index.md",
        "Tutorial" => [
            "tutorial/index.md",
            "1\\. The aircraft" => "tutorial/aircraft.md",
            "2\\. Trim" => "tutorial/trim.md",
            "3\\. Linearize" => "tutorial/linearize.md",
            "4\\. A first loop" => "tutorial/loop.md",
            "5\\. The autopilot" => "tutorial/autopilot.md",
            "6\\. Hands on and off" => "tutorial/engage.md",
            "7\\. Approach and touchdown" => "tutorial/approach.md",
            "8\\. The flight, again" => "tutorial/replay.md",
            "9\\. A second controller, optional" => "tutorial/tracker.md",
        ],
        "API" => "api.md",
        "Glossary" => "glossary.md",
    ],
    format = Documenter.HTML(;
        prettyurls = get(ENV, "CI", nothing) == "true",
        # the Tutorial group stays collapsed unless one of its pages is open
        collapselevel = 1,
        # one page for the whole surface, and one for the whole glossary
        size_threshold_ignore = ["api.md", "glossary.md"],
    ),
)

# The design document and the log are served beside the site's own pages.
whole_site && write_design(joinpath(@__DIR__, "build", "design"))

whole_site && deploydocs(; repo = "github.com/e271828e/Redstone.jl.git")
