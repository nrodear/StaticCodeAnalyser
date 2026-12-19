#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""dpcc-Vertrags-Gate: die SCA-Kopie des Wissensdienst-Vertrags bleibt gleich
der Quelle in dpcc, und kein SCA-Code haelt den Dienst in einem Feld.

WARUM (Konzept_DpccWissensdienst_2026-12-18, Entscheid E2 "V1 Kopie +
Gate", O2-Probe):
  Die Code Completion dpcc bietet anderen IDE-Plugins Wissen an ("welche
  Units deklarieren X") - ueber eine Komponente unter Application und das
  Interface IDpccKnowledge1. Beide Seiten brauchen dieselbe Vertrags-Unit,
  aber KEINE Paketabhaengigkeit. Also liegt der Vertrag zweimal vor: in dpcc
  (Quelle der Wahrheit, dpcc.Knowledge.Contract.pas) und in SCA als Kopie
  unter eigenem Unit-Namen (gleicher Unit-Name in zwei Packages: die IDE
  laedt das zweite nicht). Eine stille Abweichung (andere GUID, andere
  Signatur) liefe zur Laufzeit in fremden Code - darum dieses Gate.

PRUEFUNGEN
  1. Vertragsteil = alles ab der Zeile 'interface' (ohne BOM, Zeilenenden
     als LF). Er muss die Pruefsumme tragen, die im Kopf der Kopie steht
     ('// Vertrag-SHA256: <hex>') - das laeuft immer, auch auf Linux ohne
     dpcc.
  2. Liegt die dpcc-Quelle auf dem Rechner, muss ihr Vertragsteil gleich dem
     der Kopie sein. Fehlt sie: SKIP (kein Rot) - SCA baut und testet ohne
     dpcc. Gesucht wird sie (a) unter $DPCC_ROOT, (b) neben diesem
     Checkout, (c) neben dem Haupt-Checkout eines git-Worktrees.
  3. Kein Feld und keine globale Variable vom Typ IDpccKnowledge<n> in
     StaticCodeAnalyserIDE/*.pas (Konzept 3.4/8: die Komponente zaehlt keine
     Referenzen; ein spaeteres _Release nach dem Entladen von dpcc liefe in
     entladenen Code). Erlaubt sind Parameter und lokale Variablen einer
     Routine.

Aufruf:  python tools/dpcc_contract_gate.py [--selftest]
Exit:    0 gruen (auch mit SKIP), 1 Verstoss, 2 Aufruf-/Lesefehler.
"""
import hashlib
import os
import re
import subprocess
import sys
import tempfile

if hasattr(sys.stdout, 'reconfigure'):
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COPY_REL = os.path.join('StaticCodeAnalyserIDE', 'uDpccKnowledgeContract.pas')
DPCC_REL = os.path.join('Packages', 'dpcc.IDE', 'Source', 'Core', 'Knowledge',
                        'dpcc.Knowledge.Contract.pas')
IDE_DIR_REL = 'StaticCodeAnalyserIDE'
SHA_RE = re.compile(r'^//\s*Vertrag-SHA256:\s*([0-9a-fA-F]{64})\s*$', re.M)
BOM = b'\xef\xbb\xbf'


def contract_part(data):
    """Der Vertragsteil (ab der Zeile 'interface') als LF-Bytes; None ohne."""
    if data.startswith(BOM):
        data = data[3:]
    lines = data.replace(b'\r\n', b'\n').split(b'\n')
    for i, line in enumerate(lines):
        if line.strip() == b'interface':
            return b'\n'.join(lines[i:])
    return None


def head_sha(data):
    text = data.decode('utf-8', errors='replace')
    m = SHA_RE.search(text.split('\ninterface', 1)[0])
    return m.group(1).lower() if m else None


def dpcc_candidates(repo):
    out = []
    env = os.environ.get('DPCC_ROOT')
    if env:
        out.append(os.path.join(env, DPCC_REL))
    parent = os.path.dirname(repo)
    out.append(os.path.join(parent, 'DelphiCodeCompletion', DPCC_REL))
    try:
        common = subprocess.run(['git', '-C', repo, 'rev-parse', '--git-common-dir'],
                                capture_output=True, text=True, timeout=20)
        if common.returncode == 0 and common.stdout.strip():
            cd = common.stdout.strip()
            if not os.path.isabs(cd):
                cd = os.path.join(repo, cd)
            main = os.path.dirname(os.path.abspath(cd))
            out.append(os.path.join(os.path.dirname(main), 'DelphiCodeCompletion', DPCC_REL))
    except (OSError, subprocess.SubprocessError):
        pass
    seen, res = set(), []
    for p in out:
        k = os.path.normcase(os.path.abspath(p))
        if k not in seen:
            seen.add(k)
            res.append(p)
    return res


ROUTINE_RE = re.compile(r'^\s*(class\s+)?(procedure|function|constructor|destructor)\b', re.I)
DECL_RE = re.compile(r'\b([A-Za-z_]\w*)\s*:\s*IDpccKnowledge\d+\b')
TYPE_DECL_RE = re.compile(r'=\s*(packed\s+)?(class|record|object|interface)\b', re.I)


def strip_comments(text):
    text = re.sub(r'\{[^}]*\}', lambda m: '\n' * m.group(0).count('\n'), text, flags=re.S)
    text = re.sub(r'\(\*.*?\*\)', lambda m: '\n' * m.group(0).count('\n'), text, flags=re.S)
    text = re.sub(r"'[^'\n]*'", "''", text)
    return re.sub(r'//[^\n]*', '', text)


def field_violations(path):
    """Zeilen mit IDpccKnowledge<n> als Feld oder globale Variable.

    Zustand je Zeile: in_type (Tiefe in einer class/record/object-
    Deklaration - dort ist jede Deklaration ein Feld) und in_routine (Kopf
    oder Deklarationsteil einer Routine bis zu ihrem 'begin' - dort ist sie
    lokal). Eine Deklaration in Klammern ist ein Parameter.
    """
    with open(path, 'rb') as f:
        raw = f.read()
    if raw.startswith(BOM):
        raw = raw[3:]
    lines = strip_comments(raw.decode('utf-8', errors='replace')).split('\n')
    bad = []
    in_type = 0
    in_routine = False
    paren = 0
    for no, line in enumerate(lines, 1):
        s = line.strip()
        low = s.lower()
        m_type = TYPE_DECL_RE.search(s)
        if m_type and not re.search(r'=\s*class\s+of\b', low) and not low.endswith(';'):
            in_type += 1
        elif m_type and low.endswith(');') is False and re.search(r'\b(class|record)\s*\(.*\)\s*$', low):
            in_type += 1
        if in_type == 0 and ROUTINE_RE.match(line):
            in_routine = True
        word = re.match(r'^([a-z]+)\b', low)
        word = word.group(1) if word else ''
        if word in ('begin', 'asm'):
            in_routine = False
        elif word in ('implementation', 'initialization', 'finalization', 'type') \
                and not line[:1].isspace():
            in_routine = False
        for m in DECL_RE.finditer(line):
            before = line[:m.start()]
            if paren + before.count('(') - before.count(')') > 0:
                continue          # Parameter
            if in_type > 0 or not in_routine:
                bad.append((no, s))
        paren = max(0, paren + line.count('(') - line.count(')'))
        if in_type > 0 and re.match(r'^end\s*;', low):
            in_type -= 1
    return bad


def run(repo, verbose=True):
    def say(msg):
        if verbose:
            print(msg)
    copy = os.path.join(repo, COPY_REL)
    if not os.path.isfile(copy):
        say('FEHLER: SCA-Kopie fehlt: %s' % copy)
        return 1
    with open(copy, 'rb') as f:
        cdata = f.read()
    cpart = contract_part(cdata)
    if cpart is None:
        say('FEHLER: keine Zeile "interface" in %s' % COPY_REL)
        return 1
    rc = 0
    want = head_sha(cdata)
    have = hashlib.sha256(cpart).hexdigest()
    if want is None:
        say('ROT: Kopf von %s nennt keine "// Vertrag-SHA256: <hex>"' % COPY_REL)
        rc = 1
    elif want != have:
        say('ROT: Vertragsteil von %s passt nicht zur Pruefsumme im Kopf\n'
            '  Kopf %s\n  ist  %s\n  Der Teil ab "interface" ist eine Kopie aus dpcc und wird nicht '
            'von Hand geaendert.' % (COPY_REL, want, have))
        rc = 1
    else:
        say('ok   Pruefsumme des Vertragsteils (%s...)' % have[:12])
    src = next((p for p in dpcc_candidates(repo) if os.path.isfile(p)), None)
    if src is None:
        say('SKIP Vergleich mit dpcc: Quelle nicht auf diesem Rechner (%s)' % DPCC_REL)
    else:
        with open(src, 'rb') as f:
            spart = contract_part(f.read())
        if spart != cpart:
            say('ROT: Vertragsteil weicht von der dpcc-Quelle ab:\n  %s\n  Kopie neu aus dpcc '
                'uebernehmen (nur die Kopfzeilen bleiben SCA-eigen) und die Pruefsumme im Kopf '
                'nachziehen.' % src)
            rc = 1
        else:
            say('ok   gleich der dpcc-Quelle %s' % src)
    ide = os.path.join(repo, IDE_DIR_REL)
    bad_total = 0
    if os.path.isdir(ide):
        for name in sorted(os.listdir(ide)):
            if not name.lower().endswith('.pas') or name == os.path.basename(COPY_REL):
                continue
            for no, s in field_violations(os.path.join(ide, name)):
                say('ROT: %s:%d haelt IDpccKnowledge in einem Feld/global: %s' % (name, no, s))
                bad_total += 1
    if bad_total:
        rc = 1
    else:
        say('ok   kein Feld/keine globale Variable vom Typ IDpccKnowledge*')
    return rc


def selftest():
    good_src = ('unit dpcc.Knowledge.Contract;\r\n\r\n// Quelle\r\n\r\ninterface\r\n\r\n'
                'type\r\n  IDpccKnowledge1 = interface\r\n    [\'{DA1D5481-C0F5-4ACB-AF0C-8D80D154BBA2}\']\r\n'
                '  end;\r\n\r\nimplementation\r\n\r\nend.\r\n').encode('utf-8')
    part = contract_part(good_src)
    sha = hashlib.sha256(part).hexdigest()

    def copy_of(body, sha_line=True):
        head = 'unit uDpccKnowledgeContract;\r\n\r\n// Kopie\r\n'
        if sha_line:
            head += '// Vertrag-SHA256: %s\r\n' % sha
        b = body.decode('utf-8')
        return BOM + (head + '\r\n' + b[b.index('interface'):]).encode('utf-8')

    adapter_ok = ('unit uIDEDpccKnowledge;\ninterface\nimplementation\n'
                  'function FindService(out AService: IDpccKnowledge1): Boolean;\n'
                  'var\n  C : TComponent;\nbegin\nend;\n'
                  'procedure Query;\nvar\n  S : IDpccKnowledge1;\nbegin\nend;\nend.\n')
    adapter_field = ('unit uX;\ninterface\ntype\n  TFoo = class\n  private\n'
                     '    FService : IDpccKnowledge1;\n  end;\nimplementation\nend.\n')
    adapter_global = ('unit uY;\ninterface\nimplementation\nvar\n'
                      '  GService : IDpccKnowledge1;\nend.\n')
    cases = [
        ('gleich, mit dpcc', copy_of(good_src), good_src, adapter_ok, 0),
        ('ohne dpcc: SKIP', copy_of(good_src), None, adapter_ok, 0),
        ('GUID geaendert', copy_of(good_src.replace(b'DA1D5481', b'DA1D5482')), good_src,
         adapter_ok, 1),
        ('Pruefsumme fehlt', copy_of(good_src, sha_line=False), None, adapter_ok, 1),
        ('Feld in Klasse', copy_of(good_src), good_src, adapter_field, 1),
        ('globale Variable', copy_of(good_src), good_src, adapter_global, 1),
    ]
    old_env = os.environ.get('DPCC_ROOT')
    failed = 0
    try:
        for name, cdata, sdata, adapter, want in cases:
            with tempfile.TemporaryDirectory() as tmp:
                repo = os.path.join(tmp, 'sca')
                os.makedirs(os.path.join(repo, IDE_DIR_REL))
                with open(os.path.join(repo, COPY_REL), 'wb') as f:
                    f.write(cdata)
                with open(os.path.join(repo, IDE_DIR_REL, 'uAdapter.pas'), 'w', encoding='utf-8') as f:
                    f.write(adapter)
                dpcc_root = os.path.join(tmp, 'dpcc')
                if sdata is not None:
                    p = os.path.join(dpcc_root, DPCC_REL)
                    os.makedirs(os.path.dirname(p))
                    with open(p, 'wb') as f:
                        f.write(sdata)
                os.environ['DPCC_ROOT'] = dpcc_root
                got = run(repo, verbose=False)
                ok = got == want
                print('%s  %s (erwartet %d, bekam %d)' % ('ok  ' if ok else 'ROT ', name, want, got))
                failed += 0 if ok else 1
    finally:
        if old_env is None:
            os.environ.pop('DPCC_ROOT', None)
        else:
            os.environ['DPCC_ROOT'] = old_env
    print('Selbsttest: %s' % ('gruen' if not failed else '%d rot' % failed))
    return 1 if failed else 0


def main(argv):
    if len(argv) > 1 and argv[1] in ('-h', '--help'):
        print(__doc__)
        return 0
    if len(argv) > 1 and argv[1] == '--selftest':
        return selftest()
    if len(argv) > 1:
        print('Unbekanntes Argument: %s' % argv[1])
        return 2
    return run(REPO)


if __name__ == '__main__':
    sys.exit(main(sys.argv))
