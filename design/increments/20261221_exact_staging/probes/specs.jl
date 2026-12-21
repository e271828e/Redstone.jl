using Redstone
for f in (Redstone.stage_writes!, Redstone._merge_cell!, Redstone._stage_findings!)
    for s in Base.specializations(only(methods(f)))
        s === nothing && continue
        ci = isdefined(s, :cache) ? s.cache : nothing
        println(f, " ", s.specTypes, "  native ", ci !== nothing && ci.invoke != C_NULL)
    end
end
