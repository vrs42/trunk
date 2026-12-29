#!/usr/bin/env python3
"""Sweep Stearns tester files against module templates and schematics.

usage: sweep.py replay  TOOLDIR LIBDIR TEST...      play each test against its template
       sweep.py comments SCHDIR TEST...             check chip-pin comments against schematics

Nothing is written next to the tests; work happens in temporary directories.
"""
import os, re, subprocess, sys, tempfile, json
import xml.etree.ElementTree as ET

EDGE = re.compile(r'[AB][A-V][12]$')

# ---------------------------------------------------------------- test files

def parse_test(path):
    """Read a test the way tester.c does.  Returns dict with pins, dir, steps, problems."""
    lines = [l.split('\r')[0] for l in open(path, errors='replace', newline='').read().split('\n')]
    if lines and lines[-1] == '': lines.pop()
    t = {'name': os.path.basename(path), 'header': [], 'pins': [], 'steps': [], 'problems': [], 'comments': []}
    i = 0
    while i < len(lines) and lines[i] != 'PINS':
        t['header'].append(lines[i]); i += 1
    if i == len(lines):
        t['problems'].append('no PINS line'); return t
    i += 1
    while i < len(lines) and lines[i] != '':
        m = re.match(r'\s*(\d+)\s+(\S)\s+(\S+)\s*(.*)', lines[i])
        if not m:
            t['problems'].append(f'line {i+1}: unreadable pin line: {lines[i][:60]}'); break
        n, d, pin, rest = int(m[1]), m[2], m[3], m[4]
        if n != len(t['pins']) + 1:
            t['problems'].append(f'line {i+1}: pin number {n}, expected {len(t["pins"])+1}')
        if d not in 'IOP':
            t['problems'].append(f'line {i+1}: direction {d}')
        t['pins'].append({'n': n, 'dir': d, 'pin': pin, 'comment': rest, 'line': i + 1})
        i += 1
    if len(t['pins']) > 72:
        t['problems'].append(f'{len(t["pins"])} columns, tester allows 72')
    # direction line: first non-blank, non-comment line
    while i < len(lines) and (lines[i] == '' or lines[i].startswith(';')):
        i += 1
    if i == len(lines):
        t['problems'].append('no direction line'); return t
    want = ''.join('O' if p['dir'] in 'OP' and False else p['dir'] for p in t['pins'])
    t['dirline'] = lines[i]
    if lines[i] != want:
        t['problems'].append(f'line {i+1}: direction line does not match PINS list')
    i += 1
    prev = None; ended = False
    for j in range(i, len(lines)):
        s = lines[j]
        if s == '' or s.startswith(';'):
            t['comments'].append((len(t['steps']), s)); continue
        if s == 'END':
            ended = True; break
        if len(s) > len(t['pins']):
            t['problems'].append(f'line {j+1}: step too long ({len(s)} > {len(t["pins"])})'); s = s[:len(t['pins'])]
        if prev is None and len(s) < len(t['pins']):
            t['problems'].append(f'line {j+1}: first step must set every column')
        s = s.ljust(len(t['pins']))
        row = []
        for k, c in enumerate(s):
            if c == ' ':
                c = prev[k] if prev else 'X'
            if c not in '01X':
                t['problems'].append(f'line {j+1}: bad character {c!r}'); c = 'X'
            row.append(c)
        t['steps'].append((j + 1, row)); prev = row
    if not ended:
        t['problems'].append('no END line')
    return t

def module_of(t):
    m = re.match(r'(M\d+)', t['name'], re.I)
    return m[1].upper() if m else None

# ---------------------------------------------------------------- library

ORIG = {}

def library(paths):
    lib = {}
    for path in paths:
        r = ET.parse(path).getroot()
        sym = {s.get('name'): {p.get('name'): p.get('direction', 'io') for p in s.iter('pin')} for s in r.iter('symbol')}
        for d in r.iter('deviceset'):
            g = {x.get('name'): x.get('symbol') for x in d.iter('gate')}
            for dv in d.iter('device'):
                io = {}
                for c in dv.iter('connect'):
                    for pad in c.get('pad').split():
                        io[pad] = sym[g[c.get('gate')]][c.get('pin')]
                if io and not any(EDGE.match(p) for p in io) and d.get('name') not in lib:
                    ORIG[d.get('name')] = {'A' + p: p for p in io if re.match(r'[A-V][12]$', p)}
                    io = {('A' + p if re.match(r'[A-V][12]$', p) else p): v for p, v in io.items()}
                if io and d.get('name') not in lib:
                    lib[d.get('name')] = io
    return lib

# ---------------------------------------------------------------- replay

def build(S, mod, io, w):
    pads = [p for p in io if EDGE.match(p) and io[p] not in ('pwr', 'sup')]
    open(f'{w}/tmplprts.txt', 'w').write(f'Part Value Device Package Library Sheet\n\nJ1 C C CON-X c 1\nU1 {mod} {mod} H l 1\n')
    with open(f'{w}/tmplpins.txt', 'w') as f:
        f.write('Part Pad Pin Dir Net\n\n')
        for k, p in enumerate(pads): f.write(f"{'J1' if not k else ' '} {p} x pas P_{p}\n")
        f.write('\n')
        o = ORIG.get(mod, {})
        for k, p in enumerate(pads): f.write(f"{'U1' if not k else ' '} {o.get(p, p)} {o.get(p, p)} {io[p]} P_{p}\n")
    r = subprocess.run(f"perl {S}/topld.pl tmpl 2>t.e && perl {S}/smaller.pl tmpl.PLD 2>/dev/null >vv && perl {S}/cupl2v.pl vv >tmpl.v 2>t.ve",
                       shell=True, cwd=w, capture_output=True, text=True, timeout=200)
    err = open(f'{w}/t.e').read()
    if r.returncode or 'no template' in err.lower() or 'unknown' in err.lower() and 'u1' in err.lower():
        return None, (err.strip().split('\n') or ['?'])[-1][:150]
    s = open(f'{w}/tmpl.v').read(); s = s[s.index('module'):]
    ports = set(re.findall(r'\w+', s[s.index('(') + 1:s.index(')')]))
    return ports, err

def replay(S, lib, t):
    mod = module_of(t)
    res = {'test': t['name'], 'module': mod}
    if not mod or mod not in lib:
        res['skip'] = 'module not in library'; return res
    io = lib[mod]
    if not t['steps'] or not t['pins']:
        res['skip'] = 'nothing to replay'; return res
    cols = t['pins']
    notes = []
    for c in cols:
        d = io.get(c['pin'])
        if d is None:
            notes.append(f"col {c['n']} {c['pin']}: not a pin of {mod}")
        elif c['dir'] == 'I' and d in ('out', 'oc', 'hiz'):
            notes.append(f"col {c['n']} {c['pin']}: driven by the tester but is an output ({d})")
        elif c['dir'] in 'OP' and d == 'in':
            notes.append(f"col {c['n']} {c['pin']}: read as an output but is an input")
        elif c['dir'] == 'O' and d == 'oc':
            notes.append(f"col {c['n']} {c['pin']}: open-collector output marked O (no pull-up), not P")
    dup = {}
    for c in cols: dup.setdefault(c['pin'], []).append(c['n'])
    for p, n in dup.items():
        if len(n) > 1: notes.append(f"pin {p} in columns {n}")
    res['notes'] = notes
    with tempfile.TemporaryDirectory() as w:
        ports, err = build(S, mod, io, w)
        if ports is None:
            res['skip'] = 'no template: ' + err; return res
        ins = [c for c in cols if c['dir'] == 'I' and f"p_{c['pin'].lower()}" in ports]
        outs = [c for c in cols if c['dir'] in 'OP' and f"p_{c['pin'].lower()}" in ports]
        missing = [c['pin'] for c in cols if f"p_{c['pin'].lower()}" not in ports]
        if missing:
            res['notes'].append('not ports of the template (unused by it): ' + ' '.join(missing))
        tested = {c['pin'] for c in cols}
        untested_in = sorted(p for p in io if f"p_{p.lower()}" in ports and io[p] == 'in' and p not in tested)
        untested_out = sorted(p for p in io if f"p_{p.lower()}" in ports and io[p] in ('out', 'oc', 'hiz') and p not in tested)
        if untested_in: res['untested_inputs'] = untested_in
        if untested_out: res['untested_outputs'] = untested_out
        # stimulus: each step's changed inputs applied one at a time, forward and reverse
        idx = {c['n']: k for k, c in enumerate(cols)}
        tb = 'module tb;\n'
        for c in ins: tb += f"reg i_{c['pin']} = 1'b1;\n"
        for c in outs: tb += f"wire o_{c['pin']};\n" + (f"pullup(o_{c['pin']});\n" if c['dir'] == 'P' else '')
        conn = [f".p_{c['pin'].lower()}(i_{c['pin']})" for c in ins] + [f".p_{c['pin'].lower()}(o_{c['pin']})" for c in outs]
        for p in sorted(ports):   # unlisted inputs float high on the tester
            if p.startswith('p_') and p[2:].upper() in io and io[p[2:].upper()] == 'in' and p[2:].upper() not in tested:
                conn.append(f".{p}(1'b1)")
        tb += 'tmpl u(' + ', '.join(conn) + ');\n'
        disp = ','.join(f"o_{c['pin']}" for c in outs) or "1'b0"
        body = ''
        for order in (1, -1):
            body += f'$display("ORDER {order}");\n'
            prev = None
            for ln, row in t['steps']:
                ch = [c for c in ins if prev is None or row[idx[c['n']]] != prev[idx[c['n']]]]
                for c in ch[::order]:
                    v = row[idx[c['n']]]
                    if v == 'X': continue
                    body += f"i_{c['pin']} = 1'b{v}; #1;\n"
                body += f'#20 $display("%b", {{{disp}}});\n'
                prev = row
        tb += 'initial begin\n' + body + 'end\nendmodule\n'
        open(f'{w}/tb.v', 'w').write(tb)
        r = subprocess.run('iverilog -g2005 -o s tb.v tmpl.v && vvp -n s', shell=True, cwd=w, capture_output=True, text=True, timeout=300)
        if r.returncode:
            res['skip'] = 'simulation: ' + r.stderr.strip()[:200]; return res
        runs = {}; cur = None
        for l in r.stdout.split('\n'):
            if l.startswith('ORDER'): cur = runs.setdefault(int(l.split()[1]), []); continue
            if cur is not None and l.strip(): cur.append(l.strip())
    fw, bw = runs.get(1, []), runs.get(-1, [])
    if len(fw) != len(t['steps']):
        res['skip'] = f'simulation gave {len(fw)} of {len(t["steps"])} steps'; return res
    mism, unk, race = [], [], []
    for k, (ln, row) in enumerate(t['steps']):
        a, b = fw[k], bw[k] if k < len(bw) else fw[k]
        for j, c in enumerate(outs):
            e = row[idx[c['n']]]
            x, y = a[j].lower(), b[j].lower()
            if e == 'X': continue
            if x != y:
                race.append((ln, c['pin'], e, x, y)); continue
            if x in 'xz':
                unk.append((ln, c['pin'], e, x))
            elif x != e:
                mism.append((ln, c['pin'], e, x))
    res.update(steps=len(t['steps']), checked=sum(1 for ln, row in t['steps'] for c in outs if row[idx[c['n']]] != 'X'),
               mismatch=mism, unknown=unk, order=race)
    # how much the outputs move
    still = [c['pin'] for c in outs if len({row[idx[c['n']]] for ln, row in t['steps']} - {'X'}) < 2]
    if still: res['outputs_not_toggled'] = still
    still = [c['pin'] for c in ins if len({row[idx[c['n']]] for ln, row in t['steps']} - {'X'}) < 2]
    if still: res['inputs_not_toggled'] = still
    return res

# ---------------------------------------------------------------- comments vs schematics

def schematic_pins(path):
    """edge pad -> (net, sorted chip pins 'E3-8'), part values, edge direction"""
    r = ET.parse(path).getroot(); dev = {}
    for l in r.iter('library'):
        sym = {s.get('name'): {p.get('name'): p.get('direction', 'io') for p in s.iter('pin')} for s in l.iter('symbol')}
        for ds in l.iter('deviceset'):
            g = {x.get('name'): x.get('symbol') for x in ds.iter('gate')}
            for d in ds.iter('device'):
                for c in d.iter('connect'):
                    dev[(l.get('name'), ds.get('name'), d.get('name'), c.get('gate'), c.get('pin'))] = (c.get('pad'), sym.get(g.get(c.get('gate')), {}).get(c.get('pin'), 'io'))
    P = {p.get('name'): (p.get('library'), p.get('deviceset'), p.get('device', '')) for p in r.iter('part')}
    gates = {}
    for (lb, ds, dv, g, pn), (pad, d) in dev.items():
        for q in (pad or '').split(): gates.setdefault((lb, ds, dv), {})[q] = g
    gate = {n: gates.get(k, {}) for n, k in P.items()}
    val = {p.get('name'): p.get('value') or p.get('deviceset').replace('*', p.get('technology', '') or '') for p in r.iter('part')}
    edge = {}
    for n in r.iter('net'):
        refs = []
        for p in n.iter('pinref'):
            pad, d = dev.get(P[p.get('part')] + (p.get('gate'), p.get('pin')), (None, 'io'))
            for q in (pad or '').split():
                if re.match(r'[A-V][12]$', q) and not re.match(r'[ERCDQ]\d', p.get('part')): q = 'A' + q
                refs.append((p.get('part'), q, d))
        chips = sorted({f'{a}-{b}' for a, b, d in refs if re.match(r'(E|IC)\d+$', a)}, key=lambda s: [int(x) for x in re.findall(r'\d+', s)])
        drv = sorted({f'{a}-{b}' for a, b, d in refs if re.match(r'(E|IC)\d+$', a) and d in ('out', 'oc', 'hiz')})
        for a, b, d in refs:
            if EDGE.match(b) and not re.match(r'[ERCDQ]\d', a):
                e = edge.setdefault(b, {'net': n.get('name'), 'chips': set(), 'drivers': set()})
                e['chips'] |= set(chips); e['drivers'] |= set(drv)
    for e in edge.values():
        e['chips'] = sorted(e['chips'], key=lambda s: [int(x) for x in re.findall(r'\d+', s)])
        e['drivers'] = sorted(e['drivers'])
    return edge, val, gate

def comments(schdir, t, schs):
    mod = module_of(t)
    res = {'test': t['name'], 'module': mod, 'revisions': {}}
    cands = sorted(s for s in schs if re.fullmatch(re.escape(mod) + r'[A-WYZ]?\.sch', os.path.basename(s), re.I)) if mod else []
    if not cands:
        res['skip'] = 'no schematic'; return res
    for s in cands:
        edge, val, gate = schematic_pins(s)
        bad, nochip, gone, unl, swap, indirect = [], [], [], [], [], []
        norm = lambda x: re.sub(r'-0+(\d)', r'-\1', x)
        for c in t['pins']:
            cl = [norm(x) for x in re.findall(r'\bE\d+-\d+\b(?!/)', c['comment'])]
            e = edge.get(c['pin'])
            if e is None or not e['chips'] and not cl:
                if e is None: gone.append(c['pin'])
                continue
            miss = [x for x in cl if x not in e['chips']]
            if miss and not e['chips']:
                indirect.append((c['pin'], cl, e['net']))
            elif miss:
                def same(x):
                    ch, pd = x.split('-'); g = gate.get(ch, {}).get(pd)
                    return g is not None and any(y.split('-')[0] == ch and gate.get(ch, {}).get(y.split('-')[1]) == g for y in e['chips'])
                (swap if all(same(x) for x in miss) else bad).append((c['pin'], cl, e['chips'], e['net']))
            elif not cl and e['chips']:
                nochip.append((c['pin'], e['chips'], e['net']))
        tested = {c['pin'] for c in t['pins']}
        unl = sorted(p for p, e in edge.items() if p not in tested and e['chips'] and e['net'] not in ('GND', 'VCC', '+5V') and not re.match(r'\+?\d', e['net']))
        # what chip types do the comments name vs values?
        res['revisions'][os.path.basename(s)[:-4]] = {'wrong': bad, 'same_gate': swap, 'indirect': indirect, 'no_chip_listed': nochip, 'not_on_board': gone,
                                                     'logic_pins_not_in_test': unl, 'pins': len(t['pins'])}
    return res

if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'replay':
        S = os.path.abspath(sys.argv[2]); L = sys.argv[3]
        lib = library([os.path.join(L, 'dec-con.lbr'), os.path.join(L, 'dec-m.lbr')])
        for f in sys.argv[4:]:
            t = parse_test(f)
            r = replay(S, lib, t); r['problems'] = t['problems']
            print(json.dumps(r), flush=True)
    elif cmd == 'comments':
        D = sys.argv[2]
        schs = [os.path.join(dp, f) for dp, dn, fn in os.walk(D) for f in fn if re.fullmatch(r'M\d+[A-Z]?\.sch', f) and not f.endswith('X.sch')]
        for f in sys.argv[3:]:
            print(json.dumps(comments(D, parse_test(f), schs)), flush=True)
