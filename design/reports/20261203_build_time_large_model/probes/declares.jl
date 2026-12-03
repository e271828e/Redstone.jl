# The walk's method-table questions: what one component's classification costs,
# and how many distinct types a fleet holds.
include(joinpath(@__DIR__, "common.jl"))
root = fleet_root(10)
s = R.build(root).structure
everything = vcat([(l.path, l.instance) for l in s.levels], [(e.path, e.instance) for e in s.components])
types = unique(typeof(last(x)) for x in everything)
classify = best(() -> foreach(x -> R.classify(x...), everything))
one = best(() -> foreach(x -> R._declares(R.x_init, last(x)), everything))
stage = best(() -> foreach(x -> R.has_stage(R.y_state, last(x)), everything))
flatten = last(first(filter(p -> first(p) == "flatten_tree!", best_steps(root))))
whole = best(() -> R.build(root; activations = ACTS))
@printf("DECLARES %d instances (%d components, %d levels) of %d distinct types\n", length(everything),
        length(s.components), length(s.levels), length(types))
@printf("DECLARES classify %.1f us an instance, %.2f ms over the fleet; _declares %.2f us a call, has_stage %.2f us a call\n",
        1e3 * classify / length(everything), classify, 1e3 * one / length(everything), 1e3 * stage / length(everything))
@printf("DECLARES flatten_tree! %.2f ms, build %.2f ms\n", flatten, whole)
