p='test/test_readers.jl'
s=open(p).read()
def rep(a,b):
    global s
    assert s.count(a)==1,a[:80]
    s=s.replace(a,b)
rep('''# Faces whose names hold a dot (§8.6), and `pose` exported beside `pose.v`, a
# struct face beside a face named like its field: a face selector matches its
# head against the face list, the longest name first (§14.4, D-276).
struct DottedFaces <: AbstractComponent end
x_init(::DottedFaces) = (q = SVector(0.5, -0.25),)
u_types(::DottedFaces) = (u = SVector{2,Float64},)
y_types(::DottedFaces) = (θ = Float64, pose = LeafPose{Float64}, v = SVector{3,Float64})
y_state(::DottedFaces, (; x)) =''','''# Faces grouped by `_`, and `pose` exported beside `v`, a struct face beside a
# face named like its field: a face selector parses its head, so `"pose.v"` is
# `pose`'s field and `"v"` the other face (§14.4, D-276).
struct ParsedFaces <: AbstractComponent end
x_init(::ParsedFaces) = (q = SVector(0.5, -0.25),)
u_types(::ParsedFaces) = (u = SVector{2,Float64},)
y_types(::ParsedFaces) = (θ = Float64, pose = LeafPose{Float64}, v = SVector{3,Float64})
y_state(::ParsedFaces, (; x)) =''')
rep('''x_deriv(::DottedFaces, (; x, u)) = (q = u.u - x.q,)

dotted_model() = Group((; c = DottedFaces()); input_wires = ("left.brake" => "c/u",),
                       output_wires = ("c/θ" => "att.theta", "c/pose" => "pose", "c/v" => "pose.v"))
dotted_condition() = set(u = (var"left.brake" = SVector(1.5, 2.5),))''','''x_deriv(::ParsedFaces, (; x, u)) = (q = u.u - x.q,)

parsed_model() = Group((; c = ParsedFaces()); input_wires = ("left_brake" => "c/u",),
                       output_wires = ("c/θ" => "att_theta", "c/pose" => "pose", "c/v" => "v"))
parsed_condition() = set(u = (left_brake = SVector(1.5, 2.5),))''')
rep('''# `dotted_model()` one level down: its root input re-exported under a longer
# dotted name, and its faces `pose` and `pose.v` under their own.
wrapped_dotted() = Group((; inner = dotted_model());
                         input_wires = ("outer.left.brake" => "inner/left.brake",),
                         output_wires = ("inner/pose" => "pose", "inner/pose.v" => "pose.v"))''','''# `parsed_model()` one level down: its root input re-exported under a longer
# name, and its faces `pose` and `v` under their own.
wrapped_parsed() = Group((; inner = parsed_model());
                         input_wires = ("outer_left_brake" => "inner/left_brake",),
                         output_wires = ("inner/pose" => "pose", "inner/v" => "v"))''')
rep('''        # Dotted faces behind a mount: the longest face wins at the mount level as
        # at the root, and the steps ride through the rebase to a dotted root input.
        dotted_sim = Simulation(wrapped_dotted(); Δt_frame = 1//10)
        init!(dotted_sim, at("inner", dotted_condition()))
        dotted_build = dotted_sim.model.deployment.build
        dotted = gather_reads(_compile_reads(at("inner", reads(b = get_input_face("left.brake[2]"),
                                                               v = get_output_face("pose.v[2]"),
                                                               m = get_output_face("pose.m[1,2]"))),
                                             dotted_build), dotted_sim.model.exec)
        @test dotted === (b = 2.5, v = 8.0, m = 3.0)
        @test gather_reads(_compile_reads(reads(b = get_input_face("outer.left.brake[2]")), dotted_build),
                           dotted_sim.model.exec).b === dotted.b''','''        # Parsed faces behind a mount: the head is a face of the mount level, as at
        # the root, and the steps ride through the rebase to a renamed root input.
        parsed_sim = Simulation(wrapped_parsed(); Δt_frame = 1//10)
        init!(parsed_sim, at("inner", parsed_condition()))
        parsed_build = parsed_sim.model.deployment.build
        parsed = gather_reads(_compile_reads(at("inner", reads(b = get_input_face("left_brake[2]"),
                                                               v = get_output_face("v[2]"),
                                                               pv = get_output_face("pose.v[2]"),
                                                               m = get_output_face("pose.m[1,2]"))),
                                             parsed_build), parsed_sim.model.exec)
        @test parsed === (b = 2.5, v = 8.0, pv = -0.25, m = 3.0)
        @test gather_reads(_compile_reads(reads(b = get_input_face("outer_left_brake[2]")), parsed_build),
                           parsed_sim.model.exec).b === parsed.b''')
rep('''        # the path is the mount, the field the matched face, never the producer's
        # path and port (`inner/c`, `θ`) or the root input (`outer.left.brake`).
        dotted_build = build(wrapped_dotted())
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(a = get_output_face("att.theta[1]"))), dotted_build))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.mount == "inner" &&
              d.path == "inner" && d.field === Symbol("att.theta")
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(b = get_input_face("left.brake[3]"))), dotted_build))))
        @test d isa ReadResolution && d.reason === :index_bounds && d.mount == "inner" &&
              d.path == "inner" && d.field === Symbol("left.brake")''','''        # the path is the mount, the field the face, never the producer's
        # path and port (`inner/c`, `θ`) or the root input (`outer_left_brake`).
        parsed_build = build(wrapped_parsed())
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(a = get_output_face("att_theta[1]"))), parsed_build))))
        @test d isa ReadResolution && d.reason === :not_indexable && d.mount == "inner" &&
              d.path == "inner" && d.field === :att_theta
        d = only(diagnostics(failure(() ->
                _compile_reads(at("inner", reads(b = get_input_face("left_brake[3]"))), parsed_build))))
        @test d isa ReadResolution && d.reason === :index_bounds && d.mount == "inner" &&
              d.path == "inner" && d.field === :left_brake''')
i=s.index('    @testset "a face name may hold a dot: a face selector\'s head is matched (§14.4, D-276)" begin')
j=s.index('    @testset "a reader and a plan belong to one activation, by dispatch')
s=s[:i]+open('/Users/miguel/.julia/dev/Redstone.jl-worktrees/identifier_names_probes/scripts/readers_testset.jl').read()+s[j:]
rep('''        sim = Simulation(dotted_model(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, dotted_condition())
        for source in (sim, sim.model, latest(sim))
            @test signal(source, "", Symbol("pose.v")) === SVector(7.0, 8.0, 9.0)   # a dot is part of the name
            @test signal(source, "", :pose).v === SVector(0.5, -0.25, 3.0)
            @test signal(source, "", Symbol("att.theta")) === 0.5 === signal(source, "c", :θ)
            @test signal(source, "c", :pose).m[1, 2] === 3.0
            @test signal(source, "", Symbol("left.brake"))[2] === 2.5
            # A name with steps is no name the table holds: nothing matches a head.
            for name in (Symbol("pose.v[2]"), Symbol("pose.m"))
                d = diagnostic(failure(() -> signal(source, "", name)))
                @test (d.reason, d.declares, d.field, d.label) == (:undeclared, :signal, name, nothing)
                @test d.candidates == [Symbol("att.theta"), Symbol("left.brake"), :pose, Symbol("pose.v")]
            end
            # A string is the name itself, never an address, and the refusal spells it as given.
            @test signal(source, "", "pose.v") === SVector(7.0, 8.0, 9.0)''','''        sim = Simulation(parsed_model(); Δt_frame = 1//10, Δt_base = 1//10)
        init!(sim, parsed_condition())
        for source in (sim, sim.model, latest(sim))
            @test signal(source, "", :v) === SVector(7.0, 8.0, 9.0)
            @test signal(source, "", :pose).v === SVector(0.5, -0.25, 3.0)
            @test signal(source, "", :att_theta) === 0.5 === signal(source, "c", :θ)
            @test signal(source, "c", :pose).m[1, 2] === 3.0
            @test signal(source, "", :left_brake)[2] === 2.5
            # A name with steps is no name the table holds: no head is parsed.
            for name in (Symbol("pose.v[2]"), Symbol("pose.m"), Symbol("pose.v"))
                d = diagnostic(failure(() -> signal(source, "", name)))
                @test (d.reason, d.declares, d.field, d.label) == (:undeclared, :signal, name, nothing)
                @test d.candidates == [:att_theta, :left_brake, :pose, :v]
            end
            # A string is the name itself, never an address, and the refusal spells it as given.
            @test signal(source, "", "v") === SVector(7.0, 8.0, 9.0)''')
rep('''            @test d.candidates == [Symbol("att.theta"), Symbol("left.brake"), :pose, Symbol("pose.v")]
            @test d.selector''','''            @test d.candidates == [:att_theta, :left_brake, :pose, :v]
            @test d.selector''')
open(p,'w').write(s)
