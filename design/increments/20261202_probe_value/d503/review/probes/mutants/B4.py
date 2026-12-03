import sys
p = sys.argv[1]
s = open(p).read()
old = "_states_default(callee) = hasmethod(callee, Tuple{}) && !which(callee, Tuple{}).isva"
new = "_states_default(callee) = hasmethod(callee, Tuple{}) && !any(m -> m.isva, methods(callee))"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
