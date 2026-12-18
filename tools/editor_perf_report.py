#!/usr/bin/env python3
"""Auswertung des Laufzeit-Logs editor-perf.log (IDE-Plugin, [Diagnostics]
EditorPerfLog=1, s. SCA.SharedUI/sources/uEditorPerfLog.pas).

Aufruf:
    python tools/editor_perf_report.py <editor-perf.log> [--top 20]
    python tools/editor_perf_report.py --selftest

Mehrere IDEs schreiben in dieselbe Datei (2026-12-18). Jede Zeile traegt
seitdem pid=<Prozess>; der Bericht trennt danach in Instanzen. Aeltere
Zeilen ohne pid werden ueber die Zeitbasis getrennt: Uhrzeit minus t (ms
seit Logbeginn der Instanz) ist je Instanz fast konstant; Basen, die
weniger als BASE_TOLERANCE_MS auseinanderliegen, gelten als eine Instanz.

Ausgabe (je Instanz):
  * Kopf je Sitzung (Rechner, Grafik, Monitore, IDE, Elemente)
  * je Ereignisart aus den SUM-Zeilen: Anzahl, Mittel, p95 (hoechstes und
    mittleres Fenster-p95), Max, Summe, Anteil an der Gesamtzeit
  * die schlimmsten Einzelereignisse (EVT-Zeilen, nur ueber der Schwelle)
  * Frame-Abstaende ('frame': Abstand zweier Malrunden des Editors mit
    Zeilen, hoechstens 500 ms) - Verteilung in Klassen
  * Fenster mit den meisten Paint-Kosten (Zeitlinie der SUM-Zeilen)
"""
import argparse
import collections
import datetime
import re
import statistics
import sys

LINE_RE = re.compile(
    r'^(\S+ \S+) t=(\d+)(?: pid=(\d+))? (HDR|EVT|SUM) ?(.*)$')
KV_RE = re.compile(r'(\w[\w.]*)=(\S+)')
STAMP_FMT = '%Y-%m-%d %H:%M:%S.%f'
# Zeilen ohne pid: so weit duerfen die Zeitbasen (Uhrzeit - t) einer
# Instanz streuen (Uhr-Aufloesung, Sommerzeit nicht beruecksichtigt).
BASE_TOLERANCE_MS = 2000


def stamp_ms(stamp):
    try:
        dt = datetime.datetime.strptime(stamp, STAMP_FMT)
    except ValueError:
        return None
    return int(dt.timestamp() * 1000)


class Instance(object):
    def __init__(self, key):
        self.key = key
        self.sessions = []     # Liste von Kopfzeilen-Listen
        self.evts = []         # (stamp, dict)
        self.sums = []         # (stamp, dict)


def instance_key(pid, stamp, t, bases):
    """pid, wenn die Zeile eine traegt; sonst 'base:<n>' ueber die
    Zeitbasis (bases: Liste bekannter Basen in ms, wird ergaenzt)."""
    if pid:
        return 'pid=' + pid
    ms = stamp_ms(stamp)
    if ms is None:
        return 'unbekannt'
    base = ms - int(t)
    for i, b in enumerate(bases):
        if abs(b - base) < BASE_TOLERANCE_MS:
            return 'zeitbasis#%d' % (i + 1)
    bases.append(base)
    return 'zeitbasis#%d' % len(bases)


def parse_lines(lines):
    """Liefert die Instanzen in der Reihenfolge ihres ersten Auftretens."""
    inst = collections.OrderedDict()
    bases = []
    for raw in lines:
        m = LINE_RE.match(raw.rstrip('\r\n'))
        if not m:
            continue
        stamp, t, pid, typ, rest = m.groups()
        key = instance_key(pid, stamp, t, bases)
        it = inst.get(key)
        if it is None:
            it = inst[key] = Instance(key)
        if typ == 'HDR':
            if rest.startswith('session=start') or not it.sessions:
                it.sessions.append([])
            it.sessions[-1].append(rest)
            continue
        d = dict(KV_RE.findall(rest))
        if typ == 'EVT':
            it.evts.append((stamp, d))
        else:
            it.sums.append((stamp, d))
    return list(inst.values())


def parse(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return parse_lines(f)


def num(d, k):
    try:
        return int(d.get(k, '0'))
    except ValueError:
        return 0


def fmt_us(us):
    return '%.2f ms' % (us / 1000.0) if us >= 1000 else '%d us' % us


def report(path, top):
    instances = parse(path)
    out = ['Datei: %s' % path,
           'Instanzen (IDE-Prozesse): %d' % len(instances)]
    for it in instances:
        out.append('')
        out.append('#' * 72)
        out.append('# Instanz %s' % it.key)
        out.append('#' * 72)
        out.extend(report_instance(it, top))
    return '\n'.join(out)


def report_instance(it, top):
    sessions, evts, sums = it.sessions, it.evts, it.sums
    out = []
    out.append('Sitzungen: %d, EVT-Zeilen: %d, SUM-Zeilen: %d'
               % (len(sessions), len(evts), len(sums)))
    for i, s in enumerate(sessions, 1):
        out.append('')
        out.append('== Sitzung %d ==' % i)
        out.extend('  ' + h for h in s)

    # Je Art aus den SUM-Zeilen.
    agg = collections.OrderedDict()
    for _, d in sums:
        k = d.get('kind', '?')
        a = agg.setdefault(k, {'n': 0, 'sum': 0, 'max': 0, 'p95': []})
        a['n'] += num(d, 'n')
        a['sum'] += num(d, 'sum')
        a['max'] = max(a['max'], num(d, 'max'))
        a['p95'].append(num(d, 'p95'))
    total = sum(a['sum'] for k, a in agg.items()
                if k not in ('frame', 'paint'))
    out.append('')
    out.append('== Je Ereignisart (aus SUM, alle Fenster) ==')
    out.append('%-14s %8s %10s %10s %10s %10s %12s %6s'
               % ('Art', 'Anzahl', 'Mittel', 'p95 max', 'p95 med', 'Max',
                  'Summe', 'Anteil'))
    for k in sorted(agg, key=lambda x: -agg[x]['sum']):
        a = agg[k]
        mean = a['sum'] // a['n'] if a['n'] else 0
        share = ('%5.1f%%' % (100.0 * a['sum'] / total)
                 if total and k not in ('frame', 'paint') else '    -')
        out.append('%-14s %8d %10s %10s %10s %10s %12s %6s'
                   % (k, a['n'], fmt_us(mean), fmt_us(max(a['p95'])),
                      fmt_us(int(statistics.median(a['p95']))),
                      fmt_us(a['max']), fmt_us(a['sum']), share))
    out.append('  (Anteil: an der Summe aller Plugin-Arten; "paint" ist die '
               'Wanduhr der Malrunde inkl. IDE, "frame" ein Abstand)')

    # Schlimmste Einzelereignisse.
    out.append('')
    out.append('== Schlimmste %d Einzelereignisse (EVT, ueber der Schwelle) =='
               % top)
    worst = sorted(evts, key=lambda e: -num(e[1], 'us'))[:top]
    for stamp, d in worst:
        out.append('  %s  %-13s %10s  file=%s line=%s lines=%s helps=%s '
                   'cache=%s' % (stamp, d.get('kind', '?'),
                                 fmt_us(num(d, 'us')), d.get('file', '-'),
                                 d.get('line', '-'), d.get('lines', '-'),
                                 d.get('helps', '-'), d.get('cache', '-')))
    by_kind = collections.Counter(d.get('kind', '?') for _, d in evts)
    if by_kind:
        out.append('  EVT je Art: ' + ', '.join('%s=%d' % kv
                                                for kv in by_kind.most_common()))

    # Frame-Abstaende.
    out.append('')
    out.append('== Frame-Abstaende (Malrunden mit Zeilen, <= 500 ms) ==')
    fr = [num(d, 'us') for _, d in evts if d.get('kind') == 'frame']
    if 'frame' in agg:
        a = agg['frame']
        out.append('  aus SUM: n=%d mittel=%s p95(max)=%s max=%s'
                   % (a['n'], fmt_us(a['sum'] // max(1, a['n'])),
                      fmt_us(max(a['p95'])), fmt_us(a['max'])))
    if fr:
        bins = [(0, 17), (17, 33), (33, 50), (50, 100), (100, 250), (250, 501)]
        out.append('  Einzelabstaende ueber der Schwelle: %d' % len(fr))
        for lo, hi in bins:
            c = sum(1 for v in fr if lo * 1000 <= v < hi * 1000)
            if c:
                out.append('    %3d-%3d ms: %d' % (lo, hi, c))
    else:
        out.append('  keine Einzelabstaende ueber der Schwelle')

    # Zeitlinie: Fenster mit den hoechsten Paint-Kosten.
    win = collections.defaultdict(dict)
    for stamp, d in sums:
        win[stamp][d.get('kind', '?')] = d
    rows = []
    for stamp, kinds in win.items():
        p = kinds.get('paint')
        if p:
            own = num(kinds.get('paint.own', {}), 'sum')
            rows.append((num(p, 'sum'), stamp, num(p, 'n'), num(p, 'p95'),
                         own, num(kinds.get('bulb.update', {}), 'sum')))
    if rows:
        out.append('')
        out.append('== Fenster mit den hoechsten Paint-Kosten ==')
        out.append('  %-23s %8s %6s %10s %12s %12s' % (
            'Ende des Fensters', 'paint', 'n', 'p95', 'davon eigen',
            'bulb.update'))
        for s_, stamp, n, p95, own, bulb in sorted(rows, reverse=True)[:10]:
            out.append('  %-23s %8s %6d %10s %12s %12s'
                       % (stamp, fmt_us(s_), n, fmt_us(p95), fmt_us(own),
                          fmt_us(bulb)))
    return out


SELFTEST_PID = [
    '2026-12-18 10:00:00.000 t=5 pid=100 HDR session=start plugin=x',
    '2026-12-18 10:00:00.010 t=7 pid=200 HDR session=start plugin=y',
    '2026-12-18 10:00:01.000 t=1005 pid=100 EVT kind=paint us=5000 file=a.pas',
    '2026-12-18 10:00:01.001 t=998 pid=200 EVT kind=bulb.paint us=900 file=b.pas',
    '2026-12-18 10:00:01.002 t=1007 pid=100 HDR session=resume plugin=x',
    '2026-12-18 10:00:05.000 t=5005 pid=100 SUM win=5000 kind=paint n=3 '
    'mean=2 p95=3 max=4 sum=6',
    'kaputte Zeile',
]
SELFTEST_OLD = [
    # Instanz A startete um 09:59:59.000 (Basis), Instanz B um 10:00:30.000.
    '2026-12-18 10:00:00.000 t=1000 HDR session=start plugin=a',
    '2026-12-18 10:00:31.000 t=1000 HDR session=start plugin=b',
    '2026-12-18 10:00:40.003 t=41000 EVT kind=paint us=7 file=a.pas',
    '2026-12-18 10:00:40.010 t=10012 EVT kind=paint us=8 file=b.pas',
]


def selftest():
    fails = []

    def check(cond, msg):
        if not cond:
            fails.append(msg)

    got = parse_lines(SELFTEST_PID)
    check([i.key for i in got] == ['pid=100', 'pid=200'],
          'pid trennt: %r' % [i.key for i in got])
    a, b = got
    check(len(a.sessions) == 1 and len(a.sessions[0]) == 2,
          'resume gehoert zur Sitzung: %r' % a.sessions)
    check(len(a.evts) == 1 and a.evts[0][1]['us'] == '5000', 'EVT pid 100')
    check(len(b.evts) == 1 and b.evts[0][1]['kind'] == 'bulb.paint',
          'EVT pid 200')
    check(len(a.sums) == 1 and not b.sums, 'SUM pid 100')
    old = parse_lines(SELFTEST_OLD)
    check(len(old) == 2, 'alte Zeilen: zwei Zeitbasen, %d' % len(old))
    if len(old) == 2:
        check([e[1]['us'] for e in old[0].evts] == ['7'], 'Basis A')
        check([e[1]['us'] for e in old[1].evts] == ['8'], 'Basis B')
    rep = '\n'.join(report_instance(a, 5))
    check('paint' in rep, 'Bericht je Instanz')
    for f in fails:
        print('FEHLER: ' + f)
    print('selftest: %s' % ('ROT' if fails else 'gruen'))
    return 1 if fails else 0


def main(argv):
    if argv == ['--selftest']:
        return selftest()
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('log')
    ap.add_argument('--top', type=int, default=20)
    args = ap.parse_args(argv)
    print(report(args.log, args.top))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
