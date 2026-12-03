import sys
p = sys.argv[1]
s = open(p).read()
old = "that take any scalar, or mark the consuming entry `Pinned` to keep the \" *\n               \"input at `Float64` (§8.2, §9.3, §13.2)\""
new = "that take any scalar (§8.2, §9.3, §13.2)\""
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
