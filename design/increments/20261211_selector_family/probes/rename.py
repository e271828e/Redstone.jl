"""Mechanical rename of the retired face selectors (D-517).

get_X_face(args) -> get_X("", args); get_X_face() -> get_X(""); a bare name -> get_X.
Inside a Julia string literal on the line (odd count of unescaped quotes before
the match), the inserted empty path is written escaped. Prints each changed line.
"""
import re, sys

pat = re.compile(r'get_(input|output)_face\b(\()?')

def in_string(line, pos):
    n, i = 0, 0
    while i < pos:
        c = line[i]
        if c == '\\':
            i += 2; continue
        if c == '"':
            n += 1
        i += 1
    return n % 2 == 1

def fix_line(line, md):
    out, last = [], 0
    for m in pat.finditer(line):
        out.append(line[last:m.start()])
        side, paren = m.group(1), m.group(2)
        name = f'get_{side}'
        if paren is None:
            out.append(name)
        else:
            q = '\\"\\"' if (not md and in_string(line, m.start())) else '""'
            rest = line[m.end():]
            if rest.startswith(')'):
                out.append(f'{name}({q}')
            else:
                out.append(f'{name}({q}, ')
        last = m.end()
    out.append(line[last:])
    return ''.join(out)

for path in sys.argv[1:]:
    md = path.endswith('.md')
    lines = open(path).read().split('\n')
    changed = 0
    for i, line in enumerate(lines):
        new = fix_line(line, md)
        if new != line:
            lines[i] = new; changed += 1
    open(path, 'w').write('\n'.join(lines))
    print(f'{path}: {changed} lines')
