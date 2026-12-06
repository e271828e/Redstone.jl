# Fixer notes, identifier names

Worktree HEAD 3b839d8d. Read prompt, code_rules, notes s2/13/14/21/22, report_1, D-511, spec 8.5 and App. C.

- Edits: F2 dropped `bare ||` (assembly.jl ~181), comments; F3 comment+resolve docstring; code_map l.43; F7 message (diagnostics.jl 710-726); tests in readers/assembly/build/diagnostics; F8 line removed.
- Group key wording: payload cannot tell Group from a user field named `children`; chose unqualified key for :children, never false.
- Field arm: payload cannot tell one child from a container; wording "holds a child or a container of children". Dropped "so its name is a path segment", false for a transparent field after F2.
- Mutant runner restores from saved text, not git checkout.
- Subset (declare assembly build diagnostics leaves show descriptor readers) green, 4185; per file +2 assembly, +1 build, +2 diagnostics, +1 readers.
- Mutants all red: headless old order (readers:749 failed, :691 errored), exemption restored (assembly:1775 errored, builds), store no-continue (build:3001, two diags). Logs in probes.
- F2 payload: IllegalName path="" site=:child name="a/b" declaration=Symbol("a/b"), entry/position nothing. probe_f2.log.
- Gate and examples launched in background.
- Gate 12283/12283 exit 0, examples 344/344 exit 0.
