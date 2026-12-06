using Redstone
const R = Redstone
struct Odd; var"a b"::Float64; c::Float64; end
P1 = @NamedTuple{pose::NamedTuple{(Symbol("x.y"), :z), Tuple{Float64, Float64}}}
P2 = @NamedTuple{o::Odd}
P3 = NamedTuple{(Symbol("v[2]"), :w), Tuple{Float64, Float64}}
P4 = NamedTuple{(Symbol(""), Symbol("1"), :end, :π), NTuple{4, Float64}}
for P in (P1, P2, P3, P4)
    println(P)
    for name in R.leaf_names(P)
        parsed = R.parse_leaf(name)
        if parsed isa R.LeafRefusal
            println("  ", repr(name), " → parse refusal ", parsed.reason, " at ", repr(parsed.step))
        else
            head, steps = parsed
            resolved = head === nothing ? R.resolve_leaf(P, steps) : R.resolve_leaf(P, [head; steps])
            println("  ", repr(name), " → ", parsed, " → ",
                    resolved isa R.LeafRefusal ? "resolve refusal $(resolved.reason) at $(repr(resolved.step))" : resolved)
        end
    end
end
