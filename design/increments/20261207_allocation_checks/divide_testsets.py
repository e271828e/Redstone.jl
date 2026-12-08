#!/usr/bin/env python3
"""The division of the library's nine allocation testsets by component
(roadmap_test_suite.md, R25): a scripted move from a cut list, run once from the
repository root. Every model expression is copied from the old file, never
retyped. It also sends `servo_loop` and `bang_bang_loop` home with their
behaviour testsets, and five helpers from the head of test_library.jl.

It reads and checks everything before it writes any file.
"""
import re, sys, collections

T = 'test/test_library.jl'
G = lambda g: f'test/test_library_{g}.jl'
GROUPS = ('junctions', 'sources', 'continuous', 'linear', 'discontinuities', 'discrete', 'controllers')
WIDTH = 120
TAIL = "allocate nothing (§9.8)"

src = {p: open(p).read() for p in [T] + [G(g) for g in GROUPS]}
old = dict(src)

def take(path, start, end_marker):
    """Cut the text from `start` through the first `end_marker` after it."""
    s = src[path]
    assert s.count(start) == 1, (path, s.count(start), start[:60])
    i = s.index(start)
    j = s.index(end_marker, i) + len(end_marker)
    block = s[i:j]
    src[path] = s[:i] + s[j:]
    return block

def testset(path, name):
    """Cut a whole top-level testset of a file's function, with the blank line after it."""
    block = take(path, f'    @testset "{name}" begin\n', '\n    end\n')
    s = src[path]
    return block

def split_top(text):
    """Split at top-level commas, minding brackets and strings."""
    items, depth, cur, i, quote = [], 0, [], 0, None
    while i < len(text):
        c = text[i]
        if quote:
            cur.append(c)
            if c == '\\':
                cur.append(text[i + 1]); i += 1
            elif c == quote:
                quote = None
        elif c == '"':
            quote = c; cur.append(c)
        elif c in '([{':
            depth += 1; cur.append(c)
        elif c in ')]}':
            depth -= 1; cur.append(c)
        elif c == ',' and depth == 0:
            items.append(''.join(cur)); cur = []
        else:
            cur.append(c)
        i += 1
    if ''.join(cur).strip():
        items.append(''.join(cur))
    return [re.sub(r'\s*\n\s*', ' ', item.strip()) for item in items]

def balanced(text, i):
    """The content of the bracket that opens at text[i]."""
    assert text[i] == '(', text[i:i + 20]
    depth, j, quote = 0, i, None
    while True:
        c = text[j]
        if quote:
            if c == '\\': j += 1
            elif c == quote: quote = None
        elif c == '"': quote = c
        elif c == '(': depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                return text[i + 1:j], j + 1
        j += 1

def parse(block, paired):
    """A split testset's prelude, model expressions, input pairs and recipe."""
    lines = block.split('\n')
    head = lines[0]
    k = next(n for n, l in enumerate(lines) if l.startswith('        for '))
    prelude = lines[1:k]
    body = '\n'.join(lines[k:])
    outer, after = balanced(body, body.index('(', body.index(' in')))
    if paired:
        items = split_top(outer)
        assert items[0].startswith('map(model -> (model, (;)), (') and items[0].endswith('))...'), items[0][:60]
        inner, _ = balanced(items[0], 3)
        mapped = split_top(inner)
        assert mapped[0] == 'model -> (model' or True
        tuple_text = inner[inner.index('(', inner.index('(;)') + 3):]
        models, _ = balanced(tuple_text, 0)
        models, pairs = split_top(models), items[1:]
    else:
        models, pairs = split_top(outer), []
    rest = body[after:].split('\n')
    assert rest[0] == '', rest[0]
    assert rest[-3:] == ['        end', '    end', ''], rest[-3:]
    return prelude, models, pairs, rest[1:-3]

def wrap(items, first, indent, closing):
    """Lay items out as a tuple, filled to WIDTH."""
    lines, cur = [], first
    for n, item in enumerate(items):
        piece = item + (',' if n < len(items) - 1 else closing)
        if cur.strip() and len(cur) + 1 + len(piece) > WIDTH and cur != first:
            lines.append(cur.rstrip()); cur = indent + piece
        else:
            cur = cur + (' ' if cur != first and not cur.endswith('(') else '') + piece
    lines.append(cur)
    return lines

def plain(name, prelude, models, recipe):
    assert len(models) > 1, name
    lines = [f'    @testset "{name}" begin'] + prelude
    lines += wrap(models, '        for model in (', ' ' * 22, ')')
    return '\n'.join(lines + recipe + ['        end', '    end']) + '\n'

def paired(name, prelude, models, pairs, recipe):
    lines = [f'    @testset "{name}" begin'] + prelude
    lines += ['        for (model, inputs) in', '                (map(model -> (model, (;)),']
    lines += wrap(models, ' ' * 21 + '(', ' ' * 22, '))...,')
    lines += [' ' * 17 + pair + (',' if n < len(pairs) - 1 else ')') for n, pair in enumerate(pairs)]
    return '\n'.join(lines + recipe + ['        end', '    end']) + '\n'

def no_inputs(recipe):
    out = [l.replace('set(u = inputs)', 'set()') for l in recipe]
    assert out != recipe
    return out

def sort(models, rules, default):
    """Models by destination: the first rule that matches, else the default."""
    out = collections.OrderedDict()
    for m in models:
        dest = next((d for d, test in rules if test(m)), default)
        out.setdefault(dest, []).append(m)
    return out

starts = lambda *prefixes: (lambda m: m.startswith(prefixes))
holds = lambda *words: (lambda m: any(w in m for w in words))

new = collections.defaultdict(list)          # group -> testsets, in the old file's order
moved_models = []

# --- the stateless components ---------------------------------------------------
name = "the stateless components' phase bodies and their quiet boundaries allocate nothing (§9.8)"
prelude, models, pairs, recipe = parse(testset(T, name), True)
assert (len(models), len(pairs), prelude) == (17, 6, []), (len(models), len(pairs))
by = sort(models, [('sources', lambda m: m.startswith('fed_by(Source(') or m == 'vector_source_model()')], 'junctions')
assert {k: len(v) for k, v in by.items()} == {'junctions': 14, 'sources': 3}
new['junctions'].append(paired(f"the stateless junctions' phase bodies and their quiet boundaries {TAIL}",
                               [], by['junctions'], pairs, recipe))
new['sources'].append(plain(f"the stateless sources' phase bodies and their quiet boundaries {TAIL}",
                            [], by['sources'], no_inputs(recipe)))
moved_models += models + pairs

# --- the discrete tier ----------------------------------------------------------
name = "the discrete tier's phase bodies allocate nothing (§9.8)"
prelude, models, pairs, recipe = parse(testset(T, name), True)
assert (len(models), len(pairs), len(prelude)) == (40, 2, 1) and 'standby_pid = ' in prelude[0]
by = sort(models, [('linear', holds('scalar_hold()', 'DiscretizedStateSpace', 'hold_pair_model', 'DiscreteStateSpace',
                                    'two_state_discrete', 'DiscreteTransferFunction')),
                   ('controllers', holds('DiscretePID', 'discrete_pid_cascade', 'DiscreteLQRTracker')),
                   ('sources', starts('noise_model('))], 'discrete')
assert {k: len(v) for k, v in by.items()} == {'discrete': 19, 'linear': 13, 'controllers': 6, 'sources': 2}
assert all('standby_pid' in p or 'tracker_cascade' in p for p in pairs)
new['discrete'].append(plain(name, [], by['discrete'], no_inputs(recipe)))
new['linear'].append(plain(f"the discrete linear systems' phase bodies {TAIL}", [], by['linear'], no_inputs(recipe)))
new['controllers'].append(paired(f"the discrete controllers' phase bodies {TAIL}", prelude, by['controllers'], pairs, recipe))
new['sources'].append(plain(f"the noise models' phase bodies {TAIL}", [], by['sources'], no_inputs(recipe)))
moved_models += models + pairs

# --- the five that move whole ---------------------------------------------------
whole = {}
for key, name in (('sum', "the sum model's phase bodies allocate nothing (§9.8)"),
                  ('reset', "the reset model's phase bodies and its quiet boundary allocate nothing (§9.8)"),
                  ('linear', "the linear systems' phase bodies and their quiet boundaries allocate nothing (§9.8)"),
                  ('step', "the step model's phase bodies and its quiet boundary allocate nothing (§9.8)"),
                  ('sequence', "the sequence model's phase bodies and its quiet boundary allocate nothing (§9.8)"),
                  ('comparators', "the comparator models' phase bodies and their quiet boundaries allocate nothing (§9.8)"),
                  ('loops', "the loops' phase bodies and their quiet boundaries allocate nothing (§9.8)")):
    whole[key] = (name, testset(T, name))

new['junctions'].append(whole['sum'][1])
new['continuous'].append(whole['reset'][1])

# --- the linear systems ---------------------------------------------------------
name, block = whole['linear']
prelude, models, pairs, recipe = parse(block, False)
assert (len(models), prelude) == (8, [])
by = sort(models, [('continuous', starts('lag_model(', 'vector_lag_model('))], 'linear')
assert {k: len(v) for k, v in by.items()} == {'linear': 6, 'continuous': 2}
new['linear'].append(plain(name, [], by['linear'], recipe))
new['continuous'].append(plain(f"the lag models' phase bodies and their quiet boundaries {TAIL}", [], by['continuous'], recipe))
moved_models += models

new['sources'].append(whole['step'][1])
new['sources'].append(whole['sequence'][1])
new['discontinuities'].append(whole['comparators'][1])

# --- the loops ------------------------------------------------------------------
name, block = whole['loops']
prelude, models, pairs, recipe = parse(block, False)
assert (len(models), prelude) == (22, [])
by = sort(models, [('continuous', lambda m: m.startswith(('servo_loop(', 'vector_limited_model(')) or 'double_limited_model(' in m),
                   ('discontinuities', starts('vector_relay_model(', 'bang_bang_loop('))], 'controllers')
assert {k: len(v) for k, v in by.items()} == {'continuous': 12, 'discontinuities': 2, 'controllers': 8}
new['controllers'].append(plain(name, [], by['controllers'], recipe))
new['continuous'].append(plain(f"the limited integrator models' phase bodies and their quiet boundaries {TAIL}",
                               [], by['continuous'], recipe))
new['discontinuities'].append(plain(f"the relay models' phase bodies and their quiet boundaries {TAIL}",
                                    [], by['discontinuities'], recipe))
moved_models += models

# --- every model once -----------------------------------------------------------
emitted = '\n'.join(t for ts in new.values() for t in ts)
flat = re.sub(r'\s+', ' ', emitted)
for m in moved_models:
    assert flat.count(re.sub(r'\s+', ' ', m)) >= 1, m
assert len(moved_models) == 23 + 42 + 8 + 22, len(moved_models)
assert sum(len(ts) for ts in new.values()) == 16

# --- the helpers ----------------------------------------------------------------
def helper(path, start):
    block = take(path, start, '\n\n')
    return block

two_state_discrete = helper(T, "# Its discrete counterpart, a state space in `z`.\n")
two_state_direct = helper(T, "# A direct term for either, every entry apart from the others.\n")
scalar_direct = helper(T, "# A scalar state space's arguments, with a direct term.\n")
lead_lag_loop = helper(T, "# The lead-lag driving a lag plant in a unit-feedback loop.\n")
vector_standby_loop = helper(T, "# `vector_pid_loop` with hold and tracking: `v` is the plant's output, both codes\n")
servo_loop = helper(G('controllers'), "# The servo loop: a reference step, the error, a limited integrator as the\n")
bang_bang_loop = helper(G('controllers'), "# The bang-bang loop: a relay switching an integrator's input on its output.\n")
for block, word in ((two_state_discrete, 'two_state_discrete('), (two_state_direct, 'two_state_direct()'),
                    (scalar_direct, 'scalar_direct()'), (lead_lag_loop, 'lead_lag_loop()'),
                    (vector_standby_loop, 'vector_standby_loop('), (servo_loop, 'servo_loop(localized)'),
                    (bang_bang_loop, 'bang_bang_loop()')):
    assert word in block and block.endswith('\n\n') and block.count('\n\n') == 1, word

def insert_after(path, anchor, text):
    s = src[path]
    assert s.count(anchor) == 1, (path, s.count(anchor), anchor[:60])
    i = s.index(anchor) + len(anchor)
    src[path] = s[:i] + text + s[i:]

def insert_before(path, anchor, text):
    s = src[path]
    assert s.count(anchor) == 1, (path, s.count(anchor), anchor[:60])
    i = s.index(anchor)
    src[path] = s[:i] + text + s[i:]

insert_after(G('linear'), "two_state_system(; kwargs...) = StateSpace(A = [-1 0.5; 0 -2], B = [1 0.5; 0 1], C = [1 2; 0 1]; kwargs...)\n\n",
             two_state_discrete + two_state_direct + scalar_direct)
insert_before(G('linear'), "# The hold of the scalar lag `1/(s + 1)` from `x0`.\n", lead_lag_loop)
insert_before(G('controllers'), "# The single loop at `pid_controller`'s gains with `Kp` a port, fed by a constant.\n", vector_standby_loop)
insert_before(G('continuous'), "function test_library_continuous()\n", servo_loop)
insert_before(G('discontinuities'), "function test_library_discontinuities()\n", bang_bang_loop)

# --- the two behaviour testsets -------------------------------------------------
bang_bang = testset(G('controllers'), "the bang-bang loop builds with no algebraic loop and cycles between the thresholds (§5.3, §13.7)")
servo = testset(G('controllers'), "the servo loop saturates its controller, leaves the limit and settles on its reference (§13.7)")
for path, block in ((G('controllers'), None),):
    src[path] = src[path].replace('    end\n\n\n    @testset', '    end\n\n    @testset')

def append_testset(path, block):
    s = src[path]
    assert s.endswith('    end\nend\n'), path
    src[path] = s[:-len('end\n')] + '\n' + block + 'end\n'

append_testset(G('discontinuities'), bang_bang)
append_testset(G('continuous'), servo)

# --- the allocation testsets at the head of each group's function ---------------
for g in GROUPS:
    insert_after(G(g), f"function test_library_{g}()\n", '\n'.join(new[g]) + '\n')

# --- test_library.jl: its header, and the blank lines the cuts left --------------
head_old = """# The allocation checks over every group's models and the library-wide sweeps:
# the keyword constructors, the shadowing check and the rig. Each group's own
# tests are in `test_library_<group>.jl`, and the models built there are used
# here by name, as is test_build.jl's `requested`. The helpers below serve more
# than one group's tests, or the allocation checks alone.
"""
head_new = """# The library-wide sweeps: the keyword constructors, the shadowing check and the
# rig. Each group's own tests are in `test_library_<group>.jl`, its allocation
# checks among them, and the models built there are used here by name. The
# helpers below serve more than one group's tests.
"""
assert src[T].count(head_old) == 1
src[T] = src[T].replace(head_old, head_new)
src[T] = re.sub(r'\n{3,}', '\n\n', src[T])
src[T] = src[T].replace('function test_library()\n\n', 'function test_library()\n')
for g in GROUPS:
    src[G(g)] = re.sub(r'\n{4,}', '\n\n\n', src[G(g)])

# --- final checks, then the writes ----------------------------------------------
everything_old = '\n'.join(old.values())
everything_new = '\n'.join(src.values())
count = lambda s, w: len(re.findall(w, s))
for word in (r'@test ', r'bodies_allocate_nothing\(', r'quiet_boundaries_allocate_nothing\('):
    print(f'{word:44s} before {count(everything_old, word):5d}  after {count(everything_new, word):5d}')
# A split repeats its origin's build-check line in each piece: three more for the
# discrete tier's four pieces and one more for the linear systems' two. The
# run-time total is what holds.
assert count(everything_old, r'@test ') + 4 == count(everything_new, r'@test ')
assert count(everything_old, r'@testset "') + 7 == count(everything_new, r'@testset "'), \
    (count(everything_old, r'@testset "'), count(everything_new, r'@testset "'))
assert 'allocate nothing' not in src[T]
for name in ('two_state_discrete', 'two_state_direct', 'scalar_direct', 'lead_lag_loop', 'vector_standby_loop'):
    assert name not in src[T], name
assert 'servo_loop(' not in src[G('controllers')].replace('pid_servo_loop(', '') and 'bang_bang_loop' not in src[G('controllers')]

if '--write' in sys.argv:
    for path, text in src.items():
        open(path, 'w').write(text)
    print('written')
else:
    print('dry run: nothing written')
