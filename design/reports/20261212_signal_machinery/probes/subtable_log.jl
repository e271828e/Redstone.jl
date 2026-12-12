# One storage for the whole-table log and a selected log, on the baseline tree:
# per leaf eltype, the runs of the live buffer the log copies into a matrix,
# cells x boundaries. The whole table is one run per eltype. A read goes
# through column views at a translated address, with no `CellStore`.
using Redstone, StaticArrays
const R = Redstone
import Redstone: x_init, y_types, y_state, x_deriv, Group, Simulation, init!, step!, logged,
                 reads, get_output, series

const PoseT = @NamedTuple{n::Int, v::SVector{2,Float64}, flag::Bool}
struct Mixed <: R.AbstractComponent
    n::Int
    rate::Float64
end
x_init(c::Mixed) = (q = SVector(1.0, 0.0),)
y_types(::Mixed) = (pose = PoseT, w = Float64)
y_state(c::Mixed, (; x)) = (pose = (n = c.n, v = x.q, flag = isodd(c.n)), w = c.rate * x.q[1])
x_deriv(c::Mixed, (; x)) = (q = SVector(x.q[2], -c.rate * x.q[1]),)

const sim = Simulation(Group((a = Mixed(3, 1.0), b = Mixed(8, 2.0), c = Mixed(5, 3.0)));
                       Δt_frame = 1//10)
init!(sim)
for _ in 1:40; step!(sim); end
const snapshots = logged(sim)
const table = sim.model.exec.store
const build = sim.model.deployment.build
println("eltype buffers: ", [k => length(s.buffer) for (k, s) in pairs(table.stores)])

# --- a bundle whose arrays are held directly, a Vector or a column view --------
struct Table{NT<:NamedTuple}
    stores::NT
end
@generated function read_cell(bundle::Table, addr::R.CellAddr{P,K}) where {P,K}
    eltypes = R.leaf_eltypes(P)
    binds = [:($(Symbol(:buffer, k)) = getfield(bundle.stores, $(QuoteNode(R._cell_key(L)))))
             for (k, L) in enumerate(eltypes)]
    expr = R._mreconstruct_expr(P, eltypes, zeros(Int, K))
    quote
        offsets = addr.offsets
        $(binds...)
        $expr
    end
end

# --- the log's cells: per eltype, the runs of the live buffer it keeps ----------
# `runs[key]` is a sorted vector of disjoint ranges of that eltype's buffer.
whole_runs(table) = map(s -> [1:length(s.buffer)], table.stores)

function selected_runs(table, addrs)
    wanted = Dict(k => UnitRange{Int}[] for k in keys(table.stores))
    for addr in addrs
        P = typeof(addr).parameters[1]
        for (k, L) in enumerate(R.leaf_eltypes(P))
            push!(wanted[R._cell_key(L)], addr.offsets[k] .+ (1:count(==(L), R.leaf_types(P))))
        end
    end
    map(keys(table.stores)) do key
        merged = UnitRange{Int}[]
        for r in sort!(wanted[key]; by = first)
            if !isempty(merged) && first(r) <= last(merged[end]) + 1
                merged[end] = first(merged[end]):max(last(merged[end]), last(r))
            else
                push!(merged, r)
            end
        end
        merged
    end |> t -> NamedTuple{keys(table.stores)}(t)
end

pages(table, runs, n) = NamedTuple{keys(runs)}(Tuple(
    Matrix{eltype(s.buffer)}(undef, sum(length, r; init = 0), n)
    for (s, r) in zip(values(table.stores), values(runs))))

# one boundary into column `c`: a `copyto!` per run, whatever the selection;
# unrolled over the eltypes, as `capture_stores` is
@generated write_column!(pages::NamedTuple, runs::NamedTuple, table, c::Int) =
    R._unrolled(i -> :(copy_runs!(pages[$i], runs[$i], table.stores[$i].buffer, c)), fieldcount(pages))
function copy_runs!(page::Matrix{L}, runs::Vector{UnitRange{Int}}, buffer::Vector{L}, c::Int) where {L}
    at = (c - 1) * size(page, 1)
    for r in runs
        copyto!(page, at + 1, buffer, first(r), length(r))
        at += length(r)
    end
    nothing
end

# a model address in the log's own table, or `nothing` where a leaf is not kept
function translate(addr::R.CellAddr{P,K}, runs::NamedTuple) where {P,K}
    offsets = Int[]
    for (k, L) in enumerate(R.leaf_eltypes(P))
        span = addr.offsets[k] .+ (1:count(==(L), R.leaf_types(P)))
        before = 0
        found = false
        for r in getfield(runs, R._cell_key(L))
            if first(r) <= first(span) && last(span) <= last(r)
                push!(offsets, before + first(span) - first(r)); found = true; break
            end
            before += length(r)
        end
        found || return nothing
    end
    R.CellAddr{P,K}(Tuple(offsets))
end

column_bundle(pages::NamedTuple, c::Int) = Table(map(page -> view(page, :, c), pages))

function column_of(pages, addr, n)
    out = Vector{R._port_type(addr)}(undef, n)
    for c in 1:n
        out[c] = read_cell(column_bundle(pages, c), addr)
    end
    out
end

compiled(read_set) = R._compile_reads(read_set, build, Float64; source = :table).entries
addr_of(read_set) = only(compiled(read_set)).addr
const n = length(snapshots)

# every read the check asks for: whole mixed ports, a scalar port, leaves of a port
const asked = (pose_a = get_output("a", :pose), pose_b = get_output("b", :pose),
               w_c = get_output("c", :w), v2_b = get_output("b", "pose.v[2]"),
               n_c = get_output("c", "pose.n"), flag_a = get_output("a", "pose.flag"))
reference(selector) = [R.gather_cell(s.store, addr_of(reads(x = selector))) for s in snapshots]

function check(label, runs, expect_logged)
    log_pages = pages(table, runs, n)
    for (c, s) in enumerate(snapshots)
        write_column!(log_pages, runs, s.store, c)
    end
    write_column!(log_pages, runs, snapshots[1].store, 1)
    bytes = @allocated write_column!(log_pages, runs, snapshots[1].store, 1)
    println(label, ": rows per boundary ", [k => size(p, 1) for (k, p) in pairs(log_pages)],
            ", write allocates ", bytes, " B")
    for (name, selector) in pairs(asked)
        addr = addr_of(reads(x = selector))
        moved = translate(addr, runs)
        if moved === nothing
            println("  ", rpad(name, 8), " not logged", name in expect_logged ? "  UNEXPECTED" : "")
        else
            ok = column_of(log_pages, moved, n) == reference(selector)
            println("  ", rpad(name, 8), " equals the snapshots' column: ", ok,
                    name in expect_logged ? "" : "  UNEXPECTED")
        end
    end
    log_pages
end

const whole = whole_runs(table)
const whole_pages = check("whole table", whole, keys(asked))
# a selection of one mixed port and one scalar port; leaves of the port derive
const picked = selected_runs(table, [addr_of(reads(x = asked.pose_b)), addr_of(reads(x = asked.w_c))])
println("selection's runs: ", pairs(picked))
const picked_pages = check("selection (pose_b, w_c)", picked, (:pose_b, :w_c, :v2_b))

const SINK = Ref{Any}()
bare(::Type{V}) where {V} = (SINK[] = Vector{V}(undef, n); @allocated(SINK[] = Vector{V}(undef, n)))
# the read loop's allocation and time, whole table against the snapshots
const v2 = addr_of(reads(x = asked.v2_b))
const v2_whole, v2_picked = translate(v2, whole), translate(v2, picked)
snapshot_column(snapshots, addr) = [R.gather_cell(s.store, addr) for s in snapshots]
column_of(whole_pages, v2_whole, n); column_of(picked_pages, v2_picked, n); snapshot_column(snapshots, v2)
println("column bytes: views over the whole table ", @allocated(column_of(whole_pages, v2_whole, n)),
        ", over the selection ", @allocated(column_of(picked_pages, v2_picked, n)),
        ", a bare Vector{Float64} of ", n, " is ", bare(Float64))
const pose_whole = translate(addr_of(reads(x = asked.pose_b)), whole)
column_of(whole_pages, pose_whole, n)
println("mixed-leaf port through views allocates ",
        @allocated(column_of(whole_pages, pose_whole, n)) - bare(PoseT), " B beyond its column")
println("identity translation on the whole table: ", v2_whole === v2)
