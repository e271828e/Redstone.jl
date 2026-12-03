import sys
p = sys.argv[1]
s = open(p).read()
old = "# --- probe values (§9.3, D-501, D-503, D-505)"
new = "# --- probe values (§9.3, D-501, D-503, D-505)"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
