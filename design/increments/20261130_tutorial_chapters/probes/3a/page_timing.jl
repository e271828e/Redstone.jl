# Time each page's blocks in one process, as a docs build runs them: CairoMakie loaded first, the
# pages in sidebar order, every @example/@repl block evaluated in the page's own module.
using CairoMakie, Redstone, RedstoneExamples
CairoMakie.enable_only_mime!("png")
function blocks(path)
    text = read(path, String)
    [m.captures[1] for m in eachmatch(r"```@(?:example|repl) \w+\n(.*?)```"s, text)]
end
for page in ARGS
    mod = Module(Symbol(basename(page)))
    Core.eval(mod, :(using Base))
    elapsed = @elapsed for code in blocks(page)
        try
            value = include_string(mod, code)
            if value isa Figure
                Base.invokelatest(show, IOBuffer(), MIME"image/png"(), value)
            elseif value !== nothing
                Base.invokelatest(show, IOBuffer(), MIME"text/plain"(), value)
            end
        catch err
            (err isa LoadError ? err.error : err) isa Redstone.DiagnosticError || rethrow()
        end
    end
    println(basename(page), ": ", round(elapsed; digits = 1), " s")
end
