import sys
p = sys.argv[1]
s = open(p).read()
old = "    where_ran * \"a zero-argument method of `$(d.fn)` threw while \""
new = "    where_ran * \"a zero-argument method of `$(d.inner)` threw while \""
assert s.count(old) == 1, ("count", s.count(old))
open(p, 'w').write(s.replace(old, new))
