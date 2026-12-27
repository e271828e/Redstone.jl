# Compare the lines that `random_bits.jl` wrote on two trees: <old> <new>.
import collections, sys
a, b = (open(path).read().splitlines() for path in sys.argv[1:3])
ok=[(x,y) for x,y in zip(a,b) if 'REFUSED' not in x]
bad=[(x,y) for x,y in ok if x!=y]
print(len(a),len(b),'admitted by master',len(ok),'differ',len(bad))
for x,y in bad[:4]: print(x);print(y)
print(collections.Counter(x.split('=> ')[1][:60] for x in a if 'REFUSED' in x).most_common(8))
print('new refused',collections.Counter(x.split('=> ')[1][:60] for x in b if 'REFUSED' in x).most_common(8))
