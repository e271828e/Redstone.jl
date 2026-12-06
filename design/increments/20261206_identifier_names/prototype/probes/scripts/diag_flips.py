p='test/test_diagnostics.jl'
s=open(p).read()
def rep(a,b):
    global s
    assert s.count(a)==1,a[:80]
    s=s.replace(a,b)
rep('''            FaceNameIllegal(path = "a", face = "u/v", invariant = :contains_slash),
''','''            IllegalName(path = "a", site = :face, name = "u/v", declaration = :input_wires),
            IllegalName(path = "a", site = :child, name = "a b", declaration = :children),
            IllegalName(path = "a", site = :child, name = "a b", declaration = Symbol("a b")),
            IllegalName(path = "a", site = :contract, name = "", declaration = :u_types),
            IllegalName(path = "a", site = :store, name = "q r", declaration = :s_init),
            IllegalName(path = "a", site = :field, name = "x.y", declaration = :y_types, entry = :p,
                        position = "inner.x.y", declared = Float64),
            IllegalName(path = "", site = :field, name = "x.y", declaration = :root_input, entry = :w,
                        position = "x.y", declared = Float64),
            IllegalName(path = "a", site = :field, name = "x.y", declaration = :s_init, entry = :k,
                        position = "x.y", declared = Float64),
            TransparentContainerUnknown(path = "a", field = :units, component = "Duo",
                                        candidates = Symbol[], reason = :tuple),
''')
rep('''                                        FaceNameIllegal(path = "b", face = "p/q", invariant = :contains_slash),
                                        UnconnectedInput(path = "a", face = :v, declared = Float64),
                                        FaceNameIllegal(path = "a", face = "r/s",
                                                        invariant = :contains_slash)])
        @test kinds(carrier) == [UnconnectedInput, FaceNameIllegal]''','''                                        IllegalName(path = "b", site = :face, name = "p/q",
                                                    declaration = :input_wires),
                                        UnconnectedInput(path = "a", face = :v, declared = Float64),
                                        IllegalName(path = "a", site = :face, name = "r/s",
                                                    declaration = :input_wires)])
        @test kinds(carrier) == [UnconnectedInput, IllegalName]''')
rep('''        @test startswith(lines[4], "  FaceNameIllegal: ") && occursin("`r/s`", lines[4])
        @test startswith(lines[5], "  FaceNameIllegal: ") && occursin("`p/q`", lines[5])''','''        @test startswith(lines[4], "  IllegalName: ") && occursin("`r/s`", lines[4])
        @test startswith(lines[5], "  IllegalName: ") && occursin("`p/q`", lines[5])''')
rep('''        @test message(FaceNameIllegal(path = "e", face = "", invariant = :empty)) ==
              "`e`: a face name is empty — a face name is never empty, and a bare port is spelled " *
              "by omitting the name, one type as the whole `u_types` or `y_types`, its face then " *
              "`u` or `y` (§8.6, D-437)"''','''        @test startswith(message(TransparentContainerUnknown(path = "a", field = :units, component = "Duo",
                                                             candidates = Symbol[], reason = :tuple)),
                         "`a`: `transparent_container` returns `:units`, which names a `Tuple` container " *
                         "of `Duo` — an index is no name, so a tuple's elements keep their field segment, " *
                         "`units/1`")
        # One kind for every name, its message naming the site; the empty name
        # keeps the bare-port hint (§8.6, D-437).
        @test message(IllegalName(path = "e", site = :contract, name = "", declaration = :u_types)) ==
              "`e`: `u_types` declares an empty name — a name is never empty, and a bare port is " *
              "spelled by omitting the name, one type as the whole `u_types` or `y_types`, its face " *
              "then `u` or `y` (§8.6, D-437)"
        no_identifier = " is no Julia identifier, and every name a path or a leaf address can mention is one"
        @test message(IllegalName(path = "", site = :child, name = "a b", declaration = :children)) ==
              "the root component: container field `children` names a child `a b`, a path segment, " *
              "and `a b`$no_identifier — rename the key (§8.5)"
        @test message(IllegalName(path = "a", site = :child, name = "my gain",
                                  declaration = Symbol("my gain"))) ==
              "`a`: the field `my gain` holds a child, so its name is a path segment, and " *
              "`my gain`$no_identifier — rename the field (§8.5)"
        @test message(IllegalName(path = "a", site = :face, name = "l.b", declaration = :input_wires)) ==
              "`a`: `input_wires` declares the face `l.b`, which$no_identifier — join words with " *
              "`_`, as the passthrough helpers' default separator does (§8.6, §8.8)"
        @test message(IllegalName(path = "c", site = :contract, name = "true", declaration = :y_types)) ==
              "`c`: `y_types` declares the port `true`, which$no_identifier (§7.3, §8.6, §14.4)"
        @test message(IllegalName(path = "c", site = :store, name = "q r", declaration = :s_init)) ==
              "`c`: `s_init` declares the store field `q r`, which$no_identifier (§7.3, §8.6, §14.4)"
        for (declaration, entry, holder) in ((:y_types, :p, "port `p`"), (:root_input, :w, "root input `w`"),
                                              (:m_init, :m, "`m_init` field `m`"))
            @test message(IllegalName(path = "c", site = :field, name = "x.y", declaration = declaration,
                                      entry = entry, position = "inner.x.y", declared = Float64)) ==
                  "`c`: $holder holds Float64, whose field `x.y` at `inner.x.y`$no_identifier — " *
                  "rename the field (§14.4)"
        end''')
open(p,'w').write(s)
