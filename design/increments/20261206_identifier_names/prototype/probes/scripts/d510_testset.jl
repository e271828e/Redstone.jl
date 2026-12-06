    @testset "every printed leaf name, joined to its head, resolves to that leaf (§14.4, D-510)" begin
        # With every field the walk opens an identifier, `leaf_names` and the parse
        # meet on every leaf: a port's, a root input's and a store's, read through
        # the selector of each, return the leaf the walk lays out at that place.
        address(head, name) = isempty(name) || startswith(name, "[") ? string(head, name) :
                                                                         string(head, ".", name)
        function check_every_leaf(sim)
            build_ = sim.model.deployment.build
            decls = activation(build_, Float64).decls
            selectors, expected = Pair{Symbol,Any}[], Any[]
            add!(selector, leaf) = (push!(selectors, Symbol(:r, length(selectors) + 1) => selector);
                                    push!(expected, leaf))
            for (ci, entry) in enumerate(build_.structure.components)
                for (port, P) in pairs(keyed_outs(decls[ci]))
                    value = signal(sim, entry.path, port)
                    for (name, leaf) in zip(leaf_names(P), _leaf_values(value))
                        add!(get_output(entry.path, address(port, name)), leaf)
                    end
                end
                state_value = state(sim, entry.path)
                state_value === nothing && continue
                # A bare store is read headless, its letter supplied (D-438).
                for (field, value) in (state_value isa NamedTuple ? pairs(state_value) : (Symbol("") => state_value,)),
                    (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
                    add!(get_state(entry.path, address(field, name)), leaf)
                end
            end
            for face in build_.structure.root_inputs
                value = signal(sim, "", face)
                for (name, leaf) in zip(leaf_names(typeof(value)), _leaf_values(value))
                    add!(get_input_face(address(face, name)), leaf)
                end
            end
            got = gather_reads(_compile_reads(reads(; selectors...), build_), sim.model.exec)
            @test collect(values(got)) == expected
            length(expected)
        end
        parsed_sim = Simulation(parsed_model(); Δt_frame = 1//10)
        init!(parsed_sim, parsed_condition())
        readable_sim = Simulation(readable(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(readable_sim, readable_condition())
        pose_sim = Simulation(pose_model(); Δt_frame = 1//10)
        init!(pose_sim)
        @test sum(check_every_leaf, (parsed_sim, readable_sim, pose_sim)) > 20
    end

