#!/usr/bin/env python3
"""Compare the module templates in topld.pl with the modules' own schematics.

usage: check_modules.py script-dir dec-m.lbr M207X.sch ...

The module is translated twice: as one part (using the template) and from
its schematic, part by part.  Both get the same random inputs.
"""
import os, random, re, subprocess, sys, tempfile
import xml.etree.ElementTree as ET

def library(path):
    r = ET.parse(path).getroot(); lib = {}
    sym = {s.get('name'): {p.get('name'): p.get('direction', 'io') for p in s.iter('pin')} for s in r.iter('symbol')}
    for d in r.iter('deviceset'):
        g = {x.get('name'): x.get('symbol') for x in d.iter('gate')}
        for dv in d.iter('device'):
            lib.setdefault(d.get('name'), {c.get('pad'): sym[g[c.get('gate')]][c.get('pin')] for c in dv.iter('connect')})
    return lib

def sections(path):
    out = {}; part = None; on = False
    for l in open(path):
        l = l.rstrip('\n')
        if not on: on = l.startswith('Part'); continue
        if not l.strip(): continue
        t = l.split(None, 4 if l[0] != ' ' else 3)
        if l[0] != ' ': part = t.pop(0)
        out.setdefault(part, []).append(t)
    return out

def discrete(parts):
    """Make logic out of some things which aren't: 0 ohm jumpers connect their
    nets, +3V nets are high, and a transistor with a grounded emitter is an
    open collector inverter, driven from the output its base goes back to."""
    value = parts.pop('', None)
    two = {n: r for n, r in parts.items() if len(r) == 2 and re.match(r'(R|D|C|J|W)\d', n)}
    ren = {}
    for n, r in two.items():
        if n[0] in 'JW':  # Keep the name that isn't a jumper tab
            a, b = r[0][3], r[1][3]
            while a in ren: a = ren[a]
            while b in ren: b = ren[b]
            if a != b: ren[a if re.match(r'(FF|N\$)', a) else b] = b if re.match(r'(FF|N\$)', a) else a
    for r in parts.values():
        for x in r:
            while x[3] in ren: x[3] = ren[x[3]]
            if re.match(r'\+3(\.\d)?V', x[3]): x[3] = 'VCC'
    driven = {x[3] for n, r in parts.items() if n[0] == 'E' for x in r if x[2] in ('out', 'oc', 'hiz')}
    # A net that only a resistor drives is high.
    edge = {x[3] for n, r in parts.items() if len(r) > 16 for x in r}
    high = {a for n, r in two.items() if n[0] == 'R' for a, b in ((r[0][3], r[1][3]), (r[1][3], r[0][3])) if b == 'VCC'} - driven - edge - {'VCC', 'GND'}
    based = {x[3] for n, r in parts.items() if n[0] in 'QT' for x in r}
    for r in parts.values():
        for x in r:
            if x[3] in high - based: x[3] = 'VCC'
    near = {}
    for n, r in two.items():
        if n[0] in 'RD':
            a, b = r[0][3], r[1][3]
            if not {a, b} & {'VCC', 'GND'} and not re.match(r'[-+]', a + b): near.setdefault(a, set()).add(b); near.setdefault(b, set()).add(a)
    for n, r in list(parts.items()):
        pins = {x[1].upper(): x[3] for x in r}
        if set(pins) != {'E', 'B', 'C'}: continue
        seen = {pins['B']}; todo = [pins['B']]; src = set()
        while todo:
            t = todo.pop()
            if t in driven: src.add(t); continue
            for u in near.get(t, ()):
                if u not in seen and u != pins['C']: seen.add(u); todo.append(u)
        if pins['E'] == 'GND' and len(src) == 1:
            parts[n] = [['1', 'I', 'in', src.pop()], ['2', 'O', 'oc', pins['C']]]; parts[n].append('INV')
        elif pins['E'] != 'GND' and pins['E'] in edge: del parts[n] # The upper half of a totem pole

def m228(v, rnd):
    "Shift every 9 bit code into the window, with the state register moving, too."
    out = []
    def put(**k): v.update(k); out.append(dict(v))
    for code in rnd.sample(range(512), 512):
        put(BH2=0); put(BH2=1, AV2=1); put(BH1=int(rnd.random() < .9), BR2=rnd.randint(0, 1), AP2=rnd.randint(0, 1), AN1=rnd.randint(0, 1))
        for k in range(9):
            put(AS2=code >> (8 - k) & 1); put(BF1=1); put(BF1=0)
        for k in range(2):
            put(BD2=rnd.randint(0, 1)); put(BC1=1); put(BC1=0); put(AN1=rnd.randint(0, 1)); put(AP2=rnd.randint(0, 1)); put(BR2=rnd.randint(0, 1))
        if rnd.random() < .05: put(AV2=0); put(AV2=1)
    return out
STIMULI = {'M228': m228}

def check(S, lib, sch, steps=40000, verbose=False):
    stem = os.path.basename(sch)[:-4]; mod = re.match(r'M\d+', stem)[0]
    if mod in ('M506', 'M650'): return 'negative logic levels, check this one against the data sheet'
    if mod == 'M310': return 'a delay line'
    io = lib.get(mod)
    if not io: return 'not in library'
    with tempfile.TemporaryDirectory() as w:
        def sh(c): return subprocess.run(c, shell=True, cwd=w, capture_output=True, text=True, timeout=200)
        sh(f"perl {S}/pinlst {os.path.abspath(sch)}")
        try: parts = sections(f'{w}/{stem}/{stem}pins.txt')
        except OSError: return 'no pinlist'
        discrete(parts)
        # The edge connector is the part with the most pads that match the module.
        best = max(parts, key=lambda p: len({x[0] for x in parts[p]} & set(io)) if not re.match(r'[ERCDQ]\d', p) else -1)
        edge = {x[0]: x[3] for x in parts[best] if not x[3].startswith('*')}
        if len(set(edge) & set(io)) < 10: return 'no edge connector found'
        first = {}
        for p in edge:
            if edge[p] not in ('VCC', 'GND') and edge[p] not in first: first[edge[p]] = p
        inverters = []
        with open(f'{w}/schpins.txt', 'w') as f:
            f.write('Part Pad Pin Dir Net\n\n')
            for n, rows in parts.items():
                if re.match(r'[RCD]\d', n): continue
                if rows[-1] == 'INV': rows = rows[:-1]; inverters.append(n)
                for k, (pad, pin, d, net) in enumerate(rows):
                    f.write(f"{n if not k else ' '} {pad} {pin} {d} {'P_' + first[net] if net in first else net}\n")
                f.write('\n')
        open(f'{w}/schprts.txt', 'w').write(''.join(
            f"{l.split()[0]} 7406 7406 DIL14 x 1\n" if l.split() and l.split()[0] in inverters else l for l in open(f'{w}/{stem}/{stem}prts.txt')))
        outs = [p for p in io if io[p] in ('out', 'oc', 'hiz') and p in edge]
        # Inputs with a pull-up can be "io" in the library.
        use = {}
        for n, r in parts.items():
            if n != best:
                for x in r:
                    if x != 'INV': use.setdefault(x[3], set()).add(x[2])
        reads = lambda p: 'in' in use.get(edge[p], ()) and not use[edge[p]] & {'out', 'oc', 'hiz'}
        ins = [p for p in io if p in edge and (io[p] == 'in' or io[p] == 'io' and reads(p))]
        ins = [p for p in ins if edge[p] not in ('VCC', 'GND') and first[edge[p]] == p]
        outs = [p for p in outs if edge[p] not in ('VCC', 'GND')]
        name = lambda p: 'P_' + first[edge[p]]
        open(f'{w}/tmplprts.txt', 'w').write(f'Part Value Device Package Library Sheet\n\nJ1 C C CON-X c 1\nU1 {mod} {mod} H l 1\n')
        with open(f'{w}/tmplpins.txt', 'w') as f:
            f.write('Part Pad Pin Dir Net\n\n'); al = ins + outs
            for k, p in enumerate(al): f.write(f"{'J1' if not k else ' '} {p} x pas {name(p)}\n")
            f.write('\n')
            for k, p in enumerate(al): f.write(f"{'U1' if not k else ' '} {p} {p} {io[p]} {name(p)}\n")
        for n in ('tmpl', 'sch'):
            r = sh(f"perl {S}/topld.pl {n} 2>{n}.e && perl {S}/smaller.pl {n}.PLD 2>/dev/null >vv && perl {S}/smaller.pl vv 2>/dev/null >x && perl {S}/cupl2v.pl x >{n}.v 2>{n}.ve")
            if r.returncode: return f'{n}: ' + (open(f'{w}/{n}.e').read().strip().split('\n')[-1] if r.returncode == 1 else open(f'{w}/{n}.ve').read().strip()[-100:])
        notes = [l for l in open(f'{w}/sch.e') if 'a connector' in l and not re.search(r'/(double|single|quad|0*\d*r|c_us|cpol|r_us|[0-9.]+k?)\b|/edge|making %s/' % best.lower().replace('$', r'\$'), l, re.I)]
        ports = {}
        for n in ('tmpl', 'sch'):
            s = open(f'{w}/{n}.v').read(); s = s[s.index('module'):]
            ports[n] = re.findall(r'\w+', s[s.index('(') + 1:s.index(')')])
        rnd = random.Random(stem); v = {p: 0 for p in ins}; vec = [dict(v)]
        for k in range(steps):
            if k % 100 == 0: wt = {p: rnd.choice((.02, .02, .3, 3)) for p in ins}
            p = rnd.choices(ins, [wt[x] for x in ins])[0]; v[p] ^= 1; vec.append(dict(v))
        if mod in STIMULI: vec += STIMULI[mod](dict.fromkeys(ins, 0), rnd)
        open(f'{w}/vec', 'w').write('\n'.join(''.join(str(x[p]) for p in ins) for x in vec) + '\n')
        lo = lambda p: name(p).lower(); N = len(ins)
        tb = f"module tb; reg [{N-1}:0] i; reg [{N-1}:0] m[0:{len(vec)-1}]; integer k;\n"
        tb += ''.join(f"wire {lo(p)} = i[{N-1-k}];\n" for k, p in enumerate(ins))
        for n in ('tmpl', 'sch'):
            tb += ''.join(f"wire {n}_{p}; pullup({n}_{p});\n" for p in outs)
            c = [f".{lo(p)}({lo(p)})" for p in ins if lo(p) in ports[n]]; done = set()
            for p in outs:
                if lo(p) in ports[n] and lo(p) not in done: c.append(f".{lo(p)}({n}_{p})"); done.add(lo(p))
            tb += ''.join(f".{x}(1'b1)" and '' for x in ()) + f"{n} {n}_u(" + ', '.join(c) + ");\n"
        missing = [p for p in ins + outs if (lo(p) in ports['tmpl']) != (lo(p) in ports['sch'])]
        tb += f'initial begin $readmemb("vec", m); for (k=0;k<{len(vec)};k=k+1) begin i=m[k]; #10 $display("%b %b",{{{",".join("tmpl_"+p for p in outs)}}},{{{",".join("sch_"+p for p in outs)}}}); end end endmodule\n'
        open(f'{w}/tb.v', 'w').write(tb)
        r = sh('iverilog -g2005 -o s tb.v tmpl.v sch.v')
        if r.returncode: return 'iverilog: ' + r.stderr.strip()[:200]
        cnt = {p: [0, 0, 0] for p in outs}; eg = {}; turned = {p: set() for p in outs}
        for k, l in enumerate(sh('vvp -n s').stdout.split('\n')):
            if ' ' not in l: continue
            a, b = l.split()
            for p, x, y in zip(outs, a, b):
                turned[p].add(y)
                c = 0 if x == y and x not in 'xz' else 1 if x in 'xz' or y in 'xz' else 2
                cnt[p][c] += 1
                if c == 2 and p not in eg: eg[p] = (x, y, ' '.join(f'{q}={vec[k][q]}' for q in ins))
        still = [p for p in outs if not turned[p] >= {'0', '1'}]
        bad = {p: c for p, c in cnt.items() if c[2]}; unk = [p for p, c in cnt.items() if not c[2] and c[1] > steps / 4]
        s = f"{len(outs) - len(bad) - len(unk)} of {len(outs)} outputs agree"
        if bad: s += '; DIFFER: ' + ' '.join(f'{p}({c[2]})' for p, c in bad.items())
        if unk: s += '; unknown: ' + ' '.join(unk)
        if still: s += '; never changed: ' + ' '.join(still)
        if missing: s += '; only on one side: ' + ' '.join(missing)
        if notes: s += '; not translated: ' + ' '.join(sorted({re.search(r'making (\S+?)/?( |$)', x)[1] for x in notes}))[:150]
        if verbose and eg: s += ''.join(f"\n   {p}: template {x}, schematic {y}: {z[:160]}" for p, (x, y, z) in list(eg.items())[:3])
        return s

if __name__ == '__main__':
    S = os.path.abspath(sys.argv[1]); lib = library(sys.argv[2])
    for f in sys.argv[3:]: print(f"{os.path.basename(f)[:-4]:8}", check(S, lib, f), flush=True)
