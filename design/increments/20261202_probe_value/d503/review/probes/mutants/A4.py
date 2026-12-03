import sys
p = sys.argv[1]
s = open(p).read()
old = "        value isa P && return value\n"
new = "        value isa P && return value\n        throw(ProbeValueMiss(:wrong_type, P, nothing, typeof(value)))\n"
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
