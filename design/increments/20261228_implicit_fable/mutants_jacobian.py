# The mutants of the binding, the scratch and the Jacobian: one for each copied item, then
# the two activations' places, the cursor, the seeds and the value a partial is dropped from.
J = "src/jacobian.jl"
T = ["jacobian"]

MUTANTS = [
    dict(name="no_pinned", tests=T, edits=[(J, "    _copy_held!(jacobian.pinned)\n", "")]),
    dict(name="no_walking", tests=T, edits=[(J, "    _copy_held!(jacobian.walking)\n", "")]),
    dict(name="no_blocks", tests=T, edits=[(J, "Any[_block_copies(scratch, executor)..., _mode_copies(scratch, executor)...]",
                                               "Any[_mode_copies(scratch, executor)...]")]),
    dict(name="no_modes", tests=T, edits=[(J, "Any[_block_copies(scratch, executor)..., _mode_copies(scratch, executor)...]",
                                              "Any[_block_copies(scratch, executor)...]")]),
    dict(name="no_clock", tests=T, edits=[(J, "    scratch.clock.t = ServiceDual(_drop_partials(executor.clock.t))\n", "")]),
    dict(name="no_state", tests=T, edits=[(J, "x[i] = ServiceDual(_drop_partials(executor.xbuf[i]))", "x[i] = ServiceDual(1.0)")]),
    dict(name="no_root_inputs", tests=T, edits=[(J, "[(\"\", face) for face in build.structure.root_inputs]", "[]")]),
    dict(name="no_discrete_cells", tests=T, edits=[(J, "entry.tier === DISCRETE && append!", "false && append!")]),
    dict(name="nominal_places", tests=T, edits=[(J, "push!(pinned, (i, j))", "push!(pinned, (i, i))")]),
    dict(name="own_cursor", tests=T, edits=[(J, "chunk_size = executor.chunk_size, cursor = executor.cursor)",
                                                "chunk_size = executor.chunk_size)")]),
    dict(name="seeds_left", tests=T, edits=[(J, "x[k] = ServiceDual(ForwardDiff.value(x[k]))", "nothing")]),
    dict(name="keeps_partials", tests=T, edits=[(J, "x[i] = ServiceDual(_drop_partials(executor.xbuf[i]))",
                                                    "x[i] = ServiceDual(Float64(ForwardDiff.value(executor.xbuf[i])))")]),
]
