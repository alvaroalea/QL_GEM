"""
gemcsrc.py - index of the C sources of GEM/3 (AES, Desktop; Caldera, GPL)

Functions (K&R style of Digital Research):

        WORD
    fun_alert(defbut, stnum, pwtemp)
        WORD            defbut;
        ...
    {

and globals (`GLOBAL WORD gl_wa[] = ...`), so that tools/prgannot.py can put
the C name, the C declaration and the comment of the source in front of the
code. getkit.py --gemsrc downloads the sources to kit/gem3src.
"""
import os
import re

SRC_DIRS = {
    'aes': ['AES/DISK2OF2', 'AES/DISK1OF2'],
    'desktop': ['DESKTOP/DISK1OF3'],
}

FUNC_RE = re.compile(r'^([A-Za-z_]\w*)\s*\(([^()]*)\)\s*$')
DECL_RE = re.compile(r'^\s*(?:GLOBAL|EXTERN|STATIC|static|extern)?\s*'
                     r'((?:unsigned\s+)?[A-Za-z_]\w*(?:\s+\*?)?)\s*'
                     r'(\*?\s*[A-Za-z_]\w*(?:\[[^\]]*\])*)\s*(?:=.*)?;')


class Func:
    def __init__(self, name, file, line, ret, params, decl, doc, body=()):
        self.name = name
        self.file = file
        self.line = line
        self.ret = ret
        self.params = params          # [(name, type)] in the order of the call
        self.decl = decl              # text of the declarations
        self.doc = doc                # comment before the function
        self.body = list(body)        # first lines of the body (the locals)


class Index:
    def __init__(self, root, kind):
        self.funcs = {}               # name -> Func
        self.asm = {}                 # name -> (file, line, comment lines) of the 8086 assembly
        self.globs = {}               # name -> (file, line, declaration text)
        self.files = []
        for d in SRC_DIRS[kind]:
            path = os.path.join(root, 'GEM', 'MRS', 'GEM3X', d)
            if not os.path.isdir(path):
                continue
            for f in sorted(os.listdir(path)):
                if f.upper().endswith('.C'):
                    self.files.append(f.upper())
                    self.scan(os.path.join(path, f), f.upper())
                elif f.upper().endswith('.A86'):
                    self.scan_asm(os.path.join(path, f), f.upper())

    def scan(self, path, fname):
        lines = open(path, encoding='latin1').read().replace('\r', '').split('\n')
        i = 0
        n = len(lines)
        while i < n:
            ln = lines[i]
            m = FUNC_RE.match(ln)
            if not m and re.match(r'^[A-Za-z_]\w*\s*\([^()]*,\s*$', ln):
                # the head goes on in the next line
                k = i + 1
                joined = ln
                while k < n and ')' not in lines[k] and k - i < 4:
                    joined += ' ' + lines[k].strip()
                    k += 1
                if k < n and ')' in lines[k]:
                    joined += ' ' + lines[k].strip()
                    m = FUNC_RE.match(joined)
                    if m:
                        i = k
            if m and i > 0 and m.group(1) not in ('if', 'while', 'for', 'switch', 'return', 'sizeof'):
                # a function head: the line before is the return type
                j = i + 1
                decls = []
                while j < n and not lines[j].startswith('{'):
                    decls.append(lines[j])
                    j += 1
                    if j - i > 40:
                        break
                if j < n and lines[j].startswith('{'):
                    ret = lines[i - 1].strip() if i > 0 else ''
                    names = [x.strip() for x in m.group(2).split(',') if x.strip()]
                    types = {}
                    for d in decls:
                        dd = d.split('/*')[0].strip().rstrip(';').replace('\t', ' ')
                        mt = re.match(r'^((?:unsigned\s+)?[A-Za-z_]\w*)\s+(.+)$', dd)
                        if not mt:
                            continue
                        for part in mt.group(2).split(','):
                            mp = re.match(r'^\s*(\*?)\s*(\w+)((?:\[[^\]]*\])*)\s*$', part)
                            if mp:
                                types[mp.group(2)] = (mt.group(1) + (' *' if mp.group(1) else '')
                                                      + mp.group(3))
                    # the comment right before the return type
                    k = i - 2
                    doc = []
                    if k >= 0 and lines[k].strip().endswith('*/'):
                        while k >= 0:
                            doc.append(lines[k])
                            if lines[k].strip().startswith('/*'):
                                break
                            k -= 1
                        doc.reverse()
                    self.funcs.setdefault(m.group(1), Func(
                        m.group(1), fname, i + 1, ret,
                        [(x, types.get(x, 'WORD')) for x in names],
                        '\n'.join(decls), doc, lines[j:j + 40]))
                i = j
                continue
            mg = re.match(r'^(GLOBAL|static|STATIC)\s+(.*?)\s*;?\s*$', ln)
            if mg:
                txt = mg.group(2)
                nm = re.search(r'(\w+)\s*(\[[^\]]*\])*\s*(=|;|$)', txt)
                if nm and nm.group(1) not in self.globs:
                    self.globs[nm.group(1)] = (fname, i + 1, ln.strip())
            i += 1

    def scan_asm(self, path, fname):
        """labels of the 8086 sources with the comment block before them"""
        lines = open(path, encoding='latin1').read().replace('\r', '').split('\n')
        for i, ln in enumerate(lines):
            m = re.match(r'^([A-Za-z_]\w*)\s*:', ln)
            if not m:
                m = re.match(r'^([A-Za-z_]\w*)\s+proc\b', ln, re.I)
            if not m:
                continue
            k = i - 1
            doc = []
            while k >= 0 and (lines[k].startswith(';') or not lines[k].strip()):
                if lines[k].startswith(';'):
                    t = lines[k][1:].strip().lstrip('/*').rstrip('*/').strip()
                    doc.append(t)
                elif doc:
                    break
                k -= 1
            doc.reverse()
            doc = [d for d in doc]
            while doc and not doc[0]:
                doc.pop(0)
            while doc and not doc[-1]:
                doc.pop()
            if doc and m.group(1) not in self.asm:
                self.asm[m.group(1)] = (fname, i + 1, doc)

    def lookup_asm(self, sym):
        base = sym[1:] if sym.startswith('_') else sym
        if base in self.asm:
            return self.asm[base]
        c = [v for k, v in self.asm.items() if k.startswith(base) and len(base) >= 7]
        return c[0] if len(c) == 1 else None

    def lookup(self, sym):
        """symbol name of the program (name cut at 8 characters, with the
        leading underscore) -> Func or None. Unique prefixes only."""
        base = sym[1:] if sym.startswith('_') else sym
        f = self.funcs.get(base)
        if f:
            return f
        c = [v for k, v in self.funcs.items() if k.startswith(base) and len(base) >= 7]
        return c[0] if len(c) == 1 else None
