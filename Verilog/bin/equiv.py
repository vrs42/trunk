#!/usr/bin/env python3
"""Simulate two Verilog versions of a design with the same random inputs, and
compare everything that they both have by name.   usage: equiv.py a.v b.v"""
import os, random, re, subprocess, sys, tempfile

def load(path, name):
    s = open(path, encoding='latin1').read(); s = re.sub(r'//.*', '', s)
    m = re.search(r'module\s+(\w+)\s*\((.*?)\);', s, re.S)
    ports = {x[2]: x[1] for x in re.finditer(r'^(input|inout|output)(?: reg)? (\w+);', s, re.M)}
    nets = set(ports) | set(re.findall(r'^(?:wire|reg) (\w+);', s, re.M)) | set(re.findall(r'^assign (\w+)', s, re.M))
    return s.replace(m[0], f'module {name} ({m[2]});'), ports, nets

a, pa, na = load(sys.argv[1], 'va'); b, pb, nb = load(sys.argv[2], 'vb'); w = tempfile.mkdtemp()
ins = sorted(p for p in set(pa) | set(pb) if 'input' in (pa.get(p), pb.get(p)))
see = sorted(n for n in na & nb if n not in ins and not n.endswith('_m'))
rnd = random.Random(3); N = len(ins); T = int(sys.argv[3]) if len(sys.argv) > 3 else 8000
v = [rnd.randint(0, 1) for _ in ins]; vec = [v[:]]
for k in range(T):
    if k % 200 == 0: wt = [rnd.choice((.02, .3, 3)) for _ in ins]
    v[rnd.choices(range(N), wt)[0]] ^= 1; vec.append(v[:])
open(w + '/vec', 'w').write('\n'.join(''.join(map(str, x)) for x in vec) + '\n'); open(w + '/a.v', 'w').write(a); open(w + '/b.v', 'w').write(b)
tb = f"module tb; reg [{N-1}:0] i; reg [{N-1}:0] m[0:{T}]; integer k;\n" + ''.join(f"wire {p}=i[{N-1-k}];\n" for k, p in enumerate(ins))
for x, d in (('va', pa), ('vb', pb)):
    io = [p for p in d if p not in ins]
    tb += ''.join(f"wire {x}_{p}; pullup({x}_{p});\n" for p in io) + f"{x} u{x}(" + ','.join(f".{p}({p if p in ins else x+'_'+p})" for p in d) + ");\n"
tb += f'initial begin $readmemb("{w}/vec",m); for(k=0;k<={T};k=k+1) begin i=m[k]; #20 $display("%b %b",{{{",".join("uva."+p for p in see)}}},{{{",".join("uvb."+p for p in see)}}}); end end endmodule'
open(w + '/tb.v', 'w').write(tb)
r = subprocess.run(f'cd {w}; iverilog -g2005 -o s tb.v a.v b.v && timeout 400 vvp -n s', shell=True, capture_output=True, text=True)
bad = {}; known = steps = 0; seen = {}
for l in r.stdout.split('\n'):
    if ' ' not in l: continue
    x, y = l.split(); steps += 1
    for p, q, s in zip(see, x, y):
        if q in '01' and s in '01':
            known += 1; seen.setdefault(p, set()).add(q)
            if q != s: bad.setdefault(p, steps)
t = sum(len(x) == 2 for x in seen.values())
print(os.path.basename(sys.argv[1]), f'{N} inputs, {len(see)} signals compared, {t} of them toggled, {steps} steps:', f'{len(bad)} DIFFER {list(bad.items())[:6]}' if bad else 'same', r.stderr.strip()[:200])
