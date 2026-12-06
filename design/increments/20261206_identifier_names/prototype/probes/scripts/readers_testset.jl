    @testset "a face selector parses its head, as a path selector does (§14.4, D-276)" begin
        sim = Simulation(parsed_model(); Δt_frame = 1//10)
        init!(sim, parsed_condition())
        v = gather_reads(_compile_reads(reads(brake = get_input_face("left_brake"),
                                              short = get_input_face(:left_brake),
                                              brake2 = get_input_face("left_brake[2]"),
                                              theta = get_output_face("att_theta"),
                                              face_v = get_output_face("v"),
                                              pose_v = get_output_face("pose.v"),
                                              pose_v2 = get_output_face("pose.v[2]"),
                                              symbol_v2 = get_output_face(Symbol("pose.v[2]")),
                                              m12 = get_output_face("pose.m[1,2]")),
                                        sim.model.deployment.build), sim.model.exec)
        @test v.brake === v.short === SVector(1.5, 2.5)
        @test v.brake2 === 2.5
        @test v.theta === 0.5
        # `pose.v` is `pose`'s field: no face can shadow a leaf, and `v` is the other face.
        @test v.face_v === SVector(7.0, 8.0, 9.0)
        @test v.pose_v === SVector(0.5, -0.25, 3.0) && v.pose_v2 === -0.25
        @test v.symbol_v2 === v.pose_v2                     # a `Symbol` leaf is its string
        @test v.m12 === 3.0                                # `pose`, then `.m[1,2]`

        # A binding read parses the same way (§11.2).
        bound_sim = Simulation(parsed_model(); Δt_frame = 1//10)
        handle = attach!(bound_sim, Pad("t"), Readout(brake = get_input_face("left_brake"),
                                                      theta = get_output_face("att_theta"),
                                                      pose_v = get_output_face("pose.v")))
        init!(bound_sim, parsed_condition())
        snapshot = latest(bound_sim)
        @test gather(handle, snapshot) === (brake = SVector(1.5, 2.5), theta = 0.5,
                                            pose_v = SVector(0.5, -0.25, 3.0))

        # An unknown face is reported by its head, the candidates the list.
        err = failure(() -> _compile_reads(reads(a = get_input_face("left.brake"),
                                                 b = get_output_face("att"),
                                                 c = get_input_face(Symbol("left.brake[2]"))),
                                           sim.model.deployment.build))
        (a, b_, c) = diagnostics(err)
        @test a.reason === :unknown_root_input && a.field === :left && a.candidates == [:left_brake]
        @test b_.reason === :unknown_output_face && b_.field === :att &&
              b_.candidates == [:att_theta, :pose, :v]
        @test c.reason === :unknown_root_input && c.field === :left
        d = only(diagnostics(failure(() -> attach!(sim, Pad("t"), Readout(v = get_output_face("att.th"))))))
        @test d isa ReadResolution && d.reason === :unknown_output_face && d.field === :att &&
              d.candidates == [:att_theta, :pose, :v]
        # A face refuses its steps under its own name, and a head that is no
        # identifier is the address's syntax, as on a path selector.
        d = only(diagnostics(failure(() -> attach!(sim, Pad("t"), Readout(v = get_output_face("att_theta.x"))))))
        @test d isa ReadResolution && d.reason === :no_such_field && d.field === :att_theta && d.step == ".x"
        d = only(diagnostics(failure(() -> attach!(sim, Pad("t"), Readout(v = get_output_face("1st.x"))))))
        @test d isa ReadResolution && d.reason === :leaf_syntax && d.step == "1st" && d.field === nothing
    end

