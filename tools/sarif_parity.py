"""SARIF-Paritaet: liefern zwei Laeufe dieselben Funde?

Stufe 5 von Konzept_DockerCLI ("Linux = Windows"): Beim Release scannt die
Win64-Exe und das Linux-Image denselben Fixture-Ordner; dieses Skript
vergleicht die beiden SARIF-Dateien. Verglichen werden die FUNDE als Menge
(mit Vielfachheit), nicht die Datei:

  * ruleId, level, message.text (Zeilenenden normalisiert, Rand-Leerraum weg)
  * Ort: artifactLocation.uri (Pfadtrenner '/', file:///-Praefix und das
    jeweilige --base-dir entfernt, Laufwerksbuchstabe klein), region
    startLine/startColumn/endLine/endColumn
  * partialFingerprints und fingerprints (abschaltbar: --ignore-fingerprints)

--fold-path-case (Linux-Paritaet 2026-12-17): die Pfade gross/klein-
unabhaengig vergleichen. Windows meldet eine Formdatei unter dem aus der
Unit GEBILDETEN Namen (ABOUT.PAS -> 'ABOUT.dfm', TFile.Exists faltet), Linux
unter dem Namen auf der Platte ('ABOUT.DFM'). Mit dem Schalter faellt dann
auch primaryLocationLineHash weg - er hasht den Pfad; contextHash bleibt.

Ignoriert werden run-Metadaten: tool.driver.version/semanticVersion,
invocations, Zeitstempel, run.properties, originalUriBaseIds, artifacts,
die Regel-Tabelle (tool.driver.rules) - die gehoeren zur Plattform, nicht
zu den Funden.

Aufruf:
  python tools/sarif_parity.py A.sarif B.sarif [--base-dir-a DIR]
         [--base-dir-b DIR] [--ignore-fingerprints] [--fold-path-case]
         [--max-diff N]
  python tools/sarif_parity.py --selftest

Exit-Codes: 0 gleich, 1 Funde weichen ab, 2 Aufruf-/Lesefehler.
"""
import argparse
import collections
import json
import os
import sys
import tempfile


def _norm_text(s):
    if s is None:
        return ''
    return str(s).replace('\r\n', '\n').replace('\r', '\n').strip()


def _norm_base(base):
    if not base:
        return ''
    b = base.replace('\\', '/').rstrip('/')
    if len(b) >= 2 and b[1] == ':':
        b = b[0].lower() + b[1:]
    return b + '/'


def norm_uri(uri, base=''):
    """Pfad eines Fundorts plattformneutral: '/', ohne file:///, ohne base."""
    u = (uri or '').replace('\\', '/')
    for prefix in ('file:///', 'file://'):
        if u.lower().startswith(prefix):
            u = u[len(prefix):]
            break
    u = u.replace('%20', ' ')
    if len(u) >= 2 and u[1] == ':':
        u = u[0].lower() + u[1:]
    b = _norm_base(base)
    if b:
        if u.lower().startswith(b.lower()):
            u = u[len(b):]
        elif ('/' + u).lower().startswith(b.lower()):
            # base "/src/" gegen uri "src/..." (ohne fuehrenden Schraegstrich)
            u = ('/' + u)[len(b):]
    while u.startswith('./'):
        u = u[2:]
    return u


# Fingerprints, die den Pfad hashen (uExportSARIF.FingerprintHash).
PATH_FINGERPRINTS = ('primaryLocationLineHash',)


def _fp(d, fold_case=False):
    if not isinstance(d, dict):
        return ()
    return tuple(sorted((str(k), _norm_text(v)) for k, v in d.items()
                        if not (fold_case and k in PATH_FINGERPRINTS)))


def result_key(r, base='', ignore_fp=False, fold_case=False):
    loc = {}
    locs = r.get('locations') or []
    if locs:
        loc = locs[0].get('physicalLocation') or {}
    art = (loc.get('artifactLocation') or {}).get('uri', '')
    reg = loc.get('region') or {}
    uri = norm_uri(art, base)
    if fold_case:
        uri = uri.lower()
    key = (
        _norm_text(r.get('ruleId')),
        _norm_text(r.get('level', 'warning')),
        _norm_text((r.get('message') or {}).get('text')),
        uri,
        reg.get('startLine'), reg.get('startColumn'),
        reg.get('endLine'), reg.get('endColumn'),
    )
    if not ignore_fp:
        key += (_fp(r.get('partialFingerprints'), fold_case),
                _fp(r.get('fingerprints'), fold_case))
    return key


def findings(doc, base='', ignore_fp=False, fold_case=False):
    c = collections.Counter()
    for run in doc.get('runs') or []:
        for r in run.get('results') or []:
            c[result_key(r, base, ignore_fp, fold_case)] += 1
    return c


def load(path):
    with open(path, encoding='utf-8-sig') as f:
        return json.load(f)


def compare(doc_a, doc_b, base_a='', base_b='', ignore_fp=False,
            max_diff=20, out=sys.stdout, fold_case=False):
    a = findings(doc_a, base_a, ignore_fp, fold_case)
    b = findings(doc_b, base_b, ignore_fp, fold_case)
    only_a = a - b
    only_b = b - a
    if not only_a and not only_b:
        print('PARITAET GRUEN: %d Funde gleich' % sum(a.values()), file=out)
        return 0
    print('PARITAET ROT: %d Funde nur in A, %d nur in B (A %d, B %d)'
          % (sum(only_a.values()), sum(only_b.values()),
             sum(a.values()), sum(b.values())), file=out)
    for label, side in (('nur A', only_a), ('nur B', only_b)):
        for i, (k, n) in enumerate(sorted(side.items(), key=lambda kv: str(kv[0]))):
            if i >= max_diff:
                print('  %s: ... %d weitere' % (label, len(side) - max_diff), file=out)
                break
            print('  %s x%d: %s %s %s:%s:%s %s' % (label, n, k[0], k[1], k[3],
                                                k[4], k[5], k[2][:120]), file=out)
    return 1


# ------------------------------------------------------------------ selftest

def _doc(results, name='StaticCodeAnalyser', version='0.9.20', inv=None):
    run = {'tool': {'driver': {'name': name, 'version': version,
                               'rules': [{'id': 'SCA001'}]}},
           'results': results}
    if inv is not None:
        run['invocations'] = inv
    return {'version': '2.1.0', 'runs': [run]}


def _res(rule='SCA001', level='error', msg='Leak of X', uri='src/a.pas',
         line=10, col=3, fp=None):
    r = {'ruleId': rule, 'level': level, 'message': {'text': msg},
         'locations': [{'physicalLocation': {
             'artifactLocation': {'uri': uri},
             'region': {'startLine': line, 'startColumn': col}}}]}
    if fp is not None:
        r['partialFingerprints'] = fp
    return r


def selftest():
    sink = open(os.devnull, 'w')
    cases = []

    def case(name, expect, a, b, **kw):
        rc = compare(a, b, out=sink, **kw)
        cases.append((name, rc == expect, rc, expect))

    base = [_res(), _res('SCA002', 'warning', 'Unused', 'src/b.pas', 4, 1)]
    case('identisch', 0, _doc(base), _doc(base))
    case('Pfadtrenner \\ gegen /', 0,
         _doc([_res(uri='src\\a.pas')]), _doc([_res(uri='src/a.pas')]))
    case('Zeilenenden in der Meldung', 0,
         _doc([_res(msg='a\r\nb')]), _doc([_res(msg='a\nb ')]))
    case('andere Zeile', 1, _doc([_res(line=10)]), _doc([_res(line=11)]))
    case('zusaetzlicher Fund', 1, _doc(base), _doc(base + [_res(line=99)]))
    case('Vielfachheit zaehlt', 1, _doc([_res(), _res()]), _doc([_res()]))
    case('Reihenfolge egal', 0, _doc(base), _doc(list(reversed(base))))
    case('Werkzeugversion egal', 0, _doc(base, version='0.9.20'),
         _doc(base, version='0.9.20-linux'))
    case('invocations egal', 0,
         _doc(base, inv=[{'startTimeUtc': '2026-01-01T00:00:00Z'}]),
         _doc(base, inv=[{'startTimeUtc': '2026-02-02T00:00:00Z'}]))
    case('absolute URIs mit base-dir', 0,
         _doc([_res(uri='file:///D:/a/repo/src/a.pas')]),
         _doc([_res(uri='file:///src/src/a.pas')]),
         base_a='D:\\a\\repo', base_b='/src')
    case('Fingerprint weicht ab', 1, _doc([_res(fp={'contextHash/v1': 'aa'})]),
         _doc([_res(fp={'contextHash/v1': 'bb'})]))
    case('Fingerprint ignoriert', 0, _doc([_res(fp={'contextHash/v1': 'aa'})]),
         _doc([_res(fp={'contextHash/v1': 'bb'})]), ignore_fp=True)
    case('anderer Schweregrad', 1, _doc([_res(level='error')]),
         _doc([_res(level='warning')]))
    case('leere Laeufe gleich', 0, _doc([]), _doc([]))
    # --fold-path-case: Windows 'ABOUT.dfm' (gebildet) gegen Linux 'ABOUT.DFM'
    win = _res(uri='ex/ABOUT.dfm', fp={'primaryLocationLineHash': 'p1',
                                       'contextHash/v1': 'c1'})
    lin = _res(uri='ex/ABOUT.DFM', fp={'primaryLocationLineHash': 'p2',
                                       'contextHash/v1': 'c1'})
    case('Pfad-Schreibweise zaehlt ohne Schalter', 1, _doc([win]), _doc([lin]))
    case('Pfad-Schreibweise gefaltet', 0, _doc([win]), _doc([lin]),
         fold_case=True)
    case('gefaltet: contextHash zaehlt weiter', 1, _doc([win]),
         _doc([_res(uri='ex/ABOUT.DFM', fp={'primaryLocationLineHash': 'p2',
                                            'contextHash/v1': 'c2'})]),
         fold_case=True)

    # Dateiweg: load() mit BOM
    d = tempfile.mkdtemp(prefix='sarif_parity_')
    pa = os.path.join(d, 'a.sarif')
    with open(pa, 'w', encoding='utf-8-sig') as f:
        json.dump(_doc(base), f)
    cases.append(('load mit BOM', findings(load(pa)) == findings(_doc(base)), None, None))

    bad = [c for c in cases if not c[1]]
    for name, ok, rc, expect in cases:
        print('%s %s%s' % ('ok  ' if ok else 'FAIL', name,
                           '' if ok or rc is None else ' (rc %s, erwartet %s)' % (rc, expect)))
    print('SELFTEST %s: %d/%d' % ('GRUEN' if not bad else 'ROT',
                                  len(cases) - len(bad), len(cases)))
    return 0 if not bad else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument('a', nargs='?')
    ap.add_argument('b', nargs='?')
    ap.add_argument('--base-dir-a', default='')
    ap.add_argument('--base-dir-b', default='')
    ap.add_argument('--ignore-fingerprints', action='store_true')
    ap.add_argument('--fold-path-case', action='store_true')
    ap.add_argument('--max-diff', type=int, default=20)
    ap.add_argument('--selftest', action='store_true')
    args = ap.parse_args(argv)
    if args.selftest:
        return selftest()
    if not args.a or not args.b:
        ap.print_usage(sys.stderr)
        return 2
    try:
        doc_a, doc_b = load(args.a), load(args.b)
    except (OSError, ValueError) as e:
        print('FEHLER: %s' % e, file=sys.stderr)
        return 2
    return compare(doc_a, doc_b, args.base_dir_a, args.base_dir_b,
                   args.ignore_fingerprints, args.max_diff,
                   fold_case=args.fold_path_case)


if __name__ == '__main__':
    sys.exit(main())
