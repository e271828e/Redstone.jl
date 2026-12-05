# Builds each mutant as a unified diff against the worktree's current files.
# Run from the worktree root: python3 ../leaf_locations_probes/mutants/make.py
# Apply: patch -p0 < m<k>.patch ; revert: patch -R -p0 < m<k>.patch
import difflib, pathlib
OUT = pathlib.Path("../leaf_locations_probes/mutants")
def mutant(name, edits):
    chunks = []
    for path, old, new in edits:
        src = pathlib.Path(path).read_text()
        assert src.count(old) == 1, (name, path, old[:60])
        dst = src.replace(old, new)
        chunks += difflib.unified_diff(src.splitlines(True), dst.splitlines(True), path, path)
    (OUT / f"{name}.patch").write_text("".join(chunks))

# M1: the place counted in walk order, every leaf before the sub-value, where the
# rank within the leaf's eltype is due.
mutant("m1_walk_order", [("src/readers.jl",
    "addr.offsets[findfirst(==(L), cell_eltypes)] + count(==(L), before)",
    "addr.offsets[findfirst(==(L), cell_eltypes)] + length(before)")])

# M2: a seed written by rebuilding the cell: the root cell gathered, the leaf
# replaced through the constructors on the way down, the cell scattered whole.
mutant("m2_rebuild_seed", [("src/linearize.jl",
    "    _port_type(site) === T && return CellRead(site)\n",
    "    _port_type(site) === T && return (CellRead(site), addr, chain)\n"),
  ("src/linearize.jl",
    "_site_key(::Val{:u}, entry::CellRead) = entry.addr\n",
    "_site_key(::Val{:u}, entry::CellRead) = entry.addr\n_site_key(::Val{:u}, entry::Tuple) = first(entry).addr\n"),
  ("src/linearize.jl",
    "_site_value(exec::Executor, site::CellRead) = ForwardDiff.value(_read(site, exec))\n",
    "_site_value(exec::Executor, site::CellRead) = ForwardDiff.value(_read(site, exec))\n"
    "_site_value(exec::Executor, site::Tuple) = _site_value(exec, first(site))\n"
    "function _seed_site!(exec::Executor, site::Tuple, seed)\n"
    "    _, addr, chain = site\n"
    "    scatter_cell!(exec.store, addr, _mutant_rebuilt(gather_cell(exec.store, addr), chain, seed))\n"
    "end\n"
    "_mutant_rebuilt(x, ::Tuple{}, seed) = seed\n"
    "function _mutant_rebuilt(x, chain::Tuple, seed)\n"
    "    step = first(chain)\n"
    "    x isa StaticArray && step isa Tuple && return Base.setindex(x, _mutant_rebuilt(x[step...], Base.tail(chain), seed), step...)\n"
    "    k = step isa Symbol ? Base.fieldindex(typeof(x), step) : only(step)\n"
    "    parts = ntuple(i -> i == k ? _mutant_rebuilt(getfield(x, i), Base.tail(chain), seed) : getfield(x, i), fieldcount(typeof(x)))\n"
    "    x isa Tuple ? parts : x isa NamedTuple ? typeof(x)(parts) : typeof(x)(parts...)\n"
    "end\n")])

# M3: the scalar check dropped, so a leaf fixed at `Float64` is taken as a site.
mutant("m3_no_scalar_check", [("src/linearize.jl",
    "    _port_type(site) === T && return CellRead(site)\n",
    "    return CellRead(site)\n")])

# M4: a tuple's index step refused, as on master.
mutant("m4_tuple_refused", [("src/readers.jl",
    "        elseif in_hand isa DataType && in_hand <: Tuple && isconcretetype(in_hand)\n",
    "        elseif false\n")])

# M5: the duplicate's key taken from the spelling.
mutant("m5_key_spelling", [("src/linearize.jl",
    "            site = _site_key(Val(list), entry)\n",
    "            site = list === :u ? (read.head, Tuple(read.steps)) : _site_key(Val(list), entry)\n")])

# M6: a read that gathers the whole cell and steps: the table entry keeps the
# cell's address and the chain, as on master, and the seed sites keep theirs.
mutant("m6_whole_gather", [("src/readers.jl",
    "struct CellRead{A}\n    addr::A\nend\n",
    "struct CellRead{A,C}\n    addr::A\nend\nCellRead(addr::A) where {A} = CellRead{A,()}(addr)\n"),
  ("src/readers.jl",
    "@inline _read(entry::CellRead, store::StoreBundle) = gather_cell(store, entry.addr)\n",
    "@inline _read(entry::CellRead{A,C}, store::StoreBundle) where {A,C} = walk_steps(gather_cell(store, entry.addr), Val(C))\n"),
  ("src/readers.jl",
    "    CellRead(_location(act.layout.addr[(selector.path, head)], chain))\n",
    "    addr = act.layout.addr[(selector.path, head)]\n    CellRead{typeof(addr),chain}(addr)\n"),
  ("src/readers.jl",
    "    chain === nothing && return nothing\n    CellRead(_location(addr, chain))\n",
    "    chain === nothing && return nothing\n    CellRead{typeof(addr),chain}(addr)\n"),
  ("src/readers.jl",
    "_home_value(@nospecialize(entry::CellRead), exec::Executor) = gather_cell(exec.store, entry.addr)\n"
    "_home_value(@nospecialize(entry::CellRead), store::StoreBundle) = gather_cell(store, entry.addr)\n",
    "_home_value(@nospecialize(entry::CellRead), exec::Executor) = _walk_data(gather_cell(exec.store, entry.addr), last(typeof(entry).parameters))\n"
    "_home_value(@nospecialize(entry::CellRead), store::StoreBundle) = _walk_data(gather_cell(store, entry.addr), last(typeof(entry).parameters))\n"),
  ("src/linearize.jl",
    "    _check_seedable(read, _port_type(entry.addr), diags) || return nothing\n    k = findfirst",
    "    _check_seedable(read, last(resolve_leaf(_port_type(entry.addr), Tuple(read.steps))), diags) || return nothing\n    k = findfirst"),
  ("src/linearize.jl",
    "    leaf_type = _port_type(entry.addr)\n    leaf_type <: Real ||",
    "    leaf_type = last(resolve_leaf(_port_type(entry.addr), Tuple(read.steps)))\n    leaf_type <: Real ||"),
  ("src/linearize.jl",
    "    CellRead(_location(act.layout.addr[(selector.path, read.head)], Tuple(read.steps)))\n",
    "    addr = act.layout.addr[(selector.path, read.head)]\n    CellRead{typeof(addr),Tuple(read.steps)}(addr)\n"),
  ("src/sim.jl",
    "    column = Vector{_port_type(entry.addr)}(undef, length(snapshots))\n",
    "    column = Vector{typeof(_read(entry, first(snapshots).store))}(undef, length(snapshots))\n")])
print("made")
