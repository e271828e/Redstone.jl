#!/bin/bash
# Each mutant: a fresh copy of the worktree outside it, one perl edit, the
# named runner files; the summary line and exit code into mutants/<id>.log.
set -u
SRC=/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value
OUT=/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_fix_probes/mutants
COPY=/Users/miguel/.julia/dev/Redstone.jl-worktrees/probe_value_fix_probes/mutant_tree
mkdir -p "$OUT"

run_mutant() {
    local id=$1 file=$2 perl_expr=$3 files=$4
    rm -rf "$COPY"
    rsync -a --exclude .git "$SRC/" "$COPY/"
    perl -0pi -e "$perl_expr" "$COPY/$file"
    if cmp -s "$SRC/$file" "$COPY/$file"; then
        echo "$id: EDIT DID NOT APPLY" > "$OUT/$id.log"; return
    fi
    diff "$SRC/$file" "$COPY/$file" > "$OUT/$id.diff"
    (cd "$COPY" && JULIA_LOAD_PATH="@" julia -t auto --startup-file=no --check-bounds=yes \
        --warn-overwrite=yes --depwarn=yes --project=test test/runtests.jl $files) \
        > "$OUT/$id.log" 2>&1
    echo "exit $?" >> "$OUT/$id.log"
}

# F2: the old single `:wrong_type` sentence back.
run_mutant F2 src/diagnostics.jl 's/source = d\.inner <: Real \?.*?"returned it, and each"\n/source = "a `probe_value` method"\n/s' diagnostics
# F5 (MB): the framework's real arm exempt from the type check.
run_mutant F5 src/declare.jl 's/value isa P \|\| throw\(ProbeValueMiss/value isa P || P <: Real || throw(ProbeValueMiss/' build
# F3: the lift unframed.
run_mutant F3 src/build.jl 's/lifted = try\n\s*_embed\(cell_type, value, T\)\n\s*catch err\n.*?\n\s*end\n/lifted = _embed(cell_type, value, T)\n/s' build
# F4 (MC): the component frame drops `face` and `inner`.
run_mutant F4 src/declare.jl 's/\s*face = framing\.face, inner = framing\.inner,\n(\s*cause = framing\.cause\)\)\)\n\s*end\n\s*rethrow\(\))/\n$1/s' build
# F4, the message: the faceless arm speaks of the build synthesizing again.
run_mutant F4msg src/diagnostics.jl 's/during = d\.face === nothing \? "the component.s code called the probe-value chain" :/during = d.face === nothing ? "the build synthesized a probe value" :/' diagnostics
# F6: the tuple clause gone, so a tuple takes the struct's.
run_mutant F6 src/diagnostics.jl 's/d\.inner <: Union\{Tuple,NamedTuple\} \?\n.*?"from its leaves" :\n//s' diagnostics
# F8: the remedy gone from the `P()` frame.
run_mutant F8 src/diagnostics.jl 's/ \* "; a method " \*\n\s*"`probe_value\(::Type\{\$\(d\.inner\)\}\)` can state its probe value instead/ * "/s' diagnostics
rm -rf "$COPY"
echo done
