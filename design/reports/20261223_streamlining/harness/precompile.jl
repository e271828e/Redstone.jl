# The package's own precompile time and image size, its dependencies already cached.
#   julia --project=<tree>/examples precompile.jl
id = Base.identify_package("Redstone")
t = @elapsed cache = Base.compilecache(id)
ji, image = cache isa Tuple ? cache : (cache, nothing)
println("DATA package cold precompile_s ", round(t; digits = 2))
println("DATA package cold image_MB ", round((filesize(ji) + (image === nothing ? 0 : filesize(image))) / 1e6; digits = 2))
