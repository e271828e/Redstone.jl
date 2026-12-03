import sys
p = sys.argv[1]
s = open(p).read()
old = "        throw(DiagnosticError(UserCodeFraming(fn = String(nameof(P)), inner = P, cause = err)))"
new = "        throw(DiagnosticError(UserCodeFraming(fn = \"probe_value\", inner = P, cause = err)))"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
