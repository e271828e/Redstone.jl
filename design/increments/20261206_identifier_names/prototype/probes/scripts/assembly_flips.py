p='test/test_assembly.jl'
s=open(p).read()
def rep(a,b):
    global s
    assert s.count(a)==1,a[:80]
    s=s.replace(a,b)
rep('''    @testset "face names carry two invariants (§8.6)" begin
        err = failure(() -> build(SlashedFace(ModedSource())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa FaceNameIllegal && d.face == "sensors/out" && d.invariant === :contains_slash
''','''    @testset "face names carry two invariants, an identifier and unique (§8.6)" begin
        err = failure(() -> build(SlashedFace(ModedSource())))
        @test err isa DiagnosticError
        d = only(diagnostics(err))
        @test d isa IllegalName && d.site === :face && d.name == "sensors/out" &&
              d.declaration === :output_wires
''')
rep('''        @test any(d -> d isa FaceNameIllegal && d.path == "e" && d.face == "" && d.invariant === :empty,
                  diags)
        d = only(diagnostics(failure(() -> build(Group((; s = BareScale()); input_wires = ("" => "s/u",),
                                                       output_wires = ("s/y" => "y",))))))
        @test d isa FaceNameIllegal && d.path == "" && d.invariant === :empty''','''        @test any(d -> d isa IllegalName && d.path == "e" && d.name == "" && d.site === :contract,
                  diags)
        d = only(diagnostics(failure(() -> build(Group((; s = BareScale()); input_wires = ("" => "s/u",),
                                                       output_wires = ("s/y" => "y",))))))
        @test d isa IllegalName && d.path == "" && d.name == "" && d.site === :face''')
rep('''    @testset "a contract key holds no `/`, at the root and below it (§8.6, D-046)" begin
        for (model, at_path) in ((SlashKeyed(), ""), (single(SlashKeyed()), "c"))
            illegal = filter(d -> d isa FaceNameIllegal, diagnostics(failure(() -> build(model))))
            @test [(d.path, d.face, d.invariant) for d in illegal] ==
                  [(at_path, "p/q", :contains_slash), (at_path, "r/s", :contains_slash)]
        end
    end''','''    @testset "a contract key holds no `/`, at the root and below it (§8.6, D-046)" begin
        for (model, at_path) in ((SlashKeyed(), ""), (single(SlashKeyed()), "c"))
            illegal = filter(d -> d isa IllegalName, diagnostics(failure(() -> build(model))))
            @test [(d.path, d.name, d.site) for d in illegal] ==
                  [(at_path, "p/q", :contract), (at_path, "r/s", :contract)]
        end
    end''')
open(p,'w').write(s)
