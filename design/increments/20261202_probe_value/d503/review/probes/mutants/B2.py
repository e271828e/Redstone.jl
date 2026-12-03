import sys
p = sys.argv[1]
s = open(p).read()
old = "    _states_default(P) && return _call_default(P, P)\n"
new = "    hasmethod(P, Tuple{}) && return _call_default(P, P)\n"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
