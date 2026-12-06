# Notes: every declared name is an identifier

The record of the discussion and the rulings that precede this increment's
prototype. A session drafted it on 2026-12-06, out of `../../pending.md`'s
bullet "A field name that is no identifier", which is finding F5 of
section 22 of `../20261204_leaf_locations/notes_leaf_locations.md`. No
prototype exists. Three probes ran, kept in `probes/` and listed in
section 8. The code was read at `018ca7a5`, and the line numbers below are
that tip's.

## 1. What the discussion found

**A printer and a parser, tied by D-510.** `leaf_names` (`src/leaves.jl:74`)
prints a leaf's name by joining each field's name with `.` and each index
as `[i]`. It writes a field name verbatim. `parse_leaf` and `parse_steps`
(`src/readers.jl:416`, `:426`) split an address at every `.` and `[` and
require each name to pass `Base.isidentifier`. D-510 promises that every
leaf has exactly one address and that every printed name resolves. The
leaf locations' ruling on F5 narrowed the second promise to leaves whose
field names are identifiers.

**The tie breaks on a field name that is no identifier.** The probe
`probes/probe_names.jl`, on `leaf_names`, `parse_leaf` and `resolve_leaf`:

| Field name | Printed | The parser |
|---|---|---|
| `var"a b"` in `o` | `o.a b` | `:leaf_syntax` at `.a b` |
| `Symbol("x.y")` in `pose` | `pose.x.y` | `:no_such_field` at `.x` |
| `Symbol("v[2]")` | `v[2]` | `:no_such_field` at `.v` |
| `Symbol("1")` | `1` | `:leaf_syntax` |

One case was derived from the code and not probed. In
`@NamedTuple{var"x.y"::Float64, x::@NamedTuple{y::Float64}}` both leaves
print as `x.y`, and the address resolves to the second. That breaks the
first promise too, and nothing reports it.

**A name is read in three ways, and the build refuses none.**

- A face selector matches its head against the level's face list, the
  longest first (`match_leaf`, `src/readers.jl:462`, D-418). A face name
  is an arbitrary string (D-046), and the build refuses only an empty one
  or one holding `/`.
- A path selector parses its head as an identifier (`_rebase`,
  `src/readers.jl:905`). That head is a store key on `get_state`,
  `get_deriv` and `get_mode`, and a primitive's output port on
  `get_output`.
- A step parses as an identifier.

The probe `probes/probe_heads.jl`, through a full build and the selectors.
Each declaration builds.

| Declared | Read | Result |
|---|---|---|
| output port `a.b` on a primitive | `get_output("c", "a.b")`, string or `Symbol` | `:undeclared`, field `a` |
| the same port exported as root face `a.b` | `get_output_face("a.b")` | resolves |
| state field `q r` | `get_state("c", "q r")`, string or `Symbol` | `:leaf_syntax` |
| port field `x.y` inside `inner` | `get_output("c", "inner.x.y")` | `:no_such_field` at `.x` |
| root face `.th` or `[1]` | `get_output_face(".th")`, string or `Symbol` | `:port_shape`, read as headless |

So a primitive's port is checked as a face and read as an identifier. A
face that starts with `.` or `[` cannot be read at all.

**A face can shadow a leaf.** Where faces `pose` and `pose.v` both exist,
`"pose.v[2]"` reads the face `pose.v`. The leaf `v[2]` of face `pose` has
no address through `get_output_face`. §14.4 states the rule and
`test/test_readers.jl:690` pins it.

**A child name has no check either.** The probe
`probes/probe_children.jl`: a `Group` child keyed `a b`, `a.b`, `1` or
`a/b` builds, the last with a path that reads as two segments. A
name-transparent tuple container (D-211) builds with the paths `1` and
`2`, and the passthrough default labels its root inputs `1.e` and `2.e`.

**The house style is not used by the house.** The only passthrough calls
in the examples and the tutorial pass `prefix = ""`
(`examples/src/longitudinal.jl:404`, `docs/src/tutorial/approach.md:97`),
and every face they declare is an identifier. A dotted face costs
`var"left.brake"` wherever faces key a `NamedTuple`, a condition's `u`
first. The dotted faces live in the tests: about 60 passthrough calls and
25 `var"..."` keys.

**The least restrictive rule was worked out and not taken.** It kept the
current machinery: identifiers for walked fields, store keys and a
primitive's output ports, and for a face any string that does not start
with `.` or `[` and is not another face followed by steps that resolve in
that face's type. It splits D-046's one concept, since a primitive's
output port would be an identifier and an assembly's face a free string.

## 2. The rulings

The user's, of 2026-12-06, each with its reason.

- **R1. One policy.** Every name the user declares, and an address or a
  path can mention, is a Julia identifier: a child name, a face, a
  contract key, a store key, and a field of a value the leaf walk opens.
  The user prefers coherence over permissiveness, and expects the limit
  not to bite in practice. The reasons weighed with it:
  - The dot gets one meaning, a step into a value.
  - An identifier cannot start with `.` or `[` and cannot be another name
    followed by steps, so the headless misreading and the shadowed leaf
    both go.
  - A primitive's ports stay faces, under one rule.
  - An address parses without a build in hand.
  - Loosening after the release breaks nobody, and tightening does.
- **R2. The test is `Base.isidentifier` as it stands.** It is public on
  the Julia floor, 1.13. It admits `θ`, `x′`, `x!`, `a₊b` and keywords
  such as `end`, and refuses `true` and `false`. The framework adds no
  rule of its own on top.
- **R3. The face selectors parse their head**, as the path selectors do.
  The match and its longest-wins rule retire, and so does the rule that a
  `Symbol` names a face whole. The headless form for a bare contract
  stays. This supersedes D-418, amends D-046 and D-276, and D-510 loses
  its qualifier.
- **R4. One diagnostic kind for the policy.** It replaces
  `FaceNameIllegal` and carries the site and, for a field inside a value,
  its position. The `/` and empty invariants fold into it. The message
  keeps the hint that a bare port is spelled by omitting the name.
- **R5. The passthrough helpers' default separator is `_`.**
- **R6. A child name is an identifier.** A tuple container's index is the
  one path segment that is no name, and it appears only behind its
  container's field, as `units/1`.
- **R7. Only a `NamedTuple` container may be name-transparent.** This
  amends D-211. The user would not have the framework refuse a
  combination of defaults, which a transparent tuple under R5 would be,
  its default face being `1_e`. The refusal now meets the author's own
  declaration of transparency. D-211 itself says the field segment earns
  its keep where the roster name informs, as in `"aircraft/2"`.
- **R8. It runs as an increment**, by `../../rules/increment_rules.md`.

**Rejected.**

- *The least restrictive rule of section 1:* two rules for one concept,
  and a type-aware check for the shadowing.
- *A quoting form in the address grammar*, the bullet's other option: the
  user took the refusal, and the discussion did not develop it.
- *Loosening the parser to any name without `.` or `[`:* it would admit
  `a b`, `1` and `true` to no one's use.
- *Naming a transparent tuple's children `c1`, `c2`:* one element would
  be spelled `units/1` in a named container and `c1` in a transparent
  one, the framework would invent a name the author never wrote, and the
  letter could collide with a real field.
- *Keeping the dot as the passthrough default:* R1 forbids it. D-276's
  annotation of 2026-10-01 held that no other separator marks grouping as
  the dot does. The loss is taken as cosmetic: a face name is an opaque
  token, nothing parses the prefix back out, and uniqueness is checked.

## 3. The shape to build

An outline, not built. The prototype's readings may move it.

**One name test at five sites.**

| Site | Where | Today |
|---|---|---|
| child names | `_children`, `src/assembly.jl:120`, beside `_check_child_names` | collisions only |
| assembly faces | `_check_face_names`, `src/structure.jl:757` | `/` and empty |
| contract keys | `check_contract_names`, `src/assembly.jl:700` | `/` and empty |
| store keys of `x_init`, `s_init`, `m_init` | beside `check_state_leaves` and `check_stores`, `src/assembly.jl:673`, `:715` | none |
| fields of a walked value | `place!`, `src/build.jl:394`, for ports and root inputs; `check_stores` for `s` and `m` values | none |

The last site takes a walker in `src/leaves.jl`, a sibling of
`unstorable_position`: the first field name the walk would print that is
no identifier, with its dotted position. A continuous state is flat and
has no nested name.

**Transparency.** `_check_transparent` (`src/assembly.jl:247`) refuses a
tuple container.

**The readers.** The `_rebase` methods of `get_input_face` and
`get_output_face` (`src/readers.jl:970`, `:1002`) call `parse_leaf` and
look the head up in the face list. `match_leaf` and `match_face` go, with
their callers at `:1019` and `:1126`. An unknown face is then reported by
its head: `get_input_face("left.brakes")` names `left`, where today it
names the whole address.

**The passthrough helpers.** The default `sep` in `input_passthrough` and
`output_passthrough` (`src/assembly.jl:495` to `:603`), their docstrings,
and `Group`'s at `:943`.

**Docstrings.** `leaf_names` loses its qualifier. The face-name sentences
of `src/declare.jl:187`, `:226`, `:338` and `:358` change.

## 4. What the tests owe

Six files name dotted faces or the matcher: `fixtures.jl`,
`test_assembly.jl`, `test_build.jl`, `test_descriptor.jl`,
`test_library.jl` and `test_readers.jl`. The testset at
`test_readers.jl:690` and its fixtures `DottedFaces`, `dotted_model` and
`wrapped_dotted` are replaced. New tests hold one refusal per site, with
`true` and a name that starts with a digit among the cases, and the
refusal of a transparent tuple.

## 5. What the docs owe

- **The spec.** §8.5 on containers and transparency, §8.6's face-name
  paragraph, §8.8's passthrough defaults, §14.4's matched-head paragraph
  and D-510's qualifier, §14.9's `wing.throttle` example, Appendix C's
  `FaceNameIllegal`, and the store and port sections for the new
  refusals.
- **The log.** A new entry that supersedes D-418 and amends D-046, D-211,
  D-276 and D-510.
- **The rest.** `../../code_map.md`, and the bullet of `../../pending.md`
  retires.

## 6. What is open

- **The increment's place in the work order.** The bullet sits in the
  unordered list, whose items land without breaking user code. This one
  breaks it, so it belongs ahead of the first release. The user has not
  placed it against the tutorial's increment 5 or the API audit.
- **The new kind's name and the walker's**, left to the prototype's
  readings.
- **Rate keys under a transparent tuple.** D-211 says rate keys are
  `NamedTuple` keys, so a bare `1` would need `var"1"` today. Not probed.
- **The transparent fixtures.** `TransparentRoster` and `PassedGroup` in
  `test/test_assembly.jl` hold `NamedTuple`s. The other five there were
  not read.

## 7. Out of scope

- The descriptor's `tuple` kind, a bullet of its own in
  `../../pending.md`.
- The inspector. Its repo holds no dotted face and no code that splits or
  composes a leaf address. The name `FaceNameIllegal` appears once there,
  in a frozen record.
- Read labels, trim's decision names and event names, which are
  `NamedTuple` keys that no address mentions.

## 8. The probes

Each ran from the repository root as `julia --project=. <probe>`, on Julia
1.13.3, against `018ca7a5`.

- `probes/probe_names.jl`: what `leaf_names` prints for odd field names
  and what `parse_leaf` and `resolve_leaf` make of it.
- `probes/probe_heads.jl`: an odd port, store key, port field and face
  through a full build and the selectors; a bare state; and
  `Base.isidentifier` on fourteen strings.
- `probes/probe_children.jl`: a transparent and a named tuple container,
  and `Group` children keyed `a b`, `a/b`, `1`, `a.b` and the empty
  name, each with the passthrough default.
