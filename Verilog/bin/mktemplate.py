#!/usr/bin/env python3
"""Write a topld.pl template for a module from its schematic.

usage: mktemplate.py script-dir library(.lbr or .sch) M112D.sch ...

Only for boards that are all logic.  Anything it doesn't understand is an error.
"""
import collections, os, re, subprocess, sys, tempfile
import xml.etree.ElementTree as ET
from check_modules import library, sections

GATES = {  # type: (function, [(output, inputs), ...])
    '7400': ('nand', '3=1,2 6=4,5 8=9,10 11=12,13'), '7402': ('nor', '1=2,3 4=5,6 10=8,9 13=11,12'),
    '7401': ('oc', '1=2,3 4=5,6 10=8,9 13=11,12'), '7404': ('nand', '2=1 4=3 6=5 8=9 10=11 12=13'),
    '7410': ('nand', '12=1,2,13 6=3,4,5 8=9,10,11'), '7420': ('nand', '6=1,2,4,5 8=9,10,12,13'),
    '7430': ('nand', '8=1,2,3,4,5,6,11,12'), '7440': ('nand', '6=1,2,4,5 8=9,10,12,13')}
AOI = {  # type: [(output, and gates, expander pins), ...]
    '7450': [('8', '1,13 9,10', '11 12'), ('6', '2,3 4,5', '')], '7453': [('8', '1,13 2,3 4,5 9,10', '11 12')],
    '74H53': [('8', '1,13 2,3 4,5,6 9,10', '11 12')]}
EXPANDER = {'7460': [('11 12', '1,2,3,13'), ('10 9', '4,5,6,8')]}
CHIPS = {'7474': ('sn7474', '1 2 3 4 10 11 12 13', '5 6 8 9'),
         '74H55': ('sn74h55', '1 2 3 4 10 11 12 13', '8'), '74182': ('sn74182', '1 2 3 4 5 6 13 14 15', '7 9 10 11 12'),
         '7472': ('sn7472', '2 3 4 5 9 10 11 12 13', '6 8'), '74H72': ('sn74h72', '2 3 4 5 9 10 11 12 13', '6 8'), '7482': ('sn7482', '2 3 5 13 14', '1 12 10'),
         '74193': ('sn74193', '1 4 5 9 10 11 14 15', '2 3 6 7 12 13'), '74154': ('sn74154', '18 19 20 21 22 23', '1 2 3 4 5 6 7 8 9 10 11 13 14 15 16 17'),
         '74181': ('sn74181', '1 2 3 4 5 6 7 8 18 19 20 21 22 23', '9 10 11 13 14 15 16 17')}
FLOPS = {'7474': [('5', '6'), ('9', '8')]}

def natural(x): return [int(t) if t.isdigit() else t for t in re.findall(r'\d+|\D+', x)]

def kind(value):
    v = re.sub(r'^(SN|DEC)', '', value.upper()); v = re.sub(r'N$', '', v)
    for t in (v, re.sub(r'^74(H|S|LS|F)', '74', v)):
        if t in GATES or t in AOI or t in EXPANDER or t in CHIPS: return t
    raise SystemExit(f'no idea what a {value} is')

class Module:
    def __init__(self, S, lib, sch):
        self.name = os.path.basename(sch)[:-4]; self.mod = re.match(r'[A-Z]\d+', self.name)[0]; self.io = lib[self.mod]
        with tempfile.TemporaryDirectory() as w:
            subprocess.run(['perl', S + '/pinlst', os.path.abspath(sch)], cwd=w, capture_output=True)
            P = sections(f'{w}/{self.name}/{self.name}pins.txt')
            V = {l.split()[0]: l.split()[1] for l in open(f'{w}/{self.name}/{self.name}prts.txt') if len(l.split()) > 4}
        chips = {p: kind(V[p]) for p in P if re.match(r'(E|IC)\d+$', p)}
        bad = [p for p in P if re.match(r'(Q|T|DL)\d', p)]
        if bad: raise SystemExit(f'{self.name} has {" ".join(bad)}')
        edge = max((p for p in P if p not in chips and not re.match(r'[RCD]\d', p)), key=lambda p: len({x[0] for x in P[p]} & set(self.io)))
        self.pin = {p: {x[0]: x[3] for x in P[p] if not x[3].startswith('*')} for p in P}
        self.pad = {}
        for x in P[edge]:
            if not x[3].startswith('*'): self.pad.setdefault(x[3], x[0].lower())
        driven = {self.pin[p][o] for p, t in chips.items() for o in self.outputs(t) if o in self.pin[p]}
        self.high = {'VCC'} | {a for p, r in self.pin.items() if re.match(r'R\d', p) for a, b in (list(r.values()), list(r.values())[::-1]) if b == 'VCC' and a not in driven and not self.isinput(a)}
        self.chips = chips; self.lines = []; self.locals = {}; self.needed = set()
        # What makes each net: ('not', [and terms]) or ('flop', q, qn)
        self.eq = {}; self.oc = collections.defaultdict(list); extra = collections.defaultdict(list)
        for p, t in chips.items():
            n = self.pin[p]
            for out, ins in EXPANDER.get(t, ()):
                if any(o in n for o in out.split()):
                    for o in out.split():
                        if o in n: extra[n[o]].append([n.get(i) for i in ins.split(',')])
        # Gates with their expander pins wired together are one big gate.
        for p, t in chips.items():
            n = self.pin[p]
            for o, g, x in AOI.get(t, ()):
                for k in x.split():
                    if k in n: extra[n[k]] += [[n.get(i) for i in a.split(',')] for a in g.split()]
        for p, t in chips.items():
            n = self.pin[p]
            if t in GATES:
                f, g = GATES[t]
                for o, ins in (x.split('=') for x in g.split()):
                    if o not in n: continue
                    ins = [n.get(i) for i in ins.split(',')]
                    terms = [[i] for i in ins] if f == 'nor' else [ins]
                    if f == 'oc': self.oc[n[o]] += terms
                    else: self.eq[n[o]] = terms
            for o, g, x in AOI.get(t, ()):
                if o in n: self.eq[n[o]] = next((extra[n[k]] for k in x.split() if k in n), [[n.get(i) for i in a.split(',')] for a in g.split()])
        self.isoc = {o for o in self.oc if o in self.pad}
        for o in self.oc: self.eq[o] = self.oc[o]
        self.flop = {}
        for p, t in chips.items():
            for q, qn in FLOPS.get(t, ()):
                a, b = self.pin[p].get(q), self.pin[p].get(qn)
                if a and b:  # Use just one of them, if the other is internal.
                    if b not in self.pad: self.flop[b] = a
                    elif a not in self.pad: self.flop[a] = b
        self.uses = collections.Counter(i for e in self.eq.values() for t in self.simple(e) for i in t)
        for p, t in chips.items():
            if t in CHIPS:
                for i in CHIPS[t][1].split():
                    if i in self.pin[p]: self.uses[self.pin[p][i]] += 1 if t in FLOPS else 2
        self.emit()
    def isinput(self, n):
        "An input can have a pull-up, but that doesn't make it a constant."
        return n in self.pad and any(p.lower() == self.pad[n] and d == 'in' for p, d in self.io.items())
    def outputs(self, t):
        if t in GATES: return [x.split('=')[0] for x in GATES[t][1].split()]
        if t in AOI: return [x[0] for x in AOI[t]]
        if t in EXPANDER: return [o for x in EXPANDER[t] for o in x[0].split()]
        return CHIPS[t][2].split()
    def simple(self, terms):
        "Drop constant inputs, and gates with an input at ground."
        out = []
        for t in terms:
            if 'GND' in t: continue
            t = [i for i in dict.fromkeys(t) if i is not None and i not in self.high]
            t.sort(key=lambda i: (i not in self.pad, natural(self.pad.get(i, i))))
            if not t: raise SystemExit(f'{self.name}: a gate with nothing but constant inputs')
            out.append(t)
        return out
    def net(self, n):
        "A net as a variable, or None if it isn't one"
        if n in self.pad: return "$pad{'%s'}" % self.pad[n]
        if n in self.locals: return self.locals[n]
        return None
    def ref(self, n, neg=False):
        "How to refer to a net in an expression: (text, precedence), 3 = atom, 2 = and, 1 = or"
        if n in self.flop: return self.ref(self.flop[n], not neg)
        v = self.net(n)
        if v:
            if n in self.pad and (n in self.eq or n in self.made): self.needed.add(self.pad[n])
            return ('!' if neg else '') + v, 3
        if n not in self.eq: raise SystemExit(f'{self.name}: nothing drives {n}')
        return self.expr(n, neg)
    def expr(self, n, neg=False):
        "The equation for a net.  The gates all invert, so 'not inverted' needs a '!'."
        terms = self.simple(self.eq[n])
        if not neg and len(terms) == 1 and all(self.inverted(i) for i in terms[0]) and len(terms[0]) > 1:
            return self.join([self.ref(i, True) for i in terms[0]], '#', 1)  # DeMorgan
        if not neg and all(len(t) == 1 and self.inverted(t[0]) for t in terms):
            return self.join([self.ref(t[0], True) for t in terms], '&', 2)
        a = [self.join([self.ref(i) for i in t], '&', 2) for t in terms]
        text, p = self.join(a, '#', 1)
        if neg: return text, p
        if p == 3: return (text[1:] if text[0] == '!' else '!' + text), 3
        return f'!({text})', 3
    def inverted(self, n):
        "Is it an internal gate that only this uses?"
        return self.net(n) is None and n in self.eq
    def join(self, parts, op, level):
        if len(parts) == 1: return parts[0]
        return f' {op} '.join(t if p >= level else f'({t})' for t, p in parts), level
    def emit(self):
        made = self.made = {self.pin[p][o] for p, t in self.chips.items() if t in CHIPS for o in CHIPS[t][2].split() if o in self.pin[p]}
        # Internal nets that deserve a name.
        for n in sorted(set(self.eq) | made, key=natural):
            if n in self.pad or n in self.flop: continue
            if n in made and self.uses[n] or n in self.eq and self.uses[n] > 1:
                if n in self.eq and all(len(t) == 1 for t in self.simple(self.eq[n])) and len(self.simple(self.eq[n])) == 1: continue  # just an inverter
                self.locals[n] = '$n%d' % (len(self.locals) + 1)
        body = []
        def out(n):
            text, p = self.expr(n, True) if n in self.isoc else self.expr(n)
            v = self.net(n)
            if n in self.isoc: body.append((natural(v), f'  &ocassign({v}, "{text}") if defined {v};\n'))
            else: body.append((natural(v), self.wrap(f'{v} = {text}', None if n in self.locals else v)))
        for n in self.eq:
            if self.net(n): out(n)
        chips = []
        for p, t in sorted(self.chips.items(), key=lambda x: natural(x[0])):
            if t not in CHIPS: continue
            sub, ins, outs = CHIPS[t]; n = self.pin[p]; halves = [(ins, outs)]
            if t == '7474': halves = [('1 2 3 4', '5 6'), ('10 11 12 13', '9 8')]
            for ins, outs in halves:
                if not any(o in n for o in outs.split()): continue
                a = []
                for o in outs.split():
                    if o in n and self.net(n[o]): a.append((int(o), self.net(n[o])))
                if not a: continue
                for i in ins.split():
                    if i not in n or n[i] in self.high:
                        if t in ('7472', '74H72', '74H55', '74182'): a.append((int(i), '"\'b\'1"'))
                        continue
                    if n[i] == 'GND': a.append((int(i), '"\'b\'0"')); continue
                    text, q = self.ref(n[i]); a.append((int(i), text if re.fullmatch(r"\$pad\{'\w+'\}|\$n\d+", text) else f'"({text})"' if q < 3 else f'"{text}"'))
                txt = ', '.join(f'{k} => {v}' for k, v in sorted(a)); line = f"  &chip('{sub}', "
                for w in re.split(r'(?<=,) (?=\d+ =>)', txt):
                    if len(line.split('\n')[-1]) + len(w) > 78: line = line.rstrip() + '\n    '
                    line += w + ' '
                chips.append(line.rstrip() + ');\n')
        s = f'sub {self.mod.lower()} {{\n'
        if self.needed: s += self.fill("  # These are used inside, even if their pads are NC.\n  &need(", [f"'{x}'" for x in sorted(self.needed, key=natural)], ');\n')
        if self.locals: s += f"  local({', '.join(self.locals.values())}) = " + (f"&internal({len(self.locals)});\n")
        s += ''.join(x for k, x in sorted(body, key=lambda x: x[0])) + ''.join(chips)
        for p in sorted(self.io, key=natural):
            n = next((k for k, v in self.pad.items() if v == p.lower()), None)
            if self.io[p] == 'pas' and n in self.high and n != 'VCC': s += f"  &qcode(\"$pad{{'{p.lower()}'}} = 'b'1;\\n\") if defined $pad{{'{p.lower()}'}};\n"
        self.text = s + "}\n$hidden{'%s'} = 0;\n" % self.mod.lower()
    def fill(self, head, items, tail):
        s = head; line = len(head.split('\n')[-1])
        for k, i in enumerate(items):
            i += ', ' if k < len(items) - 1 else tail
            if line + len(i) > 79: s = s.rstrip() + '\n    '; line = 4
            s += i; line += len(i)
        return s
    def wrap(self, eq, v):
        cond = f' if defined {v}' if v else ''
        one = f'  &qcode("{eq};\\n"){cond};\n'
        if len(one) <= 100: return one
        bits = re.split(r'(?<=[^!]) (?=[#] )', eq); s = '  &qcode("' + bits[0]
        for b in bits[1:]: s += '" .\n         " ' + b
        return s + f';\\n"){cond};\n'

if __name__ == '__main__':
    lib = library(sys.argv[2])
    for f in sys.argv[3:]: print(Module(os.path.abspath(sys.argv[1]), lib, f).text)
