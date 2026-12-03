import sys
p = sys.argv[1]
s = open(p).read()
old = "        _passes_chain(err) && rethrow()\n        throw(DiagnosticError(UserCodeFraming(fn = String(nameof(P)), inner = P, cause = err)))"
new = "        _passes_frame(err) && rethrow()\n        throw(DiagnosticError(UserCodeFraming(fn = String(nameof(P)), inner = P, cause = err)))"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
