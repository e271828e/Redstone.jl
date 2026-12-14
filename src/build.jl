# The build pipeline, from the `Structure` (`structure.jl`) to a compiled
# executor: the declarations, the probes, the execution order, the cell layout,
# the `Build` and its activations, and entry compilation per deployment.
# Design: §5.5, §9.2, §9.3, D-315.

# --- 1. declarations at the activation scalar ---------------------------------

struct Decls
    x::Any                 # continuous state, walked to the activation scalar; `nothing` if none
    s::Any                 # discrete state, pinned wholesale (D-195); `nothing` if none
    ins::Any               # face => type, retyped at the activation scalar (D-263); one type when bare (D-437)
    outs::Any              # port => type, retyped at the activation scalar (D-263); one type when bare (D-437)
end

# Design: D-437.
"""A row's input contracts by face name, a bare one's under its default face."""
keyed_ins(decl::Decls) = _keyed(decl.ins, default_name(u_types))
"""A row's output contracts by port name, a bare one's under its default face."""
keyed_outs(decl::Decls) = _keyed(decl.outs, default_name(y_types))

state_decls(decl::Decls, tier::Tier) = tier === CONTINUOUS ? decl.x : decl.s

# Design: D-263.
function declarations(@nospecialize(comp), tier::Tier, ::Type{T}) where {T}
    tier === CONTINUOUS ?
        Decls(retype_value(T, invoke_declaration(x_init, comp)), nothing,
              contract_at(u_types, comp, tier, T), contract_at(y_types, comp, tier, T)) :
        Decls(nothing, invoke_declaration(s_init, comp),
              contract_at(u_types, comp, tier), contract_at(y_types, comp, tier))
end

# --- 2. probing ---------------------------------------------------------------

# Design: §5.3, §9.3, §9.4, D-220.
# The bundles' `Δt = 1.0` is a placeholder, since `Δt` in seconds does not exist
# until the `Deployment` binds `Δt_base`, and the probe checks types.
"""
Probe `y_state` for every component and return its stage-1 products, empty
where the component is frozen or has no `y_state`.
"""
function probe_stage1(structure::Structure, decls::Vector{Decls},
                      workspaces::Vector, mstores::Vector, ::Type{T}) where {T}
    # A closure created per component never captures the instance, which would
    # make it a type, and a compile, per component type. It reads it in the
    # frame.
    map(enumerate(structure.components)) do (ci, entry)
        path, decl = entry.path, decls[ci]
        at_component(path) do
            comp = entry.instance
            _frozen(entry.tier, T) && return NamedTuple()
            has_stage(y_state, comp) || return NamedTuple()
            stage = String(nameof(y_state))
            bundle_fields = bundle_names(y_state, comp, entry.tier, ())
            returned = invoke_probed(y_state, :y_state, path, comp, entry.tier,
                                     _bundle_values(bundle_fields, decl, NamedTuple(), NamedTuple(),
                                                    T; ws = workspaces[ci], m = mstores[ci],
                                                    Δt = 1.0))
            # The declared shape picks the law (§9.3, D-437).
            if !is_bare(decl.outs)
                returned isa NamedTuple ||
                    throw(DiagnosticError(ConformanceFailure(path = path, what = stage,
                                                        reason = :return_type, shape = :ports,
                                                        observed = typeof(returned))))
                isempty(returned) && throw(DiagnosticError(DeadStage(path = path, stage = stage)))
            end
            y = _keyed_return(decl.outs, returned)
            _check_ports(path, stage, y, keyed_outs(decl), T)
            _embed_ports(y, keyed_outs(decl), T)
        end
    end
end

# Design: §5.2, D-437.
"""The probe bundle, from `u`, `y1` and `y` keyed as the products are."""
function _bundle_values(bundle_fields, decl::Decls, u, y1, ::Type{T}; y = NamedTuple(),
                        ws = nothing, m = nothing, Δt = 0.0) where {T}
    field_values = map(bundle_fields) do field
        field === :x   ? decl.x :
        field === :s   ? decl.s :
        field === :m   ? m[] :
        field === :u   ? _bundle_side(decl.ins, u) :
        field === :y_x ? _bundle_side(decl.outs, y1) :
        field === :y_s ? _bundle_side(decl.outs, y1) :
        field === :y   ? _bundle_side(decl.outs, y) :
        field === :ws  ? ws :
        field === :t   ? zero(T) :
        field === :Δt  ? Δt : throw(InternalInvariant("no probe source for $field"))
    end
    NamedTuple{bundle_fields}(field_values)
end

# Design: §5.2, D-437.
_bundle_side(@nospecialize(contract), side_values::NamedTuple) =
    is_bare(contract) ? only(side_values) : side_values

# Design: D-437.
_keyed_return(@nospecialize(outs), returned) =
    is_bare(outs) ? NamedTuple{(default_name(y_types),)}((returned,)) : returned

# Design: §13.1.
"""Check a stage's returned ports `y` against `outs`, throwing every mismatch at once."""
function _check_ports(path, stage, y::NamedTuple, outs::NamedTuple, ::Type{T}) where {T}
    diags = Diagnostic[]
    for (name, value) in pairs(y)
        if !haskey(outs, name)
            push!(diags, UndeclaredReturnField(path = path, stage = stage, name = name,
                                              candidates = collect(keys(outs))))
            continue
        end
        _accepts(outs[name], typeof(value), T) ||
            push!(diags, ConformanceFailure(path = path, what = stage, reason = :field_type,
                                           shape = :ports, field = name,
                                           observed = typeof(value), declared = outs[name],
                                           activation = T))
    end
    isempty(diags) || throw(DiagnosticError(diags))
    nothing
end

# Design: §7.1, §9.3, D-507.
# The probe hands downstream this value, not the stage's literal, or its product
# types diverge from the runtime gather's. It calls no constructor, so it runs
# no user code.
"""
The value a cell holds for an accepted `v` at port type `P`, each `Float64` leaf
at a position `P` declares `T` lifted to `T`.
"""
_embed(::Type{P}, v, ::Type{T}) where {P,T} =
    typeof(v) === P ? v :
    reconstruct(P, Any[lt === T && l isa Float64 ? T(l) : l
                       for (lt, l) in zip(leaf_types(P), _leaf_values(v))], 0)

_embed_ports(y::NamedTuple, outs::NamedTuple, ::Type{T}) where {T} =
    NamedTuple{keys(y)}(map(n -> _embed(outs[n], y[n], T), keys(y)))

# --- 2b. the store homes (§7.1, §8.3, D-252) ----------------------------------

# Design: §5.3, §7.1, §7.3.
"""
The tier's state homes in merge order, `(x, m)` or `(s,)`, each `nothing` where
the component has none, given `m` as the probe-scoped `Ref` or `nothing`.
"""
_homes(decl::Decls, tier::Tier, m) =
    tier === CONTINUOUS ? (x = decl.x, m = m === nothing ? nothing : m[]) : (s = decl.s,)

# Design: §8.3, D-438.
_state_fields(homes::NamedTuple) =
    Symbol[name for (letter, home) in pairs(homes) for (name, _) in store_fields(home, letter)]

# --- 3. the nominal evaluation's products -------------------------------------

# Design: §5.3, §8.2, §9.1, §13.8, D-012, D-253, D-261, D-500.
# `edges` keeps each dependence's port and face, which Kahn discards, for the
# cycle diagnostics.
"""
The `Outputs` and its execution order, throwing one `AlgebraicCycle` per
strongly connected cluster on a stall.
"""
function _outputs(structure::Structure, decls::Vector{Decls}, stage1::Vector)
    n_components = length(structure.components)
    ports = [Symbol[keys(keyed_outs(decls[ci]))...] for ci in 1:n_components]
    stage1_names = [Symbol[keys(stage1[ci])...] for ci in 1:n_components]
    stage2_names = [filter(∉(stage1_names[ci]), ports[ci]) for ci in 1:n_components]
    dependencies = [Int[] for _ in 1:n_components]
    # per consumer: (producer, port, face)
    edges = [Tuple{Int,Symbol,Symbol}[] for _ in 1:n_components]
    for (ci, entry) in enumerate(structure.components)
        has_stage(y_feedthrough, entry.instance) || continue
        # A face `y_feedthrough` does not receive adds no dependence (§8.2, D-500).
        for face in feedthrough_faces(entry.instance, entry.tier)
            (producer_path, producer_port) = terminal_producer(structure, (entry.path, face))
            isempty(producer_path) && continue           # a root input: no producer to wait for
            producer_ci = index_of(structure, producer_path)
            # stage-1 position: no dependence
            haskey(stage1[producer_ci], producer_port) && continue
            push!(dependencies[ci], producer_ci)
            push!(edges[ci], (producer_ci, producer_port, face))
        end
    end

    order = Int[]
    ready = [ci for ci in 1:n_components if isempty(dependencies[ci])]
    remaining = Set(1:n_components)
    while !isempty(ready)
        ci = popfirst!(ready)
        push!(order, ci)
        delete!(remaining, ci)
        for cj in collect(remaining)
            if ci in dependencies[cj]
                dependencies[cj] = filter(!=(ci), dependencies[cj])
                isempty(dependencies[cj]) && push!(ready, cj)
            end
        end
    end

    isempty(remaining) ||
        throw(DiagnosticError(_cycle_diagnostics(structure, edges, remaining)))
    Outputs([ComponentOutputs(entry.path, stage1_names[ci], stage2_names[ci])
             for (ci, entry) in enumerate(structure.components)], order)
end

# Design: §13.8, D-012.
"""One `AlgebraicCycle` per nontrivial strongly connected cluster of `remaining`."""
function _cycle_diagnostics(structure::Structure, edges::Vector{Vector{Tuple{Int,Symbol,Symbol}}},
                            remaining::Set{Int})
    nodes = sort!(collect(remaining))
    successors = [Int[] for _ in structure.components]  # producer → consumer, inside the residue
    for ci in nodes, (producer_ci, _, _) in edges[ci]
        producer_ci in remaining && push!(successors[producer_ci], ci)
    end
    for ci in nodes
        successors[ci] = sort!(unique(successors[ci]))
    end

    clusters = Tuple{Int,AlgebraicCycle}[]
    for scc in _tarjan(nodes, successors)
        length(scc) > 1 || first(scc) in successors[first(scc)] || continue
        member_set = Set(scc)
        order = _cluster_walk(scc, successors, member_set)
        position = Dict(ci => i for (i, ci) in enumerate(order))
        wires = Tuple{Int,Int,Symbol,Symbol}[]
        for ci in order, (producer_ci, producer_port, face) in edges[ci]
            producer_ci in member_set &&
                push!(wires, (position[producer_ci], position[ci], producer_port, face))
        end
        sort!(wires)
        path_at(ci) = structure.components[ci].path
        cycle = AlgebraicCycle(members = String[path_at(ci) for ci in order],
                               wires = [_named(path_at(order[producer_position]), port_name, "/") =>
                                        _named(path_at(order[consumer_position]), face_name, "/")
                                        for (producer_position, consumer_position,
                                             port_name, face_name) in wires])
        push!(clusters, (minimum(scc), cycle))
    end
    sort!(clusters; by = first)
    Diagnostic[cycle for (_, cycle) in clusters]
end

"Tarjan's algorithm over `nodes`, recursive: the strongly connected components."
function _tarjan(nodes::Vector{Int}, successors::Vector{Vector{Int}})
    index, low, on_stack, stack, sccs = Dict{Int,Int}(), Dict{Int,Int}(), Set{Int}(), Int[], Vector{Int}[]
    function strong!(node)
        index[node] = low[node] = length(index) + 1
        push!(stack, node)
        push!(on_stack, node)
        for successor in successors[node]
            if !haskey(index, successor)
                strong!(successor)
                low[node] = min(low[node], low[successor])
            elseif successor in on_stack
                low[node] = min(low[node], index[successor])
            end
        end
        if low[node] == index[node]
            scc = Int[]
            while true
                member = pop!(stack)
                delete!(on_stack, member)
                push!(scc, member)
                member == node && break
            end
            push!(sccs, scc)
        end
    end
    for node in nodes
        haskey(index, node) || strong!(node)
    end
    sccs
end

# Its order relies on `_cycle_diagnostics` sorting each `successors` list.
"The cluster's members in walk order: a cluster is strongly connected, so one walk reaches all."
function _cluster_walk(scc::Vector{Int}, successors::Vector{Vector{Int}}, member_set::Set{Int})
    order, seen = Int[], Set{Int}()
    function visit!(node)
        push!(seen, node)
        push!(order, node)
        for successor in successors[node]
            successor in member_set && !(successor in seen) && visit!(successor)
        end
    end
    visit!(minimum(scc))
    order
end

# --- 4. cell layout (§6.1, §8.6, §9.3, §11.3, D-168, D-236) -------------------

# Design: §13.5, D-316.
"""A stop request's publishing component, its `StopFlag` port and its `stop_reason`."""
struct Requester
    path::String
    port::Symbol
    reason::String
end

struct Layout
    addr::Dict{Tuple{String,Symbol},Any}     # (path, port|face) => CellAddr
    root_inputs::Vector{Tuple{Symbol,Any}}   # root inputs, with their probe values
    sizes::Vector{Pair{DataType,Int}}        # leaf eltype => buffer length, name-sorted
    xblocks::Vector{UnitRange{Int}}          # per component: its range in the flat `x` buffer, empty where it owns none
    requesters::Vector{Requester}            # entry `i` owns offset `i - 1` of the `StopFlag` buffer (§13.5, D-316)
    bare_outputs::Set{String}                # the primitives whose `y_types` is bare, `signal`'s default head (D-437)
    component_paths::Vector{String}          # every component's path, assemblies and the root included, what a read's path resolves against (D-440)
end

# Design: Appendix B, D-440, D-489.
"""
Throw `PathResolution` unless `path` is one of `paths`, its did-you-mean from
the longest known prefix and the children it has.
"""
function refuse_path(call::Symbol, paths::Vector{String}, path::String)
    path in paths && return nothing
    segments = split(path, '/')
    stop = findlast(i -> join(segments[1:i], '/') in paths, 1:length(segments)-1)
    owner = stop === nothing ? "" : join(segments[1:stop], '/')
    segment = String(segments[stop === nothing ? 1 : stop + 1])
    below(p) = isempty(owner) ? p : (startswith(p, owner * "/") ? p[length(owner)+2:end] : nothing)
    candidates = unique!(sort!(String[first(split(tail, '/'))
                                      for tail in filter(!isnothing, map(below, paths)) if !isempty(tail)]))
    throw(DiagnosticError(PathResolution(entry = "`$call`", spelling = path, reason = :unknown_child,
                                         owner = _at_path(owner), segment = segment,
                                         candidates = candidates)))
end

# Design: §13.1, §13.9, D-507, D-519.
"""The cell `Layout` at `T`, throwing every placement refusal at once."""
function cell_layout(structure::Structure, decls::Vector{Decls}, ::Type{T}) where {T}
    addr = Dict{Tuple{String,Symbol},Any}()
    root_inputs = Tuple{Symbol,Any}[]
    offsets = Dict{DataType,Int}()
    # The barrier throws before the alias pass, which would look up an address
    # placement never made.
    diags = Diagnostic[]
    function place!(path, site::Symbol, name, ::Type{P}) where {P}
        refused = refused_position(P)
        if refused !== nothing
            cause, position, _ = refused
            push!(diags, IllegalPortType(path = path, site = site, name = name, declared = P,
                                         reason = cause, position = position))
            return false
        end
        # A leaf address names every field the walk opens (§8.2, §14.4, D-511).
        misnamed = misnamed_position(P)
        if misnamed !== nothing
            position, field_name = misnamed
            push!(diags, IllegalName(path = path, site = :field, name = field_name,
                                     declaration = site === :port ? :y_types : site, entry = name,
                                     position = position, declared = P))
            return false
        end
        leaves = leaf_types(P)
        if isempty(leaves)
            push!(diags, IllegalPortType(path = path, site = site, name = name, declared = P))
            return false
        end
        # A nested `StopFlag` would have no roster entry (§13.5, D-316).
        if P !== StopFlag && StopFlag in leaves
            push!(diags, IllegalPortType(path = path, site = site, name = name, declared = P,
                                         reason = :stop_flag_nested))
            return false
        end
        eltypes = leaf_eltypes(P)
        addr[(path, name)] = CellAddr{P,length(eltypes)}(Tuple(get(offsets, L, 0) for L in eltypes))
        for L in eltypes
            offsets[L] = get(offsets, L, 0) + count(==(L), leaves)
        end
        true
    end
    for (entry, decl) in zip(structure.components, decls)
        for (port_name, P) in pairs(keyed_outs(decl))
            place!(entry.path, :port, port_name, P)
        end
    end
    # Each root input's consumer entries, grouped in one pass over the faces: a
    # scan per root input costs the faces times the root inputs.
    root_consumers = Dict{Symbol,Vector{Any}}(face => Any[] for face in structure.root_inputs)
    for (ci, entry) in enumerate(structure.components),
        (consumer_face, input_type) in pairs(keyed_ins(decls[ci]))
        refused = _entry_refusal(:face, input_type)
        if refused !== nothing
            cause, position, _ = refused
            push!(diags, IllegalPortType(path = entry.path, site = :face, name = consumer_face,
                                         declared = input_type, reason = cause,
                                         position = position))
        end
        producer_path, root_face = terminal_producer(structure, (entry.path, consumer_face))
        isempty(producer_path) && push!(root_consumers[root_face], input_type)
    end
    for (i, face) in enumerate(structure.root_inputs)
        cell_type = _root_input_cell(structure, root_consumers[face], i, T)
        # A refused `cell_type` is its concrete consumers' declaration, which
        # each consumer's face has named above (D-520).
        refused_position(cell_type) === nothing || continue
        # A root input carrying a `StopFlag` is refused (§12.1, §13.5, D-316).
        if StopFlag in leaf_types(cell_type)
            push!(diags, IllegalPortType(path = "", site = :root_input, name = face,
                                         declared = cell_type, reason = :stop_flag_at_root))
            continue
        end
        place!("", :root_input, face, cell_type) || continue
        # Synthesized at the declared type, never the cell's, so user code never
        # meets the activation's scalar (§9.3, D-501).
        declared = structure.root_types[i]
        value = try
            synthesize_probe_value(declared)
        catch err
            if err isa ProbeValueMiss
                push!(diags, MissingProbeValue(face = face, declared = declared,
                                               reason = err.reason, inner = err.inner,
                                               observed = err.observed))
                continue
            elseif err isa DiagnosticError{UserCodeFraming} && err.carried.inner !== nothing
                framing = err.carried
                throw(DiagnosticError(UserCodeFraming(fn = framing.fn, face = face,
                                                      inner = framing.inner,
                                                      cause = framing.cause)))
            end
            rethrow()
        end
        # The lift runs no user code, so it takes no frame (see `_embed`).
        push!(root_inputs, (face, _embed(cell_type, value, T)))
    end
    isempty(diags) || throw(DiagnosticError(diags))
    # Assembly output faces alone: a primitive's input face enters nothing, since
    # a primitive below the root may share a key between its contracts (D-210).
    for level in structure.levels, face in _boundary_outputs(level)
        addr[(level.path, face)] = addr[terminal_producer(structure, (level.path, face))]
    end
    sizes = sort!([L => n for (L, n) in offsets]; by = p -> string(first(p)))
    # The one home every `x` offset is read from (§7.1, §13.4, D-261).
    xblocks, n_x = UnitRange{Int}[], 0
    for (decl, entry) in zip(decls, structure.components)
        width = entry.tier === CONTINUOUS ? nleaves(typeof(decl.x)) : 0
        push!(xblocks, (n_x+1):(n_x+width))
        n_x += width
    end
    # The stop-request roster (§13.5, D-316). Each entry sits at the slot its
    # cell's offset names, never at its place in the walk.
    requesters = Vector{Requester}(undef, get(offsets, StopFlag, 0))
    for (entry, decl) in zip(structure.components, decls)
        flag_ports = Symbol[port_name for (port_name, P) in pairs(keyed_outs(decl)) if P === StopFlag]
        isempty(flag_ports) && continue
        reason = at_component(() -> invoke_declaration(stop_reason, entry.instance), entry.path)
        for port_name in flag_ports
            requesters[addr[(entry.path, port_name)].offsets[1] + 1] =
                Requester(entry.path, port_name, reason)
        end
    end
    all(i -> isassigned(requesters, i), eachindex(requesters)) ||
        throw(InternalInvariant("a `StopFlag` offset with no requester"))
    bare_outputs = Set{String}(entry.path for (entry, decl) in zip(structure.components, decls)
                               if is_bare(decl.outs))
    component_paths = unique!(String[String[level.path for level in structure.levels];
                                     String[entry.path for entry in structure.components]])
    Layout(addr, root_inputs, sizes, xblocks, requesters, bare_outputs, component_paths)
end

# Design: D-168, D-236.
"""
The cell type of the root input at `root_index`, its type walked to `T` where
every consumer admits that, its own type otherwise.
"""
function _root_input_cell(structure::Structure, consumer_types::Vector{Any}, root_index::Int,
                          ::Type{T}) where {T}
    P_F = structure.root_types[root_index]
    walked_type = _walked_type(T, P_F)
    walked_type === nothing && return P_F
    all(input_type -> _accepts_wire(input_type, walked_type, T), consumer_types) ? walked_type : P_F
end

# Design: §8.2, §13.7, §13.9, §14.10, D-168, D-468, D-506.
# It reads the `Structure` alone, so `show`, the descriptor and a failure past
# the structure step share it.
"""Each root input's pinning consumers at `T`, in the order of `structure.root_inputs`."""
function pinning_consumers(structure::Structure, ::Type{T} = ProbeDual) where {T}
    pinning = [@NamedTuple{path::String, port::Symbol, tier::Tier}[] for _ in structure.root_inputs]
    walked_types = [_walked_type(T, root_type) for root_type in structure.root_types]
    for entry in structure.components
        for (face, input_type) in pairs(declared_at(u_types, entry.instance, entry.tier, T))
            producer_path, root_face = terminal_producer(structure, (entry.path, face))
            isempty(producer_path) || continue
            k = findfirst(==(root_face), structure.root_inputs)
            # With no walked type, the entry's own walk stands in (D-506).
            candidate = walked_types[k] !== nothing ? walked_types[k] :
                        _walked_type(T, declared_at(u_types, entry.instance, entry.tier)[face])
            pins = candidate === nothing || !_accepts_wire(input_type, candidate, T)
            pins && push!(pinning[k], (path = entry.path, port = face, tier = entry.tier))
        end
    end
    pinning
end

# --- 5. the Build artifact and its activations (§9.2, §9.4) ---------------------

# Design: §9.1, §9.3, §9.4.
"""One activation's declarations, probe products and cell layout at a scalar `T`."""
struct Activation{T}
    decls::Vector{Decls}
    products::Vector{NamedTuple}   # complete probe products, per component, a bare port's keyed `y`
    layout::Layout
end

# Design: §9.1.
"""One component's entry in an `Outputs`."""
struct ComponentOutputs
    path::String
    stage1::Vector{Symbol}
    stage2::Vector{Symbol}
end

# Design: §8.3.
_ports(entry::ComponentOutputs) = vcat(entry.stage1, entry.stage2)

# Design: §9.1, D-253, D-261.
"""
    Outputs

The output [port](@ref g-port) names each [component](@ref g-component)'s
[stages](@ref g-stage-function) produce, and the order the components run in.

`Outputs` is a product of the [nominal evaluation](@ref g-nominal). Read it off
a [`Build`](@ref) as `build.outputs`. It holds names only and does not depend on
the scalar type. A reader that wants a list of port names takes it from here
rather than from an [activation](@ref g-activation).

An `Outputs` holds these fields.

- `components`: one entry per [primitive](@ref g-primitive), in the order the
  build walks the tree.
- `order`: the [execution order](@ref g-execution-order) over the indices of
  `components`.

Each entry holds these fields.

- `path`: the component's path.
- `stage1`: the ports [`y_state`](@ref) returns, in the return's order.
- `stage2`: the declared remainder, in [`y_types`](@ref) order.

The concatenation of `stage1` and `stage2` is the order of the component's
products.
"""
struct Outputs
    components::Vector{ComponentOutputs}   # in walk order; the index is `ci`
    order::Vector{Int}                     # the execution order over `ci`
end

# Design: §9.1, §10.4.
"""One component's entry in an `Events`."""
struct ComponentEvents
    path::String
    policies::NamedTuple   # event name => :non_localized | :localized
    bundle::Tuple
end

# Design: §9.1, D-253.
"""
    Events

The detection policy of each [component](@ref g-component)'s
[events](@ref g-state-event), and the field names of its event
[bundle](@ref g-bundle).

`Events` is the other product of the [nominal evaluation](@ref g-nominal). Read
it off a [`Build`](@ref) as `build.events`. Like [`Outputs`](@ref), it holds
names only and does not depend on the scalar type.

Its one field, `components`, holds one entry per [primitive](@ref g-primitive),
in the order the build walks the tree, so one index addresses it and `Outputs`
alike.

Each entry holds these fields.

- `path`: the component's path.
- `policies`: a `NamedTuple` from each event name, in declaration order, to the
  detection policy its [guard](@ref g-guard)'s return form fixes,
  `:non_localized` for a `Bool` guard checked at step
  [boundaries](@ref g-boundary) only, or `:localized` for a guard returning a
  `Float64`, whose crossing is located in time.
- `bundle`: the field names of the event bundle, `()` where the component
  declares no events.
"""
struct Events
    components::Vector{ComponentEvents}
end

# Design: §9.1, §9.2, §9.4.
"""
    Build

The artifact [`build`](@ref) produces, the checked
[contract](@ref g-contract) of a [component](@ref g-component) tree before any
grid is fixed.

A build holds these fields, none of which depends on the scalar type.

- `structure`: the [`Structure`](@ref).
- `outputs`: the [`Outputs`](@ref).
- `events`: the [`Events`](@ref).

A build also holds its [activations](@ref g-activation) and the warnings its
construction raised, read with [`warnings`](@ref). `build` makes the
[nominal](@ref g-nominal) `Float64` activation, and a build derives any other at
first request and keeps it.

Everything in a build is settled before [`Δt_base`](@ref g-dt_base) exists.
[`Δt_frame`](@ref g-dt_frame), `Δt_base` and the integration algorithm are the
[`Deployment`](@ref)'s.

A build is immutable apart from its activation cache, whose insertion is safe
across tasks. One build backs any number of deployments and [`Model`](@ref)s,
concurrently, each materializing its own [stores](@ref g-store) and
[buffers](@ref g-buffer).

See also [`descriptor`](@ref).
"""
struct Build
    structure::Structure
    outputs::Outputs
    events::Events
    activations::Dict{DataType,Any}   # keyed by scalar type, the nominal `Float64` entry included
    lock::ReentrantLock               # guards `activations` (§9.4's torn-state guarantee)
    warnings::Vector{Diagnostic}      # the warnings the build raised (§9.1, D-250)
end

# Design: §9.4.
"""The probe scalar's tag, which keeps its activation apart from trim's and a user's."""
struct ProbeTag end

# Design: §9.4, §14.10, D-099, D-272.
"""
    ProbeDual

The framework's public canonical [probe](@ref g-probe) scalar, the concrete
`ForwardDiff.Dual{ProbeTag,Float64,1}`.

`ProbeDual` is the one concrete `Dual` a test lists to check that a
[component](@ref g-component) tree types at a dual number, as in
`build(root; activations = (Float64, ProbeDual))`. A concrete scalar keys an
[activation](@ref g-activation), and the bare `Dual`, a `UnionAll`, can key
none.

Its width is one because the check tests that the tree's types follow the
scalar, not any particular Jacobian. [`linearize`](@ref) sets its own width with
its `width` keyword.
"""
const ProbeDual = ForwardDiff.Dual{ProbeTag,Float64,1}

# Design: §9.1, §9.4, §9.7, §13.9, D-250, D-253, D-259, D-289, D-434.
"""
    build(root::AbstractComponent; activations::Tuple = ()) -> Build

Check a [component](@ref g-component) tree and return its [`Build`](@ref), with
no grid chosen yet.

`build` runs the [structure step](@ref g-structure), the
[nominal evaluation](@ref g-nominal) and the eager
[activations](@ref g-activation). The structure step flattens the tree,
classifies its components and type-checks the wires into the
[`Structure`](@ref). The nominal evaluation [probes](@ref g-probe) every user
function. It returns the [`Outputs`](@ref), the [`Events`](@ref) and the nominal
activation. Nothing here needs [`Δt_frame`](@ref g-dt_frame),
[`Δt_base`](@ref g-dt_base) or the
algorithm, which are the [`Deployment`](@ref)'s.

A tree the build rejects is refused as one `DiagnosticError` that carries every
diagnostic the failing step found, and the warnings raised so far. A build that
succeeds logs each warning once and keeps it, read with [`warnings`](@ref).

# Keywords

- `activations`: the scalar types whose activations are made at once instead
  of at first request, such as `(Float64, ProbeDual)` in a test that checks the
  tree types at a dual number.

See also [`ProbeDual`](@ref), [`descriptor`](@ref), [`Model`](@ref),
[`Simulation`](@ref).
"""
Base.@nospecializeinfer function build(@nospecialize(root::AbstractComponent);
                                       activations::Tuple = ())
    # One `BUILD_WARNINGS` binding around all three steps (§9.1, D-250).
    raised_warnings = Diagnostic[]
    # Hoisted out of the closure so the catch below can attach it to a carrier
    # leaving past the structure step.
    structure = nothing
    built = try
        with(BUILD_WARNINGS => raised_warnings) do
            diags = Diagnostic[]
            draft = StructureDraft(root)
            flatten_tree!(draft, root, diags)    # structure, tiers, claims, the obligation check
            _check_trial_binding(draft, diags)   # some deployment binds it (§9.1, D-465)
            _check_event_declarations(draft, diags)
            # The wire pass needs a clean walk's wiring (§13.1, D-229).
            isempty(diags) || throw(DiagnosticError(diags))
            root_types = _check_wires(draft, diags)
            # The structure step's barrier (§13.1, D-229).
            isempty(diags) || throw(DiagnosticError(diags))
            structure = Structure(draft, root_types)   # the artifact, complete at construction (D-261)
            outputs, events, nominal = _nominal(structure)
            built = Build(structure, outputs, events, Dict{DataType,Any}(Float64 => nominal),
                          ReentrantLock(), raised_warnings)
            for scalar in activations
                activation(built, scalar)
            end
            built
        end
    catch err
        # Only the entry point knows the build's warnings and whether the
        # structure step completed, so the rewrap sits here, not at a barrier.
        err isa DiagnosticError &&
            throw(DiagnosticError(err.carried, raised_warnings, structure))
        rethrow()
    end
    # Each warning is logged once, at return (Appendix C, `logged`).
    for warning in raised_warnings
        @warn logline(warning)
    end
    built
end

# Design: §8.2, §13.1.
"""Check that every event has a guard and a handler method, collecting into `diags`."""
function _check_event_declarations(draft::StructureDraft, diags::Vector{Diagnostic})
    # By index, since a closure must not capture the instance (see `_walk!`).
    for (ci, path) in enumerate(draft.paths)
        at_component(path) do
            comp = draft.instances[ci]
            for (name, event) in pairs(invoke_declaration(state_events, comp))
                if !(event isa StateEvent)
                    push!(diags, EventHalfMissing(path = path, event = name,
                                                 reason = :not_an_event, found = _typename(event)))
                    continue                       # neither half exists to look up
                end
                for (half, fn) in ((:guard, event.guard), (:handler, event.handler))
                    # Any method on the component's type counts, whatever its
                    # bundle annotation. One that rejects the bundle fails at the
                    # event probe, by its half.
                    isempty(methods(fn, Tuple{typeof(comp),Any})) &&
                        push!(diags, EventHalfMissing(path = path, event = name, reason = half,
                                                     found = _typename(comp)))
                end
            end
        end
    end
    nothing
end

# --- The structure step's wire pass (§6.1, §9.1, D-236) -----------------------

# Design: §8.2, §9.1.
# It never enters arithmetic.
"""The scalar that tells a contract's walking leaf, typed `Marker`, from a pinned one."""
struct Marker <: Real end
Base.show(io::IO, ::Type{Marker}) = print(io, "T")   # a declaration at the marker prints as written

# Design: §6.1, §13.1, D-236, D-261, D-289, D-315.
"""
Check every resolved wire and root input, collecting into `diags`, and return
the root-input types, `nothing` where every consumer's entry is abstract.
"""
function _check_wires(draft::StructureDraft, diags::Vector{Diagnostic})
    # By index, since a closure must not capture the instance (see `_walk!`).
    conns = [[face => draft.feeds[(draft.paths[ci], face)]
              for face in keys(_contract(u_types, draft.instances[ci]))]
             for ci in eachindex(draft.paths)]
    contracts_at(fn, scalar) = [at_component(() -> declared_at(fn, draft.instances[ci],
                                                               draft.tiers[ci], scalar),
                                             draft.paths[ci])
                                for ci in eachindex(draft.paths)]
    ins_F, outs_F = contracts_at(u_types, Float64), contracts_at(y_types, Float64)
    ins_M, outs_M = contracts_at(u_types, Marker), contracts_at(y_types, Marker)
    index_by_path = Dict(path => ci for (ci, path) in enumerate(draft.paths))
    for (ci, consumer_conns) in enumerate(conns),
        (face, (producer_path, producer_port)) in consumer_conns
        isempty(producer_path) && continue           # a root input: typed below
        producer_ci = index_by_path[producer_path]
        P_F, V_F = ins_F[ci][face], outs_F[producer_ci][producer_port]
        if !_accepts_wire(P_F, V_F, Float64)
            push!(diags, WireTypeMismatch(path = draft.paths[ci], face = face, declared = P_F,
                                          producer_path = producer_path,
                                          producer_port = producer_port, observed = V_F))
            continue        # the walk clause reads a shape the bound clause has vouched for
        end
        draft.tiers[ci] === CONTINUOUS || continue    # D-263's tier scope
        P_M, V_M = ins_M[ci][face], outs_M[producer_ci][producer_port]
        _accepts_wire(P_M, V_M, Marker) && continue
        walking = _walking_leaf(P_M, V_M)
        walking === nothing && continue               # nothing walks: placement refuses the port
        leaf, declared, observed = walking
        push!(diags, WalkingFaceAtFrozenEntry(path = draft.paths[ci], face = face,
                                              producer_path = producer_path,
                                              producer_port = producer_port,
                                              leaf = leaf, declared = declared,
                                              observed = observed))
    end
    root_types = Any[]
    # Each root input's consumers, grouped in one pass over the connections.
    consumers_by_face = Dict(face => (String[], Symbol[], Any[], Any[]) for face in draft.root_inputs)
    for (ci, consumer_conns) in enumerate(conns), (consumer_face, producer) in consumer_conns
        isempty(first(producer)) || continue
        paths, faces, consumer_types, marker_types = consumers_by_face[last(producer)]
        push!(paths, draft.paths[ci]); push!(faces, consumer_face)
        push!(consumer_types, ins_F[ci][consumer_face])
        push!(marker_types, ins_M[ci][consumer_face])
    end
    for face in draft.root_inputs
        paths, faces, consumer_types, marker_types = consumers_by_face[face]
        isempty(paths) && throw(InternalInvariant("root input face `$face` routes to no input"))
        concrete = findall(isconcretetype, consumer_types)
        if isempty(concrete)
            push!(diags, AbstractAtRoot(face = face, paths = paths, declared = consumer_types))
            push!(root_types, nothing)
            continue
        end
        P_F = consumer_types[first(concrete)]
        any(k -> consumer_types[k] !== P_F, concrete) &&
            push!(diags, RootInputTypeConflict(face = face, paths = paths[concrete],
                                               declared = consumer_types[concrete]))
        for k in eachindex(consumer_types)           # abstract co-consumers: both clauses
            k in concrete && continue
            if !_accepts_wire(consumer_types[k], P_F, Float64)
                push!(diags, WireTypeMismatch(path = paths[k], face = faces[k],
                                              declared = consumer_types[k], producer_path = "",
                                              producer_port = face, observed = P_F))
            elseif !_accepts_wire(marker_types[k], P_F, Marker)
                # The walk clause (D-506). A `Pinned` or discrete entry reads
                # at the marker as declared, which the bound clause has just
                # admitted, so only an unpinned continuous entry is refused here.
                push!(diags, WalkingFaceAtFrozenEntry(path = paths[k], face = faces[k],
                                                      producer_path = "", producer_port = face,
                                                      leaf = nothing, declared = marker_types[k],
                                                      observed = P_F))
            end
        end
        push!(root_types, P_F)
    end
    root_types
end

# Design: §8.2, D-238, D-518.
# The leaf lists align, since the bound clause at `Float64` is exact for a
# concrete entry.
"""
The offending leaf as `(name, declared, observed)`, its name `nothing` for an
abstract entry, or `nothing` where placement names the refusal.
"""
function _walking_leaf(::Type{P}, ::Type{V}) where {P,V}
    isconcretetype(P) || return nothing, P, V     # decided on the whole declaration
    # The leaf walk cannot enter a type placement refuses, so placement names it.
    refused_position(P) === nothing && refused_position(V) === nothing || return nothing
    entry_leaves, producer_leaves = leaf_types(P), leaf_types(V)
    offending = findfirst(k -> entry_leaves[k] === Float64 && producer_leaves[k] === Marker,
                          eachindex(entry_leaves))
    offending === nothing &&
        (offending = findfirst(k -> entry_leaves[k] !== producer_leaves[k],
                               eachindex(entry_leaves)))
    offending === nothing && return nothing
    leaf_names(P)[offending], entry_leaves[offending], producer_leaves[offending]
end

# Design: §9.4.
# The lock is held for the lookup and the insertion, never the derivation, so
# racing first requests may derive twice. Every caller gets the first writer's.
"""The activation at `T`, from the build's cache or derived at first request."""
function activation(build::Build, ::Type{T}) where {T}
    hit = @lock build.lock get(build.activations, T, nothing)
    hit === nothing || return hit::Activation{T}
    nominal = (@lock build.lock build.activations[Float64])::Activation{Float64}
    derived = _activate(build.structure, build.outputs, nominal, T)
    (@lock build.lock get!(build.activations, T, derived))::Activation{T}
end

# Design: §9.2, D-250.
"""
    warnings(build::Build) -> Vector{Diagnostic}

Return the warnings raised while the build was constructed.

Each warning was also logged once when [`build`](@ref) returned. The list on
the build is where they stay, so a caller never has to capture the log. For a
deployment's, a model's or a simulation's list, see the other methods of
`warnings`.
"""
warnings(build::Build) = build.warnings

# Design: §9.1, §9.3, D-253, D-259.
"""
Run the nominal evaluation and return its `Outputs`, its `Events` and the
`Float64` activation.
"""
function _nominal(structure::Structure)
    decls = _declarations(structure, Float64)

    mstores = _mstores(structure)
    workspaces = _workspaces(structure, Float64)

    stage1 = probe_stage1(structure, decls, workspaces, mstores, Float64)
    outputs = _outputs(structure, decls, stage1)
    layout = cell_layout(structure, decls, Float64)
    products = probe_stage2(structure, decls, stage1, outputs.order, layout,
                            workspaces, mstores, nothing, Float64)
    nominal = Activation{Float64}(decls, products, layout)
    outputs, probe_events(structure, nominal), nominal
end

# Design: §13.2, D-248.
_declarations(structure::Structure, ::Type{T}) where {T} =
    [at_component(() -> declarations(entry.instance, entry.tier, T), entry.path)
     for entry in structure.components]

# Design: §9.1, §9.4.
function _activate(structure::Structure, outputs::Outputs, nominal::Activation{Float64},
                   ::Type{T}) where {T}
    decls = _declarations(structure, T)
    mstores = _mstores(structure)
    workspaces = _workspaces(structure, T)

    stage1 = probe_stage1(structure, decls, workspaces, mstores, T)
    layout = cell_layout(structure, decls, T)
    products = probe_stage2(structure, decls, stage1, outputs.order, layout,
                            workspaces, mstores, nominal, T)
    Activation{T}(decls, products, layout)
end

# Design: §9.3, §13.2, D-248.
_mstores(structure::Structure) =
    Any[at_component(() -> (m = invoke_declaration(m_init, entry.instance);
                            m === nothing ? nothing : Ref(m)), entry.path)
        for entry in structure.components]

# Design: §8.2, D-077.
_workspaces(structure::Structure, ::Type{T}) where {T} =
    Any[_workspace(entry, T) for entry in structure.components]

_workspace(entry::ComponentEntry, ::Type{T}) where {T} =
    at_component(entry.path) do
        comp = entry.instance                      # read here, not captured: see `probe_stage1`
        _declares_workspace(comp) || return nothing
        invoke_declaration(ws_init, comp, entry.tier === CONTINUOUS ? T : Float64)
    end

# Design: §7.2, §9.4, §14.8, D-213, D-274, D-481,
# `frozen_discrete_walkthrough.md`.
_frozen(tier::Tier, ::Type{T}) where {T} = tier === DISCRETE && T !== Float64

# Design: §9.1, §9.3, §9.4, D-213, D-253, D-481,
# `frozen_discrete_walkthrough.md`.
# The bundles' `Δt = 1.0` is a placeholder (see `probe_stage1`).
"""
Probe stage 2 in execution order, then the update laws and `x_projection`, and
return the complete products, a frozen component's taken from `carry`.
"""
function probe_stage2(structure::Structure, decls::Vector{Decls},
                      stage1, order::Vector{Int}, layout::Layout,
                      workspaces::Vector, mstores::Vector, carry, ::Type{T}) where {T}
    # A product is read by name, never sliced for a name list, which the
    # `Outputs` holds.
    products = NamedTuple[s1 for s1 in stage1]

    # A frozen component's product is the nominal activation's (§9.4).
    for (ci, entry) in enumerate(structure.components)
        _frozen(entry.tier, T) && (products[ci] = carry.products[ci])
    end

    in_values(ci, decl, faces = keys(keyed_ins(decl))) = NamedTuple{tuple(faces...)}(tuple(
        (_probe_input(structure, layout, products, ci, face, keyed_ins(decl)[face], T)
         for face in faces)...))

    for ci in order
        entry = structure.components[ci]
        path, decl = entry.path, decls[ci]
        (has_stage(y_feedthrough, entry.instance) && !_frozen(entry.tier, T)) || continue
        at_component(path) do
            comp, s1 = entry.instance, stage1[ci]      # read here, not captured: see `probe_stage1`
            stage = String(nameof(y_feedthrough))
            bundle_fields = bundle_names(y_feedthrough, comp, entry.tier, tuple(keys(s1)...))
            # The stage receives its unmarked faces alone (§5.2, §8.2).
            received = in_values(ci, decl, feedthrough_faces(comp, entry.tier))
            returned = invoke_probed(y_feedthrough, :y_feedthrough, path, comp, entry.tier,
                                     _bundle_values(bundle_fields, decl, received, s1, T;
                                                    ws = workspaces[ci], m = mstores[ci], Δt = 1.0))
            # The declared shape picks the law, as in `probe_stage1` (§9.3, D-437).
            if !is_bare(decl.outs)
                returned isa NamedTuple ||
                    throw(DiagnosticError(ConformanceFailure(path = path, what = stage,
                                                        reason = :return_type, shape = :namedtuple,
                                                        observed = typeof(returned))))
                isempty(returned) && throw(DiagnosticError(DeadStage(path = path, stage = stage)))
            end
            y2 = _keyed_return(decl.outs, returned)
            _check_ports(path, stage, y2, keyed_outs(decl), T)
            # A port both stages return is written twice (§5.3, §8.3).
            twice = intersect(keys(s1), keys(y2))
            isempty(twice) ||
                throw(DiagnosticError(ProducedByTwoStages(path = path, ports = collect(twice))))
            products[ci] = merge(s1, _embed_ports(y2, keyed_outs(decl), T))
        end
    end

    # Completeness of the declaration set, for every component (§8.2, §13.1).
    diags = Diagnostic[]
    for (ci, entry) in enumerate(structure.components)
        missing_ports = setdiff(keys(keyed_outs(decls[ci])), keys(products[ci]))
        isempty(missing_ports) ||
            push!(diags, DeclaredNotProduced(path = entry.path,
                                            ports = collect(missing_ports),
                                            products = collect(keys(products[ci])),
                                            state_fields = _state_fields(
                                                _homes(decls[ci], entry.tier, mstores[ci]))))
    end
    isempty(diags) || throw(DiagnosticError(diags))

    # The update laws, against the complete table, a frozen one skipped (§9.4).
    empty!(diags)
    for (ci, entry) in enumerate(structure.components)
        path, decl, tier = entry.path, decls[ci], entry.tier
        (state_decls(decl, tier) === nothing || _frozen(tier, T)) && continue
        at_component(path) do
            comp = entry.instance                  # read here, not captured: see `probe_stage1`
            update = update_of(tier)
            bundle_fields = bundle_names(update, comp, tier, tuple(keys(stage1[ci])...))
            bundle = _bundle_values(bundle_fields, decl, in_values(ci, decl), stage1[ci], T;
                                    y = products[ci], ws = workspaces[ci], m = mstores[ci],
                                    Δt = 1.0)
            append!(diags, tier === CONTINUOUS ?
                _check_derivative(path,
                    invoke_probed(x_deriv, :x_deriv, path, comp, tier, bundle),
                    decl.x, T) :
                _check_update(path,
                    invoke_probed(s_update, :s_update, path, comp, tier, bundle), decl.s))
        end
    end
    isempty(diags) || throw(DiagnosticError(diags))

    # `x_projection`, held complete against `X`'s shape at `T` (§5.3, §9.3).
    empty!(diags)
    for (ci, entry) in enumerate(structure.components)
        comp = entry.instance
        has_stage(x_projection, comp) || continue
        path, decl = entry.path, decls[ci]
        append!(diags, at_component(path) do
            _check_state_write(path, "x_projection",
                               invoke_declaration(x_projection, entry.instance, decl.x), decl.x, T)
        end)
    end
    isempty(diags) || throw(DiagnosticError(diags))
    products
end

# Design: §9.3, §13.1, D-438.
# The shape checks return early: a later one means nothing once an earlier one
# fails.
"""Check the state write-back `x⁺` against `x` at `T`, returning its violations."""
function _check_state_write(path, what, x⁺, x, ::Type{T}; event = nothing) where {T}
    # The declared shape picks the law: a bare state is one arrival at its type.
    is_bare(x) &&
        return _accepts(typeof(x), typeof(x⁺), T) ? Diagnostic[] :
               Diagnostic[ConformanceFailure(path = path, what = what, event = event,
                                             reason = :field_type, shape = :state,
                                             field = default_name(x_init),
                                             observed = typeof(x⁺), declared = typeof(x),
                                             activation = T)]
    x⁺ isa NamedTuple ||
        return Diagnostic[ConformanceFailure(path = path, what = what, event = event,
                                             reason = :return_type, shape = :state,
                                             observed = typeof(x⁺))]
    Set(keys(x⁺)) == Set(keys(x)) ||
        return Diagnostic[ConformanceFailure(path = path, what = what, event = event,
                                             reason = :field_set, shape = :state,
                                             observed_fields = collect(keys(x⁺)),
                                             declared_fields = collect(keys(x)))]
    diags = Diagnostic[]
    for field in keys(x)
        _accepts(typeof(x[field]), typeof(x⁺[field]), T) ||
            push!(diags, ConformanceFailure(path = path, what = what, event = event,
                                           reason = :field_type,
                                           shape = :state, field = field,
                                           observed = typeof(x⁺[field]),
                                           declared = typeof(x[field]), activation = T))
    end
    diags
end

# Design: §5.2, §9.1, §9.3, §9.4, §10.4, D-052, D-179, D-253.
"""Probe every guard and handler at the nominal activation and return the `Events`."""
function probe_events(structure::Structure, act::Activation{Float64})
    decls, layout, products = act.decls, act.layout, act.products
    mstores = _mstores(structure)
    workspaces = _workspaces(structure, Float64)
    rows = ComponentEvents[]
    for (ci, entry) in enumerate(structure.components)
        path, decl = entry.path, decls[ci]
        policies, bundle_fields = at_component(path) do
            comp = entry.instance                  # read here, not captured: see `probe_stage1`
            declared_events = invoke_declaration(state_events, comp)
            isempty(declared_events) && return NamedTuple(), ()
            bundle_fields = event_bundle_names(comp)
            u = NamedTuple{tuple(keys(keyed_ins(decl))...)}(tuple(
                (_probe_input(structure, layout, products, ci, face, keyed_ins(decl)[face], Float64)
                 for face in keys(keyed_ins(decl)))...))
            bundle = _bundle_values(bundle_fields, decl, u, NamedTuple(), Float64;
                                    y = products[ci], ws = workspaces[ci], m = mstores[ci])
            # A loop, because a `map` closure would capture the instance (see
            # `probe_stage1`).
            declared_names = tuple(keys(declared_events)...)
            event_policies = Symbol[]
            for name in declared_names
                σ = invoke_probed(declared_events[name].guard, :guard, path, comp,
                                  CONTINUOUS, bundle)
                policy = σ isa Bool ? :non_localized :
                         σ isa Float64 ? :localized :
                         throw(DiagnosticError(GuardForm(path = path, event = name,
                                                    observed = typeof(σ))))
                _check_handler(path, name,
                    invoke_probed(declared_events[name].handler, :handler, path, comp,
                                 CONTINUOUS, bundle),
                    decl, comp)
                push!(event_policies, policy)
            end
            NamedTuple{declared_names}(Tuple(event_policies)), bundle_fields
        end
        push!(rows, ComponentEvents(path, policies, bundle_fields))
    end
    Events(rows)
end

# Design: §5.2, §9.3, §13.1.
"""Check a handler's return against the component's stores, throwing every violation."""
function _check_handler(path, name, returned, decl::Decls, @nospecialize(comp))
    what = "handler"        # the event rides beside it, and the renderer composes the two
    returned isa NamedTuple ||
        throw(DiagnosticError(ConformanceFailure(path = path, what = what, event = name,
                                            reason = :return_type,
                                            shape = :stores, observed = typeof(returned))))
    m₀ = invoke_declaration(m_init, comp)
    stores = Symbol[]
    decl.x === nothing || push!(stores, :x)
    m₀ === nothing || push!(stores, :m)
    diags = Diagnostic[]
    for key in keys(returned)
        key in stores ||
            push!(diags, HandlerReturnKey(path = path, event = name, key = key, stores = stores))
    end
    # Only for a declared store, or the key check's omission is reported twice
    # in different words.
    haskey(returned, :x) && :x in stores &&
        append!(diags, _check_state_write(path, "$what `x`", returned.x, decl.x, Float64;
                                          event = name))
    if haskey(returned, :m) && :m in stores
        if is_bare(m₀)
            # A bare mode store is written whole, at its own type exactly (D-438).
            typeof(returned.m) === typeof(m₀) ||
                push!(diags, ConformanceFailure(path = path, what = "$what `m`", event = name,
                                               reason = :field_type, shape = :mode,
                                               field = default_name(m_init),
                                               observed = typeof(returned.m),
                                               declared = typeof(m₀)))
        elseif !(returned.m isa NamedTuple)
            push!(diags, ConformanceFailure(path = path, what = "$what `m`", event = name,
                                           reason = :return_type, shape = :mode,
                                           observed = typeof(returned.m)))
        else
            for field in keys(returned.m)
                if !haskey(m₀, field)
                    push!(diags, ConformanceFailure(path = path, what = what, event = name,
                                                   reason = :field_set, shape = :mode,
                                                   field = field,
                                                   declared_fields = collect(keys(m₀))))
                elseif typeof(returned.m[field]) !== typeof(m₀[field])
                    push!(diags, ConformanceFailure(path = path, what = what, event = name,
                                                   reason = :field_type, shape = :mode,
                                                   field = field,
                                                   observed = typeof(returned.m[field]),
                                                   declared = typeof(m₀[field])))
                end
            end
        end
    end
    isempty(diags) || throw(DiagnosticError(diags))
    nothing
end

# --- 7. entry compilation, per deployment (§9.2, §9.7) ------------------------

# Design: §7.3, §8.2, D-063.
# Construction and `init!` share this one path. The compiled entries hold these
# `Ref`s, so it writes into each and never replaces one; a store's type stays
# its allocation's.
"""Write the declared defaults into `xbuf` and the allocated `sstores` and `mstores`."""
function establish_defaults!(xbuf::Vector{T}, sstores::Vector, mstores::Vector,
                             components::Vector{ComponentEntry}, decls::Vector{Decls}) where {T}
    offset = 0
    for (ci, (decl, entry)) in enumerate(zip(decls, components))
        if entry.tier === CONTINUOUS
            for leaf_value in _leaf_values(decl.x)
                offset += 1
                xbuf[offset] = T(leaf_value)
            end
        end
        sstores[ci] === nothing || (sstores[ci][] = decl.s)
        mstores[ci] === nothing || (mstores[ci][] = m_init(entry.instance))
    end
    nothing
end

# Design: §9.2, §9.7, §12.6, D-256.
# The stepper's type is the parameter `M` because `stepper.jl` is included after
# this file, which a call tolerates and a field type would not.
"""One executor, the compiled schedule over its own buffers at one scalar."""
struct Executor{T,S,B,CL,EV,M}
    act::Activation{T}     # the layout and probe products it was materialized from
    table::S               # the signal table: cells and root inputs
    xbuf::Vector{T}        # continuous state, the flat buffer (§7.1)
    ẋbuf::Vector{T}        # its derivative, the flat `ẋ` buffer (§7.1)
    sstores::Vector{Any}   # discrete state stores, by component index
    mstores::Vector{Any}   # mode stores, by component index
    clock::CL
    bodies::B              # the phase bodies, closed over the buffers above
    events::EV             # the compiled event set, likewise (nominal only)
    cursor::ExecutionCursor          # §13.4: where execution is, written per dispatch
    chunk_size::Int        # the unroll width it was compiled at, retained so a service
                           # can compile one of its own exactly as this was
    stepper::M             # the seam's backend (§10.2), with its own scratch
    xnext::Vector{T}       # the retained arrival pair (§10.4), xₙ₊₁ saved
    ẋnext::Vector{T}       # ẋₙ₊₁, paid only past a validated trigger
    has_localized::Bool    # any localized event compiled in: the frame loop's fast-path key
end

# Design: §9.4, §14.4.
# A mismatched pairing reaches this fallback method by dispatch, never by a
# runtime test on the hot path.
"""Throw for a product compiled at `T` and handed an executor running at `S`."""
@noinline _activation_mismatch(what::String, ::Type{T}, ::Type{S}) where {T,S} =
    throw(InternalInvariant(
        "this $what was compiled at $T and the executor " *
        "handed to it runs at $S — a service paired its products wrongly (§14.4). The " *
        "offsets, store types and cell addresses it bakes belong to one activation (§9.4), " *
        "and against another's buffer set they would read and write the wrong slot in " *
        "silence; one product is compiled per activation (§9.2)"))

# Design: §9.7, D-518.
initial_blocks(sizes::Vector{Pair{DataType,Int}}) =
    NamedTuple{tuple((_cell_key(L) for (L, _) in sizes)...)}(
        tuple((L <: Enum ? fill(first(instances(L)), n) : zeros(L, n) for (L, n) in sizes)...))

# Design: §9.2, §12.7, D-261.
# `algorithm` takes no default, or a scratch executor built on `RK4()` against a
# `Heun()` deployment would answer wrong with no diagnostic.
# `schedule` is untyped because `deployment.jl` is included after this file.
function compile(build::Build, act::Activation{T}, schedule; chunk_size::Int = 16,
                 algorithm) where {T}
    structure, outputs, decls, layout = build.structure, build.outputs, act.decls, act.layout
    components = structure.components
    D_c, Φ_c, Δt_c = _gates(schedule, structure)

    # Three homes for state, and no store mirrors another (§5.2).
    sstores = Any[entry.tier === DISCRETE && decl.s !== nothing ? Ref(decl.s) : nothing
                  for (decl, entry) in zip(decls, components)]
    mstores = _mstores(structure)
    workspaces = _workspaces(structure, T)

    table = SignalTable(initial_blocks(layout.sizes))

    x_offs = [first(r) - 1 for r in layout.xblocks]
    n_x = sum(length, layout.xblocks; init = 0)
    xbuf = zeros(T, n_x)
    establish_defaults!(xbuf, sstores, mstores, components, decls)
    ẋbuf = zeros(T, n_x)
    clock = Clock{T}()               # the origin is the model's to set (D-457)
    cursor = ExecutionCursor()     # handed to every walk, which passes it to each dispatch (§13.4)

    addr_group(path, names) =
        NamedTuple{tuple(names...)}(tuple((layout.addr[(path, n)] for n in names)...))
    # A bare side's one address, or a named side's group (§5.2, D-437).
    entry_addrs(decl, path, names) =
        is_bare(decl.outs) && !isempty(names) ? layout.addr[(path, only(names))] :
                                                addr_group(path, names)
    # An input face's address is its terminal producer's, stored nowhere (D-315).
    input_addr(ci, face) = layout.addr[terminal_producer(structure, (components[ci].path, face))]
    in_group(ci, decl, faces = keys(keyed_ins(decl))) =
        is_bare(decl.ins) ? input_addr(ci, default_name(u_types)) :
        NamedTuple{tuple(faces...)}(tuple((input_addr(ci, face) for face in faces)...))

    # The probe's products seed the table (§9.3, §9.4, D-481).
    for (ci, entry) in enumerate(components)
        isempty(act.products[ci]) ||
            scatter_group!(table, addr_group(entry.path, keys(act.products[ci])),
                           act.products[ci], T, entry.path, :probe)
    end
    # Root inputs hold their synthesized values until a writer replaces them.
    for (face, v) in layout.root_inputs
        scatter_cell!(table, layout.addr[("", face)], v)
    end

    frozen(ci) = _frozen(components[ci].tier, T)
    gate(ci) = components[ci].tier === DISCRETE ? (D_c[ci], Φ_c[ci]) : nothing

    stage1_entries, stage2_entries, rhs_entries, tick_entries = Any[], Any[], Any[], Any[]
    stage1_gates, stage2_gates, rhs_gates, tick_gates = Any[], Any[], Any[], Any[]

    for (ci, entry) in enumerate(components)
        comp, path = entry.instance, entry.path
        (has_stage(y_state, comp) && !frozen(ci)) || continue
        decl = decls[ci]
        bundle_fields = bundle_names(y_state, comp, entry.tier, ())
        push!(stage1_entries, StageEntry{typeof(decl.x),bundle_fields}(
            y_state, comp, NamedTuple(), NamedTuple(),
            entry_addrs(decl, path, outputs.components[ci].stage1),
            x_offs[ci], clock, sstores[ci], mstores[ci], workspaces[ci], Δt_c[ci],
            path, ci))
        push!(stage1_gates, gate(ci))
    end

    for ci in outputs.order
        entry = components[ci]
        comp, path, decl = entry.instance, entry.path, decls[ci]
        (has_stage(y_feedthrough, comp) && !frozen(ci)) || continue
        stage1_names = outputs.components[ci].stage1
        bundle_fields = bundle_names(y_feedthrough, comp, entry.tier, tuple(stage1_names...))
        # The stage gathers its unmarked faces alone (§5.2, §8.2).
        received = feedthrough_faces(comp, entry.tier)
        push!(stage2_entries, StageEntry{typeof(decl.x),bundle_fields}(
            y_feedthrough, comp, :u in bundle_fields ? in_group(ci, decl, received) : NamedTuple(),
            entry_addrs(decl, path, stage1_names),
            entry_addrs(decl, path, outputs.components[ci].stage2), x_offs[ci], clock,
            sstores[ci], mstores[ci], workspaces[ci], Δt_c[ci], path, ci))
        push!(stage2_gates, gate(ci))
    end

    # The update law, one block per tier.
    for (ci, entry) in enumerate(components)
        comp, path, decl, tier = entry.instance, entry.path, decls[ci], entry.tier
        (state_decls(decl, tier) === nothing || frozen(ci)) && continue
        update = update_of(tier)
        bundle_fields = bundle_names(update, comp, tier, tuple(outputs.components[ci].stage1...))
        output_addrs, input_addrs =
            entry_addrs(decl, path, _ports(outputs.components[ci])), in_group(ci, decl)
        if tier === CONTINUOUS
            push!(rhs_entries, RHSEntry{typeof(decl.x),bundle_fields}(
                comp, input_addrs, output_addrs, x_offs[ci], clock, mstores[ci], workspaces[ci],
                path, ci))
            push!(rhs_gates, nothing)
        else
            push!(tick_entries, UpdateEntry{bundle_fields}(
                comp, input_addrs, output_addrs, clock, sstores[ci], workspaces[ci], Δt_c[ci],
                path, ci))
            push!(tick_gates, gate(ci))
        end
    end

    # Events compile at the nominal activation only (§9.4, D-052). The global
    # index runs in component order, then declaration order (§10.6). Each
    # entry's policy feeds the frame loop's trigger mask (§10.4).
    event_entries, event_owner = Any[], Int[]
    event_names = Tuple{String,Symbol}[]
    event_localized = Bool[]
    if T === Float64
        for (ci, entry) in enumerate(components)
            comp, path = entry.instance, entry.path
            row = build.events.components[ci]
            policies, bundle_fields = row.policies, row.bundle
            isempty(policies) && continue
            decl = decls[ci]
            # The names, the policies and the bundle are the product's; the guard
            # and handler are functions, which no product carries.
            declared_events = at_component(() -> invoke_declaration(state_events, comp), path)
            projection = has_stage(x_projection, comp) ? x_projection : nothing
            for name in keys(policies)
                push!(event_entries, EventEntry{typeof(decl.x),bundle_fields}(
                    declared_events[name].guard, declared_events[name].handler, projection, comp,
                    length(event_entries) + 1,
                    in_group(ci, decl), entry_addrs(decl, path, _ports(outputs.components[ci])),
                    x_offs[ci], clock, mstores[ci], workspaces[ci], path, name, ci))
                push!(event_owner, ci)
                push!(event_names, (path, name))
                push!(event_localized, policies[name] === :localized)
            end
        end
    end

    # Projection runs at every activation (§5.3).
    projection_entries = Any[ProjectEntry{typeof(decls[ci].x)}(entry.instance, x_offs[ci], clock,
                                                               entry.path, ci)
                             for (ci, entry) in enumerate(components)
                             if entry.tier === CONTINUOUS &&
                                has_stage(x_projection, entry.instance)]

    body(entries, gates) = chunked_body(entries, gates, table, xbuf, ẋbuf, cursor; chunk_size)
    # The per-event and per-projection callables, keyed by the roster (§9.7).
    event_bodies = Dict{Tuple{String,Symbol},NamedTuple}(
        event_names[i] => _event_bodies(event_entries[i], table, xbuf, cursor)
        for i in eachindex(event_entries))
    projection_bodies = Dict{String,Function}(
        projection_entry.path => _project_body(projection_entry, xbuf, cursor)
        for projection_entry in projection_entries)
    bodies = (sweep_1 = body(stage1_entries, stage1_gates),
              sweep_2 = body(stage2_entries, stage2_gates),
              rhs = body(rhs_entries, rhs_gates),
              ticks = body(tick_entries, tick_gates),
              events = event_bodies, projections = projection_bodies)

    event_set = EventSet(event_entries, projection_entries, event_owner, event_names,
                         event_localized, length(components); chunk_size)
    # The stepper and the arrival pair are this buffer set's (§12.6, D-256).
    Executor(act, table, xbuf, ẋbuf, sstores, mstores, clock, bodies, event_set, cursor,
             chunk_size, bind_stepper(algorithm, T, n_x), zeros(T, n_x), zeros(T, n_x),
             any(event_localized))
end

# Design: D-236, D-263.
# The value passed on is the producer's, unembedded, since the consumer gathers
# the producer's cell at runtime.
"""
The probed value at `face` of component `ci`, the producer's product or the
synthesized value of the root input it ends at.
"""
function _probe_input(structure::Structure, layout::Layout, products, ci, face, entry_type,
                      ::Type{T}) where {T}
    entry = structure.components[ci]
    path = entry.path
    (producer_path, producer_port) = terminal_producer(structure, (path, face))
    value = if isempty(producer_path)
        last(layout.root_inputs[findfirst(r -> first(r) === producer_port, layout.root_inputs)])
    else
        products[index_of(structure, producer_path)][producer_port]
    end
    _accepts_wire(entry_type, typeof(value), T) ||
        throw(InternalInvariant("probe input $(_at_port(path, face)): $(typeof(value)) at an entry " *
                                "declaring $entry_type, which the structure step admitted"))
    value
end

# Design: §7.1.
"""Check `ẋ` against the shape of `x` at `T`, returning its violations."""
function _check_derivative(path, ẋ, x, ::Type{T}) where {T}
    # A bare state's failure names the field by the letter (D-438).
    is_bare(x) &&
        return _accepts(typeof(x), typeof(ẋ), T) ? Diagnostic[] :
               Diagnostic[ConformanceFailure(path = path, what = "x_deriv",
                                             reason = :field_type, shape = :x_init,
                                             field = default_name(x_init),
                                             observed = typeof(ẋ), declared = typeof(x),
                                             activation = T)]
    ẋ isa NamedTuple ||
        return Diagnostic[ConformanceFailure(path = path, what = "x_deriv",
                                             reason = :return_type,
                                             shape = :x_init, observed = typeof(ẋ))]
    Set(keys(ẋ)) == Set(keys(x)) ||
        return Diagnostic[ConformanceFailure(path = path, what = "x_deriv",
                                             reason = :field_set,
                                             shape = :x_init,
                                             observed_fields = collect(keys(ẋ)),
                                             declared_fields = collect(keys(x)))]
    diags = Diagnostic[]
    for field in keys(x)
        _accepts(typeof(x[field]), typeof(ẋ[field]), T) ||
            push!(diags, ConformanceFailure(path = path, what = "x_deriv",
                                           reason = :field_type,
                                           shape = :x_init, field = field,
                                           observed = typeof(ẋ[field]),
                                           declared = typeof(x[field]),
                                           activation = T))
    end
    diags
end

# Design: §7.3, §9.5, D-151.
# Types match exactly, with no walk and no embedding, which keeps the store
# assignment type-stable.
"""Check the successor `s⁺` against the store `s`, returning its violations."""
function _check_update(path, s⁺, s)
    # A bare store's failure names the field by the letter (D-438).
    is_bare(s) &&
        return typeof(s⁺) === typeof(s) ? Diagnostic[] :
               Diagnostic[ConformanceFailure(path = path, what = "s_update",
                                             reason = :field_type, shape = :s_init,
                                             field = default_name(s_init),
                                             observed = typeof(s⁺), declared = typeof(s))]
    s⁺ isa NamedTuple ||
        return Diagnostic[ConformanceFailure(path = path, what = "s_update",
                                             reason = :return_type,
                                             shape = :s_init, observed = typeof(s⁺))]
    Set(keys(s⁺)) == Set(keys(s)) ||
        return Diagnostic[ConformanceFailure(path = path, what = "s_update",
                                             reason = :field_set,
                                             shape = :s_init,
                                             observed_fields = collect(keys(s⁺)),
                                             declared_fields = collect(keys(s)))]
    diags = Diagnostic[]
    for field in keys(s)
        typeof(s⁺[field]) === typeof(s[field]) ||
            push!(diags, ConformanceFailure(path = path, what = "s_update",
                                           reason = :field_type,
                                           shape = :s_init, field = field,
                                           observed = typeof(s⁺[field]),
                                           declared = typeof(s[field])))
    end
    diags
end
