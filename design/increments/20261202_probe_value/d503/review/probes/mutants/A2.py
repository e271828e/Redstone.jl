import sys
p = sys.argv[1]
s = open(p).read()
old = "    _states_default(P) && return _call_default(P, P)\n    unparameterized = P.name.wrapper\n    if unparameterized !== P && _states_default(unparameterized)\n        value = _call_default(unparameterized, P)\n        value isa P && return value\n    end\n"
new = "    unparameterized = P.name.wrapper\n    if unparameterized !== P && _states_default(unparameterized)\n        value = _call_default(unparameterized, P)\n        value isa P && return value\n    end\n    _states_default(P) && return _call_default(P, P)\n"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
