import sys
p = sys.argv[1]
s = open(p).read()
old = "    if unparameterized !== P && _states_default(unparameterized)\n"
new = "    if unparameterized !== P && hasmethod(unparameterized, Tuple{})\n"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
