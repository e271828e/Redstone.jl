# Notes: identifier names docs amendment (D-511)

Worktree: identifier_names_docs, detached at 35d173a3.

## Progress
- Read prompt, spec_rules, log_rules, notes, report_1.
- Read log D-046, D-211, D-212, D-276, D-418, D-437, D-488, D-510, D-508/509 form.
- Read spec §7.3, §8.2, §8.5, §8.6, §8.8, §9.1, §9.3 (engine.mixture), §13.1, §13.3, §14.4, §14.9, App B, C, D.
- Read prototype diffs: readers, diagnostics, assembly, structure, build, leaves, model, dataplane, declare.

## Decisions (mine, to flag)
- §7.3 is Part I: identifier rule is spelling -> Part II (§8.2). §7.3 left unchanged. Code cites §7.3 for store names (check_store_names comment, IllegalName docstring/message): should cite §8.2.
- "opaque" (§8.6 :4221, App D face) still true per notes R5 rejection text; kept, face glossary gains "each a Julia identifier".
- D-437 bullets (passthrough label integrator.u; "matched as any face (D-418)") false -> annotate D-437, add to Amends; FLAG.
- D-432 Rejected reason "a face name may contain a dot (D-418)" and D-488 Rationale "faces, which may hold a dot" now false reasons: FLAG, left.
- §8.6 :4134 transparent sentence not false (only NamedTuple, "bare key") - left.

## Missed by prototyper list
- §9.3 engine.mixture (x2), §13.3 resolve_terminal "face names may contain dots", §14.4 signal "pose.v" example, §14.4 "matched as any face" (bare contract), App D container children "1".

## State at end
- All edits drafted in spec.md, log.md, code_map.md. Battery green except check_rows coverage shrink [418], expected; needs `check_rows.jl --rebaseline` (tools/row_baseline.txt, -418 +511) at landing, verified in a scratch copy.
- audit_fragments: only additions plus two junk spans in D-276 from a pre-existing backtick mis-pairing (present at HEAD).
- Flags: D-437 added to Amends; D-432/D-488 reasons; §7.3 citations in code; Symbol "short form of a plain name" readings.
