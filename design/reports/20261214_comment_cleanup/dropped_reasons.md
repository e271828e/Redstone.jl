# Dropped reasons

Sentences the sweep deleted that gave a reason for a design choice and had
no citation in their comment block. Each is quoted as it stood, under the
definition it sat on. The user triages them: into the log where the reason
is recorded nowhere else, and nowhere otherwise. The full text of every
deleted comment is in the commit before the file's sweep commit.

## `src/assembly.jl`

Swept in `b16026ac`. The full comments are in `970615cb`.

No citation in the block:

- `_children`, the shadowable list: "because the grammar a key shadows is
  the one that currently reaches something."
- `_children`, the shadowable list: "Legality is then per-instantiation,
  which is the framework's norm: every wire is validated against the
  instance too."
- `_children`, the shadowable list: "reserving every empty field's name
  would refuse a bare key over inert data, a false positive where no shadow
  exists." The rule that an empty field reserves no name survives as a
  trap.
- `_check_child_names`: "a child name is a path segment, and a path segment
  addresses one component."
- `_passthrough_faces`, in the body: "A selector that kept nothing is almost
  always a typo the unknown-names check cannot see."
- `_passthrough_faces`, in the body: "a bare call over a faceless child
  asked for nothing and is silent."
- `_walked_faces`: "A miss inside a walk has no reader today (children are
  walked before any parent reads them); the fallback is correctness, not a
  path."

The block had a tag, and the reason may not be in what the tag cites:

- `input_faces`: "The list keeps declaration order, so printouts are
  deterministic and diagnostics stable."
- `_declared`: "`g` is untyped so that no function of the package but the
  five declarations dispatches on a `Group`."
- `Group`: "What a `Group` gives up against a named type is dispatch on the
  assembly."
