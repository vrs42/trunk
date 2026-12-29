#!/usr/bin/env python3
"""One-chip tests for topld.pl, smaller.pl and cupl2v.pl.

usage: run_tests.py [script-dir] [part ...]

Each part gets a netlist with just that part in it, which goes through the
whole pipeline.  The Verilog is simulated (with Icarus Verilog), and its
outputs are compared with a model of the part, written from the data sheet.
Inputs change one at a time, so there are no races to worry about.
"""
import os, random, subprocess, sys, tempfile

PARTS = {}
def comb(name, ins, outs, f, oc=False, tri=False):
    "f(inputs as dict by pad) returns the outputs, in order.  None is 'off'."
    PARTS[name] = dict(ins=str(ins).split(), outs=str(outs).split(), f=f, oc=oc, tri=tri)
def seq(name, ins, outs, model, init):
    "model(old, new, state) returns (state, outputs); init is pads to set first."
    PARTS[name] = dict(ins=ins.split(), outs=outs.split(), model=model, init=init, oc=False, tri=False)

def gates(name, spec, fn, oc=False):
    "spec is like '3=1,2 6=4,5'"
    g = [(o, i.split(',')) for o, i in (x.split('=') for x in spec.split())]
    ins = ' '.join(dict.fromkeys(p for o, i in g for p in i))
    comb(name, ins, ' '.join(o for o, i in g), lambda p: [int(fn([p[x] for x in i])) for o, i in g], oc)
NAND = lambda v: not all(v)
AND = all
OR = any
NOR = lambda v: not any(v)
XOR = lambda v: sum(v) & 1
XNOR = lambda v: not sum(v) & 1
NOT = lambda v: not v[0]
BUF = lambda v: v[0]
AOI = lambda *n: (lambda v: not any(all(v[sum(n[:k]):sum(n[:k+1])]) for k in range(len(n))))
AO = lambda *n: (lambda v: any(all(v[sum(n[:k]):sum(n[:k+1])]) for k in range(len(n))))
Q2 = '3=1,2 6=4,5 8=9,10 11=12,13'
HEX = '2=1 4=3 6=5 8=9 10=11 12=13'
gates('SN7400', Q2, NAND); gates('SN7437', Q2, NAND); gates('SN7408', Q2, AND); gates('SN7432N', Q2, OR); gates('SN7486', Q2, XOR)
gates('SN7438', Q2, NAND, True); gates('SN7401', '1=2,3 4=5,6 10=8,9 13=11,12', NAND, True)
gates('SN7402', '1=2,3 4=5,6 10=8,9 13=11,12', NOR); gates('SN7404', HEX, NOT)
gates('SN7406', HEX, NOT, True); gates('SN7407', HEX, BUF, True); gates('SN7417', HEX, BUF, True); gates('SN7416', HEX, NOT, True)
T3 = '12=1,2,13 6=3,4,5 8=9,10,11'
gates('SN7410', T3, NAND); gates('SN7411', T3, AND); gates('SN7412', T3, NAND, True); gates('SN7427', T3, NOR)
gates('SN7420', '6=1,2,4,5 8=9,10,12,13', NAND); gates('SN7421', '6=1,2,4,5 8=9,10,12,13', AND); gates('SN7440', '6=1,2,4,5 8=9,10,12,13', NAND)
gates('SN7430', '8=1,2,3,4,5,6,11,12', NAND)
gates('SN7450', '8=1,13,9,10 6=2,3,4,5', AOI(2, 2))
gates('SN7453', '8=1,13,2,3,4,5,9,10', AOI(2, 2, 2, 2)); gates('SN74H53', '8=1,13,2,3,4,5,6,9,10', AOI(2, 2, 3, 2))
gates('SN74H52', '8=1,2,3,4,5,10,11,12,13', AO(2, 3, 2, 2)); gates('SN74H55', '8=1,2,3,4,10,11,12,13', AOI(4, 4))
gates('SN74266', '3=1,2 4=5,6 10=8,9 11=12,13', XNOR, True); gates('DEC8242', '3=1,2 4=5,6 10=8,9 11=12,13', XNOR, True)
gates('DS75451N', '3=1,2 5=6,7', AND, True); gates('DS75452N', '3=1,2 5=6,7', NAND, True)
gates('DS8640N', '3=4,5 2=6,7 14=9,10 13=11,12', NOR); gates('DS8881N', '1=2,3 4=5,6 10=8,9 13=11,12', NAND, True)

def num(p, pads):  # most significant first
    n = 0
    for x in pads.split(): n = 2 * n + p[x]
    return n
def bits(n, w): return [n >> k & 1 for k in range(w)]  # least significant first
def decode(sel, outs, en=lambda p: 1, lo=True):
    k = outs.split()
    return lambda p: [int((num(p, sel) == i and bool(en(p))) != lo) for i in range(len(k))]
comb('SN7442', '15 14 13 12', '1 2 3 4 5 6 7 9 10 11', decode('12 13 14 15', '1 2 3 4 5 6 7 9 10 11'))
comb('DEC8251', '15 14 1 2', '13 12 11 10 9 3 4 5 6 7', decode('2 1 14 15', '13 12 11 10 9 3 4 5 6 7'))
comb('SN74138', '1 2 3 4 5 6', '15 14 13 12 11 10 9 7', decode('3 2 1', '15 14 13 12 11 10 9 7', lambda p: p['6'] and not p['4'] and not p['5']))
_a = decode('3 2', '4 5 6 7', lambda p: not p['1']); _b = decode('13 14', '12 11 10 9', lambda p: not p['15'])
comb('SN74139', '1 2 3 15 14 13', '4 5 6 7 12 11 10 9', lambda p: _a(p) + _b(p))
_c = decode('3 13', '7 6 5 4', lambda p: p['1'] and not p['2']); _d = decode('3 13', '9 10 11 12', lambda p: not p['15'] and not p['14'])
comb('SN74155', '1 2 3 13 14 15', '7 6 5 4 9 10 11 12', lambda p: _c(p) + _d(p))
_o = '1 2 3 4 5 6 7 8 9 10 11 13 14 15 16 17'
comb('SN74154', '23 22 21 20 18 19', _o, decode('20 21 22 23', _o, lambda p: not p['18'] and not p['19']))
def sel16(p): return [int(bool(p['9']) or not p['8 7 6 5 4 3 2 1 23 22 21 20 19 18 17 16'.split()[num(p, '11 13 14 15')]])]
comb('SN74150', '8 7 6 5 4 3 2 1 23 22 21 20 19 18 17 16 9 11 13 14 15', '10', sel16)
def sel8(p):
    y = int(not p['7'] and bool(p['4 3 2 1 15 14 13 12'.split()[num(p, '9 10 11')]])); return [y, 1 - y]
comb('SN74151', '4 3 2 1 15 14 13 12 7 9 10 11', '5 6', sel8)
def sel153(p):
    s = num(p, '2 14'); return [int(not p['1'] and p[str(6 - s)]), int(not p['15'] and p[str(10 + s)])]
comb('SN74153', '1 2 3 4 5 6 10 11 12 13 14 15', '7 9', sel153)
M4 = ((2, 3), (5, 6), (11, 10), (14, 13))
comb('SN74157', '1 2 3 5 6 10 11 13 14 15', '4 7 9 12', lambda p: [int(not p['15'] and p[str(x[p['1']])]) for x in M4])
comb('SN74257', '1 2 3 5 6 10 11 13 14 15', '4 7 9 12', lambda p: [None if p['15'] else p[str(x[p['1']])] for x in M4], tri=True)
comb('SN74258', '1 2 3 5 6 10 11 13 14 15', '4 7 9 12', lambda p: [None if p['15'] else 1 - p[str(x[p['1']])] for x in M4], tri=True)
comb('SN74125', '1 2 4 5 9 10 12 13', '3 6 8 11', lambda p: [None if p[e] else p[a] for a, e in (('2', '1'), ('5', '4'), ('9', '10'), ('12', '13'))], tri=True)
comb('SN74240', '1 2 4 6 8 11 13 15 17 19', '18 16 14 12 9 7 5 3', lambda p: [None if p['1'] else 1 - p[a] for a in '2 4 6 8'.split()] + [None if p['19'] else 1 - p[a] for a in '11 13 15 17'.split()], tri=True)
comb('SN74244', '1 2 4 6 8 11 13 15 17 19', '18 16 14 12 9 7 5 3', lambda p: [None if p['1'] else p[a] for a in '2 4 6 8'.split()] + [None if p['19'] else p[a] for a in '11 13 15 17'.split()], tri=True)
comb('SN74367', '1 2 4 6 10 12 14 15', '3 5 7 9 11 13', lambda p: [1 if p[e] else p[a] for a, e in (('2', '1'), ('4', '1'), ('6', '1'), ('10', '1'), ('12', '15'), ('14', '15'))], oc=True)
comb('SN74368', '1 2 4 6 10 12 14 15', '3 5 7 9 11 13', lambda p: [1 if p[e] else 1 - p[a] for a, e in (('2', '1'), ('4', '1'), ('6', '1'), ('10', '1'), ('12', '15'), ('14', '15'))], oc=True)
def pri(p):
    i = [p[x] for x in '10 11 12 13 1 2 3 4'.split()]
    if p['5']: return [1] * 5
    if all(i): return [1, 1, 1, 0, 1]
    k = 7 - max(n for n in range(8) if not i[n]); return bits(k, 3) + [1, 0]
comb('SN74148', '10 11 12 13 1 2 3 4 5', '9 7 6 15 14', pri)
comb('SN7482', '2 3 5 13 14', '1 12 10', lambda p: bits(num(p, '14 2') + num(p, '13 3') + p['5'], 3))
comb('SN7483', '10 8 3 1 11 7 4 16 13', '9 6 2 15 14', lambda p: bits(num(p, '1 3 8 10') + num(p, '16 4 7 11') + p['13'], 5))
def cmp4(p):
    a, b = num(p, '15 13 12 10'), num(p, '1 14 11 9')
    if a != b: return [int(a > b), 0, int(a < b)]
    if p['3']: return [0, 1, 0]
    return [int(not p['2']), 0, int(not p['4'])]
comb('SN7485', '1 2 3 4 9 10 11 12 13 14 15', '5 6 7', cmp4)
comb('SN7487', '1 2 5 8 10 13', '3 6 9 12', lambda p: [1 - p['1'] if p['8'] else (p[a] if p['1'] else 1 - p[a]) for a in '2 5 10 13'.split()])
def par(p):
    if p['3'] == p['4']: return [1 - p['3']] * 2
    odd = sum(p[x] for x in '8 9 10 11 12 13 1 2'.split()) & 1
    return [int(odd != p['3']), int(odd != p['4'])]
comb('SN74180', '1 2 3 4 8 9 10 11 12 13', '5 6', par)
def alu(p):  # Active high data.  Carry in and out are active low.
    a, b, s, c = num(p, '19 21 23 2'), num(p, '18 20 22 1'), num(p, '3 4 5 6'), 1 - p['7']
    n = 15 - b; inv = lambda x: x & 15 ^ 15
    logic = [inv(a), inv(a | b), inv(a) & b, 0, inv(a & b), n, a ^ b, a & n, inv(a) | b, inv(a ^ b), b, a & b, 15, a | n, a | b, a][s]
    x, y = [(a, 0), (a | b, 0), (a | n, 0), (15, 0), (a, a & n), (a | b, a & n), (a, n), (a & n, 15), (a, a & b), (a, b), (a | n, a & b), (a & b, 15), (a, a), (a | b, a), (a | n, a), (a, 15)][s]
    f = logic if p['8'] else x + y + c & 15
    # The carry doesn't depend on the mode.
    return bits(f, 4) + [int(x + y + c <= 15), int(f == 15)]
comb('SN74181', '1 2 3 4 5 6 7 8 18 19 20 21 22 23', '9 10 11 13 16 14', alu)
def cla(p):
    g = [1 - p[x] for x in '3 1 14 5'.split()]; q = [1 - p[x] for x in '4 2 15 6'.split()]; c = [p['13']]
    for k in range(3): c.append(int(g[k] or q[k] and c[k]))
    G = 0
    for k in range(4): G = int(g[k] or q[k] and G)
    return c[1:] + [1 - G, 1 - int(all(q))]
comb('SN74182', '1 2 3 4 5 6 13 14 15', '12 11 9 10 7', cla)
comb('DS8641N', '2 5 11 14 7 9', '1 4 12 15 3 6 10 13', lambda p: (lambda b: b + [1 - x for x in b])([int(not (p[i] and not p['7'] and not p['9'])) for i in '2 5 11 14'.split()]), oc=True)
comb('AM26S10', '4 5 11 13 12', '2 7 9 15 3 6 10 14', lambda p: (lambda b: b + [1 - x for x in b])([int(not (p[i] and not p['12'])) for i in '4 5 11 13'.split()]), oc=True)
comb('N8263', '1 2 3 4 5 6 15 16 17 18 19 20 21 22 23', '10 11 13 14', lambda p: [p['15'] ^ [0, p[c], p[b], p[a]][p['17'] + 2 * p['16']] for a, b, c in (('4', '5', '6'), ('1', '2', '3'), ('23', '22', '21'), ('20', '19', '18'))])

# --- DEC modules, with the pins from dec-m.lbr
gates('M111', 'B1=A1 D2=C1 E1=D1 H1=F1 F2=E2 K1=J1 J2=H2 M1=L1 L2=K2 P1=N1 N2=M2 S1=R1 R2=P2 U1=V1 T2=S2 V2=U2', NOT)
gates('M101', ' '.join('%s=%s,C1' % tuple(x.split('=')) for x in 'B1=A1 E1=D1 F2=E2 H1=F1 J2=H2 K1=J1 L2=K2 M1=L1 N2=M2 P1=N1 R2=P2 S1=R1 T2=S2 U1=V1 V2=U2'.split()), NAND)
gates('M113', 'C1=A1,B1 F1=D1,E1 F2=D2,E2 K1=H1,J1 K2=H2,J2 N1=L1,M1 N2=L2,M2 S1=P1,R1 S2=P2,R2 V2=T2,U2', NAND)
gates('M115', 'D1=A1,B1,C1 J1=E1,F1,H1 N1=K1,L1,M1 U1=P1,R1,S1 H2=D2,E2,F2 M2=J2,K2,L2 S2=N2,P2,R2 V1=T2,U2,V2', NAND)
F4 = 'E1=A1,B1,C1,D1 L1=F1,H1,J1,K1 S1=M1,N1,P1,R1 J2=D2,E2,F2,H2 P2=K2,L2,M2,N2 V2=R2,S2,T2,U2'
gates('M117', F4, NAND); gates('M627', F4, NAND); gates('M617', F4, NAND); gates('M121', F4, AOI(2, 2))
gates('M119', 'J2=A1,B1,C1,D1,D2,E2,F2,H2 P2=F1,H1,J1,K1,K2,L2,M2,N2 V2=M1,N1,P1,R1,R2,S2,T2,U2', NAND)
gates('M516', F4, NAND); gates('M661', 'D2=F2,H2,J2 K2=M2,N2,P2 S2=T2,U2,V2', AND); gates('M650', 'D2=F2,H2,J2 K2=M2,N2,P2 S2=T2,U2,V2', AND)
gates('M506', F4, lambda v: not (not v[0] and all(v[1:])))
_m = [AOI(4, 2, 2, 2, 3), AOI(4, 2, 2, 4), AOI(2, 2)]
_i = ['A1 B1 C1 D1 E1 F1 H1 J1 K1 L1 M1 N1 P1', 'D2 E2 F2 H2 J2 K2 L2 M2 N2 P2 R2 S2', 'S1 U1 V1 U2']
comb('M160', ' '.join(_i), 'R1 T2 V2', lambda p: [int(f([p[x] for x in i.split()])) for f, i in zip(_m, _i)])
_t = 'D2 E2 J2 N2 F2 M2 H2 L2 P2 R2'; _f = 'D1 E1 J1 N1 F1 M1 H1 L1 P1 R1'
_e = lambda p: p['S1'] and p['S2'] and p['T2']
def bcd(p):  # Outputs 8 and 9 ignore IN1 and IN2
    h = decode('U1 V2 U2 V1', _t, _e, False)(p); h[8] = int(bool(_e(p) and p['U1'] and not p['V1'])); h[9] = int(bool(_e(p) and p['U1'] and p['V1']))
    return h + [1 - x for x in h]
comb('M161', 'S1 S2 T2 U1 V2 U2 V1', _t + ' ' + _f, bcd)
_b6 = [x.split() for x in 'D1:A1 C1|E1:B1 C1|K1:F1 J1|L1:H1 J1|R1:M1 P1|S1:N1 P1|H2:D2 F2|J2:E2 F2|N2:K2 M2|P2:L2 M2|U2:R2 T2|V2:S2 T2'.replace(':', ' ').split('|')]
comb('M623', ' '.join(dict.fromkeys(x for g in _b6 for x in g[1:])), ' '.join(g[0] for g in _b6), lambda p: [int(p[a] or p[b]) for o, a, b in _b6], oc=True)

# --- Things with a memory
rise = lambda o, n, p: n[p] and not o[p]
fall = lambda o, n, p: o[p] and not n[p]
def dff(specs):
    "specs: list of (q, qn, d, ck, clr, pre), clr and pre are active low"
    def model(o, n, s):
        s = list(s) if s else [None] * len(specs)
        out = []
        for k, (q, qn, d, ck, clr, pre) in enumerate(specs):
            if rise(o, n, ck): s[k] = n[d]
            if pre and not n[pre]: s[k] = 1
            if clr and not n[clr]: s[k] = 0
            out += [s[k]] + ([None if s[k] is None else 1 - s[k]] if qn else [])
        return s, out
    return model
def flops(name, model, text, ins):
    sp = [tuple(None if x == '-' else x for x in t.split(',')) for t in text.split()]
    seq(name, ins, ' '.join(x for s in sp for x in s[:2] if x), model(sp), {})
flops('SN7474', dff, '5,6,2,3,1,4 9,8,12,11,13,10', '1 2 3 4 10 11 12 13')
flops('SN74174', dff, '2,-,3,9,1,- 5,-,4,9,1,- 7,-,6,9,1,- 10,-,11,9,1,- 12,-,13,9,1,- 15,-,14,9,1,-', '1 3 4 6 9 11 13 14')
flops('SN74175', dff, '2,3,4,9,1,- 7,6,5,9,1,- 10,11,12,9,1,- 15,14,13,9,1,-', '1 4 5 9 12 13')
flops('M216', dff, 'E1,F1,C1,B1,A1,D1 H2,J2,E2,D2,A1,F2 L1,M1,J1,H1,A1,K1 P2,R2,M2,L2,K2,N2 S1,U1,P1,N1,K2,R1 V2,V1,T2,S2,K2,U2', 'A1 B1 C1 D1 D2 E2 F2 H1 J1 K1 K2 L2 M2 N1 N2 P1 R1 S2 T2 U2')
flops('DEC4015', dff, '6,-,2,13,3,4 7,-,1,13,3,5 9,-,15,13,3,11 10,-,14,13,3,12', '1 2 3 4 5 11 12 13 14 15')
def jkff(edge):
    def make(specs):
        def model(o, n, s):
            s = list(s) if s else [None] * len(specs); out = []
            for k, (q, qn, j, kk, ck, clr, pre) in enumerate(specs):
                if edge(o, n, ck):
                    s[k] = {(0, 0): s[k], (0, 1): 0, (1, 0): 1}.get((n[j], n[kk]), None if s[k] is None else 1 - s[k])
                if pre and not n[pre]: s[k] = 1
                if clr and not n[clr]: s[k] = 0
                out += [s[k], None if s[k] is None else 1 - s[k]]
            return s, out
        return model
    return make
flops('SN7473', jkff(fall), '12,13,14,3,1,2,- 9,8,7,10,5,6,-', '1 2 3 5 6 7 10 14')
flops('SN7476', jkff(fall), '15,14,4,16,1,3,2 11,10,9,12,6,8,7', '1 2 3 4 6 7 8 9 12 16')
flops('M207', jkff(fall), 'E1,F1,D1,C1,B1,A1,- H2,J2,F2,E2,D2,A1,- L1,M1,K1,J1,H1,A1,- S1,U1,R1,P1,N1,K2,- V2,V1,U2,T2,S2,K2,- P2,R2,N2,M2,L2,K2,-', 'A1 B1 C1 D1 D2 E2 F2 H1 J1 K1 K2 L2 M2 N1 N2 P1 R1 S2 T2 U2')
def jk3(o, n, s):  # sn7470, sn7472 with the J and K inputs gated
    return None
def gated(star, edge):
    def model(o, n, s):
        J = n['3'] and n['4'] and (n['5'] != star); K = (n['9'] != star) and n['10'] and n['11']
        if edge(o, n, '12'): s = (None if s is None else 1 - s) if J and K else 1 if J else 0 if K else s
        if not n['13']: s = 1
        if not n['2']: s = 0
        return s, [s, None if s is None else 1 - s]
    return model
seq('SN7470', '2 3 4 5 9 10 11 12 13', '8 6', gated(1, rise), {}); seq('SN7472', '2 3 4 5 9 10 11 12 13', '8 6', gated(0, fall), {})
def latch(o, n, s):
    s = dict(s or {})
    for q, d, g in (('16', '2', '13'), ('15', '3', '13'), ('10', '6', '4'), ('9', '7', '4')):
        if n[g]: s[q] = n[d]
    v = [s.get(q) for q in ('16', '15', '10', '9')]
    return s, v + [None if x is None else 1 - x for x in v]
seq('SN7475', '2 3 4 6 7 13', '16 15 10 9 1 14 11 8', latch, {})
def ripple(cka, ckb, nxt, r0, r9, dec=lambda b: b):
    def model(o, n, s):
        a, b = s or (None, None)
        if a is not None and fall(o, n, cka): a ^= 1
        if b is not None and fall(o, n, ckb): b = (b + 1) % nxt
        if r0 and all(n[x] for x in r0): a, b = 0, 0
        if r9 and all(n[x] for x in r9): a, b = 1, 4
        return (a, b), [a] + (bits(dec(b), 3) if b is not None else [None] * 3)
    return model
seq('SN7490', '1 2 3 6 7 14', '12 9 8 11', ripple('14', '1', 5, ('2', '3'), ('6', '7')), {})
seq('SN7492', '1 6 7 14', '12 11 9 8', ripple('14', '1', 6, ('6', '7'), None, lambda b: [0, 1, 2, 4, 5, 6][b]), {})
seq('SN7493', '1 2 3 14', '12 9 8 11', ripple('14', '1', 8, ('2', '3'), None), {})
def two393(o, n, s):
    s = list(s or [None, None])
    for k, (ck, cl) in enumerate((('1', '2'), ('13', '12'))):
        if s[k] is not None and fall(o, n, ck): s[k] = s[k] + 1 & 15
        if n[cl]: s[k] = 0
    return s, [b for x in s for b in (bits(x, 4) if x is not None else [None] * 4)]
seq('SN74393', '1 2 12 13', '3 4 5 6 11 10 9 8', two393, {})
def c161(o, n, s):
    if rise(o, n, '2') and n['1']:
        if not n['9']: s = num(n, '6 5 4 3')
        elif n['7'] and n['10'] and s is not None: s = s + 1 & 15
    if not n['1']: s = 0
    return s, [None] * 5 if s is None else bits(s, 4) + [int(s == 15 and n['10'])]
seq('SN74161', '1 2 3 4 5 6 7 9 10', '14 13 12 11 15', c161, {})
def c191(o, n, s):
    if s is not None and n['11'] and rise(o, n, '14') and not n['4']: s = s + (-1 if n['5'] else 1) & 15
    if not n['11']: s = num(n, '9 10 1 15')
    if s is None: return s, [None] * 6
    mx = int(s == (0 if n['5'] else 15))
    return s, bits(s, 4) + [mx, int(not (mx and not n['4'] and not n['14']))]
seq('SN74191', '1 4 5 9 10 11 14 15', '3 2 6 7 12 13', c191, {})
def c193(o, n, s):  # The other clock has to be high for either of them to count.
    if s is not None and n['11'] and not n['14']:
        if rise(o, n, '5') and n['4']: s = s + 1 & 15
        if rise(o, n, '4') and n['5']: s = s - 1 & 15
    if not n['11']: s = num(n, '9 10 1 15')
    if n['14']: s = 0
    if s is None: return s, [None] * 6
    return s, bits(s, 4) + [int(not (s == 15 and not n['5'])), int(not (s == 0 and not n['4']))]
seq('SN74193', '1 4 5 9 10 11 14 15', '3 2 6 7 12 13', c193, {})
PARTS['SN74193']['never'] = lambda n: not n['4'] and not n['5']
def c197(o, n, s):
    s = list(s or [None] * 2)
    if n['1'] and n['13']:
        if s[0] is not None and fall(o, n, '8'): s[0] ^= 1
        if s[1] is not None and fall(o, n, '6'): s[1] = s[1] + 1 & 7
    if not n['1']: s = [n['4'], num(n, '11 3 10')]
    if not n['13']: s = [0, 0]
    return s, [s[0]] + (bits(s[1], 3) if s[1] is not None else [None] * 3)
seq('SN74197', '1 3 4 6 8 10 11 13', '5 9 2 12', c197, {})
def shift(width, ck, edge, clr, nxt, outs=None):
    def model(o, n, s):
        s = list(s or [None] * width)
        if edge(o, n, ck): s = nxt(n, s)
        if clr and not n[clr]: s = [0] * width
        return s, outs(s) if outs else s
    return model
inv = lambda x: None if x is None else 1 - x
seq('SN74164', '1 2 8 9', '3 4 5 6 10 11 12 13', shift(8, '8', rise, '9', lambda n, s: [n['1'] & n['2']] + s[:-1]), {})
def n195(n, s):
    if not n['9']: return [n[x] for x in '4 5 6 7'.split()]
    q = s[0]; a = None if q is None else (n['3'] if q else n['2'])
    return [a] + s[:-1]
seq('SN74195', '1 2 3 4 5 6 7 9 10', '15 14 13 12 11', shift(4, '10', rise, '1', n195, lambda s: s + [inv(s[3])]), {})
def n271(n, s):
    if n['13']: return [n['4']] + s[:-1]
    if n['10']: return [n[x] for x in '3 2 15 14'.split()]
    return s
for _n in ('DEC8271', 'SN74179'):
    seq(_n, '1 2 3 4 6 10 13 14 15', '5 7 9 11 12', shift(4, '6', fall, '1', n271, lambda s: s + [inv(s[3])]), {})
def c7495(o, n, s):
    s = list(s or [None] * 4); ck = '8' if n['6'] else '9'
    if o['6'] == n['6'] and fall(o, n, ck): s = [n[x] for x in '2 3 4 5'.split()] if n['6'] else [n['1']] + s[:-1]
    return s, s
seq('SN7495', '1 2 3 4 5 6 8 9', '13 12 11 10', c7495, {})
PARTS['SN7495']['hold'] = ('6', ('8', '9'))  # The mode changes with the clocks low
def c7496(o, n, s):
    s = list(s or [None] * 5)
    if rise(o, n, '1'): s = [n['9']] + s[:-1]
    if not n['16']: s = [0] * 5 if not n['8'] else s
    if n['8']: s = [1 if n[p] else q for p, q in zip('2 3 4 6 7'.split(), s)]
    return s, s
seq('SN7496', '1 2 3 4 6 7 8 9 16', '15 14 13 11 10', c7496, {})
PARTS['SN7496']['never'] = lambda n: n['8'] and not n['16']
def c173(o, n, s):
    s = list(s or [None] * 4)
    if rise(o, n, '7') and not n['9'] and not n['10']: s = [n[x] for x in '14 13 12 11'.split()]
    if n['15']: s = [0] * 4
    return s, [1] * 4 if n['1'] or n['2'] else s
seq('SN74173', '1 2 7 9 10 11 12 13 14 15', '3 4 5 6', c173, {}); PARTS['SN74173']['oc'] = True
def ram(o, n, s):
    s = dict(s or {}); a = num(n, '13 14 15 1')
    if not n['2'] and not n['3']: s[a] = [n[x] for x in '4 6 10 12'.split()]
    if n['2'] or not n['3']: return s, [1] * 4
    return s, [inv(x) for x in s.get(a, [None] * 4)]
seq('SN74189', '1 2 3 4 6 10 12 13 14 15', '5 7 9 11', ram, {}); PARTS['SN74189']['oc'] = True
def c8202(o, n, s):
    s = list(s or [None] * 10)
    if fall(o, n, '1'): s = [1 - n[str(x)] for x in range(2, 12)]
    if not n['23']: s = [0] * 10
    return s, s
seq('DEC8202', '1 2 3 4 5 6 7 8 9 10 11 23', '22 21 20 19 18 17 16 15 14 13', c8202, {})

def vectors(part, rnd):
    ins = part['ins']; out = []
    if 'f' in part:
        if len(ins) <= 11: return [dict(zip(ins, bits(k, len(ins)))) for k in range(1 << len(ins))]
        for k in range(4000):
            w = rnd.choice((.5, .5, .1, .9)); out.append({x: int(rnd.random() < w) for x in ins})
        return out
    v = {x: 0 for x in ins}; weight = {x: rnd.choice((1, 1, 3)) for x in ins}
    out.append(dict(v))
    for k in range(6000):
        if k % 60 == 0: weight = {x: rnd.choice((0, .3, 1, 4)) for x in ins}; weight[rnd.choice(ins)] = 4
        x = rnd.choices(ins, [weight[i] + .01 for i in ins])[0]; n = dict(v); n[x] ^= 1
        if 'never' in part and part['never'](n): continue
        if 'hold' in part and x == part['hold'][0] and any(v[c] for c in part['hold'][1]): continue
        v = n; out.append(dict(v))
    return out

def test(scripts, name, part, wdir):
    ins, outs = part['ins'], part['outs']; stem = name.lower()
    def sh(cmd, out=None):
        r = subprocess.run(cmd, cwd=wdir, capture_output=True, text=True, timeout=120)
        if out: open(f'{wdir}/{out}', 'w').write(r.stdout)
        return r
    net = {p: f"I_{p}" for p in ins}; net.update({p: f"O_{p}" for p in outs})
    open(f'{wdir}/{stem}prts.txt', 'w').write(f"Part Value Device Package Library Sheet\n\nJ1 CONN CONN CON-X con 1\nU1 {name} {name} X lib 1\n")
    with open(f'{wdir}/{stem}pins.txt', 'w') as f:
        f.write("Part Pad Pin Dir Net\n\n"); d = 'oc' if part['oc'] else 'hiz' if part['tri'] else 'out'
        for k, p in enumerate(net): f.write(f"{'J1' if not k else '  '} {p} {k} pas {net[p]}\n")
        f.write("\n")
        for k, p in enumerate(net): f.write(f"{'U1' if not k else '  '} {p} {p} {'in' if p in ins else d} {net[p]}\n")
        f.write("\n")
    r = sh(['perl', f'{scripts}/topld.pl', stem])
    if 'making u1' in r.stderr: return 'no template'
    if r.returncode: return 'topld: ' + r.stderr.strip()[:90]
    sh(['perl', f'{scripts}/smaller.pl', stem + '.PLD'], 'vv'); sh(['perl', f'{scripts}/smaller.pl', 'vv'], 'x.PLD')
    r = sh(['perl', f'{scripts}/cupl2v.pl', 'x.PLD'], 'x.v')
    if r.returncode: return 'cupl2v: ' + r.stderr.strip()[:90]
    vec = vectors(part, random.Random(name)); low = lambda p: net[p].lower()
    open(f'{wdir}/vec', 'w').write('\n'.join(''.join(str(v[p]) for p in ins) for v in vec) + '\n')
    v = open(f'{wdir}/x.v').read(); ports = v[v.index('module'):]; ports = ports[:ports.index(';')]
    con = [p for p in net if low(p) in ports.replace('(', ' ').replace(')', ' ').replace(',', ' ').split()]
    tb = f"module tb; reg [{len(ins)-1}:0] i; reg [{len(ins)-1}:0] m[0:{len(vec)-1}]; wire " + ', '.join(map(low, net)) + "; integer k;\n"
    tb += ''.join(f"assign {low(p)} = i[{len(ins)-1-k}];\n" for k, p in enumerate(ins))
    if part['oc']: tb += ''.join(f"pullup({low(p)});\n" for p in outs)
    tb += f"{stem} u(" + ', '.join(f".{low(p)}({low(p)})" for p in con) + ");\n"
    tb += f'initial begin $readmemb("vec", m); for (k=0;k<{len(vec)};k=k+1) begin i = m[k]; #10 $display("%b", {{{", ".join(low(p) for p in outs)}}}); end $finish; end endmodule\n'
    open(f'{wdir}/tb.v', 'w').write(tb)
    r = sh(['iverilog', '-g2005', '-o', 'sim', 'tb.v', 'x.v'])
    if r.returncode: return 'verilog: ' + next((l for l in r.stderr.splitlines() if 'error' in l), '')[:90]
    got = [l for l in sh(['vvp', '-n', 'sim']).stdout.split('\n') if l and l[0] in '01xz']
    state = None; old = vec[0]; seen = 0
    for k, n in enumerate(vec):
        if 'f' in part: want = ['z' if x is None else str(int(x)) for x in part['f'](n)]
        else:
            state, w = part['model'](old, n, state); want = [None if x is None else str(x) for x in w]
        old = n
        for p, a, b in zip(outs, want, got[k]):
            if a is None: continue
            seen += 1
            if a != b:
                x = ' '.join(f"{q}={n[q]}" for q in ins)
                return f"output {p} is {b}, should be {a} (step {k}: {x})"[:170]
    return None if seen > len(outs) * 4 else 'test is not testing anything'

if __name__ == '__main__':
    scripts = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__)) + '/..')
    names = [x.upper() for x in sys.argv[2:]] or list(PARTS); bad = 0
    for name in names:
        with tempfile.TemporaryDirectory() as d: why = test(scripts, name, PARTS[name], d)
        bad += why is not None
        if why: print(f"FAIL {name:9} {why}")
    print(f"{len(names) - bad} of {len(names)} parts pass"); sys.exit(bad > 0)
