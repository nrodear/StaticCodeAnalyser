#!/usr/bin/env python3
"""Auswertung des Laufzeit-Logs editor-perf.log (IDE-Plugin, [Diagnostics]
EditorPerfLog=1, s. SCA.SharedUI/sources/uEditorPerfLog.pas).

Aufruf:
    python tools/editor_perf_report.py <editor-perf.log> [--top 20]

Ausgabe:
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
import re
import statistics
import sys

LINE_RE = re.compile(r'^(\S+ \S+) t=(\d+) (HDR|EVT|SUM) ?(.*)$')
KV_RE = re.compile(r'(\w[\w.]*)=(\S+)')


def parse(path):
    sessions = []          # Liste von Kopfzeilen-Listen
    evts = []              # (stamp, dict)
    sums = []              # (stamp, dict)
    with open(path, encoding='utf-8', errors='replace') as f:
        for raw in f:
            m = LINE_RE.match(raw.rstrip('\r\n'))
            if not m:
                continue
            stamp, _, typ, rest = m.groups()
            if typ == 'HDR':
                if rest.startswith('session=start'):
                    sessions.append([])
                if not sessions:
                    sessions.append([])
                sessions[-1].append(rest)
                continue
            d = dict(KV_RE.findall(rest))
            if typ == 'EVT':
                evts.append((stamp, d))
            else:
                sums.append((stamp, d))
    return sessions, evts, sums


def num(d, k):
    try:
        return int(d.get(k, '0'))
    except ValueError:
        return 0


def fmt_us(us):
    return '%.2f ms' % (us / 1000.0) if us >= 1000 else '%d us' % us


def report(path, top):
    sessions, evts, sums = parse(path)
    out = []
    out.append('Datei: %s' % path)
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
    return '\n'.join(out)


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('log')
    ap.add_argument('--top', type=int, default=20)
    args = ap.parse_args(argv)
    print(report(args.log, args.top))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
