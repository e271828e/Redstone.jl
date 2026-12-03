import sys
p = sys.argv[1]
s = open(p).read()
old = "        value = _call_default(unparameterized, P)\n"
new = "        value = try _call_default(unparameterized, P) catch err; err isa ProbeValueMiss && rethrow(); nothing end\n"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
