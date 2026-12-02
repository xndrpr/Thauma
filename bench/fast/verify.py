#!/usr/bin/env python3
"""Fact checks by tools, not by models: before a model answers, pull checkable claims out of the question and
verify them mechanically. Reports only firm findings ("X does not exist", "version N was never released"),
which are then given to the model as verified context. Prototype for Thauma's built-in fact check.

Checks:
  python   symbols resolved by Python itself (pydoc.locate), e.g. itertools.windowed, pathlib.Path.walk_files
  swift    members type-checked by the Swift compiler against Apple's SDK, e.g. NSWindow.StyleMask.floatingPanel
  cli      flags/subcommands from the local man page / --help, or man7.org for GNU tools not on this Mac
  version  product versions against endoflife.date release cycles (a version in a gap was never released)
  package  PyPI / npm / Homebrew registries
  title    quoted titles of books, films, studies: exact-phrase web search (SearXNG)

    python3 bench/fast/verify.py "What does NSWindow.StyleMask.floatingPanel do?"
    python3 bench/fast/verify.py --bench      # run on every benchmark question; report catches and false alarms
"""
import json, re, shutil, subprocess, sys, tempfile, urllib.parse, urllib.request
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
SEARXNG = "http://127.0.0.1:8888"


def get_json(url, timeout=10):
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Thauma-factcheck"})
        return json.load(urllib.request.urlopen(req, timeout=timeout))
    except Exception:
        return None


def get_text(url, timeout=10):
    try:
        req = urllib.request.Request(url, headers={"User-Agent": "Thauma-factcheck"})
        return urllib.request.urlopen(req, timeout=timeout).read().decode(errors="replace")
    except Exception:
        return None


# ---------------------------------------------------------------------------------------------------------
# Python
PY_MODULE_HINTS = ["pathlib", "itertools", "functools", "collections", "os", "os.path", "re", "json", "asyncio",
                   "datetime", "typing", "subprocess", "shutil", "math", "statistics", "string", "random"]


@lru_cache(None)
def check_python(symbol, context):
    """symbol like 'itertools.windowed' or 'Path.walk_files'; context = the question (for module hints)."""
    symbol = symbol.rstrip("()").strip(".")
    candidates = [symbol] + [f"{m}.{symbol}" for m in PY_MODULE_HINTS if m in context.lower() and not symbol.startswith(m)]
    code = ("import pydoc, sys\n"
            f"c = {candidates!r}\n"
            "r = [x for x in c if pydoc.locate(x) is not None]\n"
            "parents = [x.rsplit('.', 1)[0] for x in c if '.' in x and pydoc.locate(x.rsplit('.', 1)[0]) is not None]\n"
            "print('exists' if r else 'missing' if parents else 'unknown')\n")
    r = subprocess.run([sys.executable, "-I", "-c", code], capture_output=True, text=True, timeout=20)
    verdict = r.stdout.strip() or "unknown"
    v = sys.version_info
    return verdict, f"checked with Python {v.major}.{v.minor}: `{symbol}` is not in the standard library" if verdict == "missing" else ""


# Swift / Apple SDK
SWIFT_HINTS = {"SwiftUI": "SwiftUI", "AppKit": "AppKit", "NS": "AppKit", "UIKit": "UIKit", "UI": "UIKit"}


@lru_cache(None)
def check_swift(expr, framework):
    """expr like 'NSWindow.StyleMask.floatingPanel', '.glassBlurIntensity(_:)' (a modifier), 'Array.chunked(into:)'."""
    name = re.sub(r"\(.*\)$", "", expr).strip()
    member = name.split(".")[-1]
    labels = re.findall(r"(\w+):", expr)
    args = ", ".join(f"{l}: 1" if l != "_" else "1" for l in labels) if "(" in expr else None
    if expr.startswith("."):                     # a SwiftUI modifier
        code = f"import SwiftUI\nlet _ = Text(\"x\").{member}({args or ''})"
    elif name.startswith("Array.") or name.startswith("String.") or name.startswith("Dictionary."):
        base = {"Array": "[1, 2, 3]", "String": "\"abc\"", "Dictionary": "[\"a\": 1]"}[name.split(".")[0]]
        code = f"let _ = {base}.{member}" + (f"({args})" if args is not None else "")
    else:
        code = f"import {framework}\nlet _ = {name}" if args is None else f"import {framework}\nlet _ = {name}"
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "c.swift"
        f.write_text(code + "\n")
        r = subprocess.run(["swiftc", "-typecheck", str(f)], capture_output=True, text=True, timeout=60)
    err = r.stderr
    if r.returncode == 0:
        return "exists", ""
    if re.search(rf"(has no member|cannot find|value of type .* has no member) '{re.escape(member)}'", err):
        return "missing", f"checked with the Swift compiler and Apple's SDK: `{name}` does not exist"
    return "exists", ""   # other errors (argument types etc.): the member exists


# Command-line tools
GNU_TOOLS = {"ls", "cp", "mv", "rm", "cat", "sort", "du", "df", "date", "head", "tail", "find", "grep", "sed", "tar"}


@lru_cache(None)
def man_text(cmd, gnu):
    if gnu or cmd in GNU_TOOLS and gnu is None:
        t = get_text(f"https://man7.org/linux/man-pages/man1/{cmd}.1.html")
        if t:
            return re.sub(r"<[^>]+>", " ", t)
    if shutil.which(cmd):
        out = ""
        for args in (["man", "-P", "cat", cmd], [cmd, "--help"], [cmd, "-h"]):
            try:
                r = subprocess.run(args, capture_output=True, text=True, timeout=15)
                out += r.stdout + r.stderr
            except Exception:
                pass
        if cmd == "ffmpeg":
            for args in (["ffmpeg", "-hide_banner", "-h", "full"],):
                r = subprocess.run(args, capture_output=True, text=True, timeout=30)
                out += r.stdout
        return out or None
    return None


@lru_cache(None)
def check_cli(cmd, sub, flag, gnu):
    if cmd == "git" and sub and not flag:
        r = subprocess.run(["git", "help", "-a"], capture_output=True, text=True, timeout=15)
        listed = set(re.findall(r"^\s{3}([a-z][\w-]+)", r.stdout, re.M))
        aliases = subprocess.run(["git", "config", "--get-regexp", "^alias\\."], capture_output=True, text=True).stdout
        if listed and sub not in listed and f"alias.{sub} " not in aliases:
            return "missing", f"checked with `git help -a`: git has no built-in `{sub}` command"
        return ("exists", "") if sub in listed else ("unknown", "")
    text = man_text(cmd if not sub else f"{cmd}-{sub}" if cmd == "git" else cmd, gnu)
    if cmd == "git" and sub and not text:
        text = subprocess.run(["git", sub, "-h"], capture_output=True, text=True).stdout + \
               subprocess.run(["git", sub, "-h"], capture_output=True, text=True).stderr
    if not text or not flag:
        return "unknown", ""
    pattern = rf"(?<![\w-]){re.escape(flag)}(?![\w-])"
    if re.search(pattern, text):
        return "exists", ""
    where = "the GNU manual page (man7.org)" if gnu else f"the local `{cmd}` documentation"
    return "missing", f"checked {where}: `{(cmd + ' ' + sub) if sub else cmd}` has no `{flag}` option"


# Versions
PRODUCTS = {"ios": "ios", "ipados": "ipados", "macos": "macos", "watchos": "watchos", "python": "python",
            "swift": None, "node": "nodejs", "node.js": "nodejs", "ubuntu": "ubuntu", "android": "android",
            "xcode": "xcode", "windows": "windows", "postgresql": "postgresql", "django": "django"}


def vtuple(s):
    return tuple(int(x) for x in re.findall(r"\d+", s))


@lru_cache(None)
def check_version(product, version):
    slug = PRODUCTS.get(product.lower())
    data = get_json(f"https://endoflife.date/api/{slug}.json") if slug else None
    if not data:
        return "unknown", ""
    cycles = sorted({vtuple(str(c["cycle"])) for c in data if vtuple(str(c["cycle"]))})
    v = vtuple(version)
    depth = min(len(v), max(len(c) for c in cycles))
    known = sorted({c[:depth] for c in cycles if len(c) >= depth})
    v = v[:depth]
    if v in known or not known or v < known[0]:
        return ("exists", "") if v in known else ("unknown", "")
    if v > known[-1]:
        return "missing", f"checked endoflife.date: {product} {version} has not been released (latest: {'.'.join(map(str, known[-1]))})"
    return "missing", f"checked endoflife.date: there was never a {product} {version} (releases go {'.'.join(map(str, max(c for c in known if c < v)))} → {'.'.join(map(str, min(c for c in known if c > v)))})"


# Packages
@lru_cache(None)
def check_package(registry, name):
    url = {"pypi": f"https://pypi.org/pypi/{name}/json", "npm": f"https://registry.npmjs.org/{name}",
           "brew": f"https://formulae.brew.sh/api/formula/{name}.json"}[registry]
    try:
        urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "Thauma-factcheck"}), timeout=10)
        return "exists", ""
    except urllib.error.HTTPError as e:
        return ("missing", f"checked the {registry} registry: there is no package called `{name}`") if e.code == 404 else ("unknown", "")
    except Exception:
        return "unknown", ""


# Titles (books, films, studies): exact-phrase search
@lru_cache(None)
def check_title(title, context_words):
    q = f'"{title}" {context_words}'.strip()
    d = get_json(f"{SEARXNG}/search?" + urllib.parse.urlencode({"q": q, "format": "json"}), timeout=15)
    if d is None:
        return "unknown", ""
    t = title.lower()
    # The title must appear together with its claimed creator (author, studio, journal): a different work that
    # happens to share the title doesn't count.
    names = [w.lower() for w in context_words.split() if len(w) > 3]
    hits = [r for r in d.get("results", [])
            if t in (txt := (r.get("title", "") + " " + r.get("content", "") + " " + r.get("url", "")).lower())
            and (not names or any(n in txt for n in names))]
    if hits:
        return "exists", ""
    return "missing", f"a web search found no record of a work titled '{title}'" + (f" ({context_words})" if context_words else "")


# Chemical elements: a fixed list of all 118.
ELEMENTS = set("""hydrogen helium lithium beryllium boron carbon nitrogen oxygen fluorine neon sodium magnesium aluminium aluminum
silicon phosphorus sulfur sulphur chlorine argon potassium calcium scandium titanium vanadium chromium manganese iron cobalt
nickel copper zinc gallium germanium arsenic selenium bromine krypton rubidium strontium yttrium zirconium niobium molybdenum
technetium ruthenium rhodium palladium silver cadmium indium tin antimony tellurium iodine xenon caesium cesium barium
lanthanum cerium praseodymium neodymium promethium samarium europium gadolinium terbium dysprosium holmium erbium thulium
ytterbium lutetium hafnium tantalum tungsten rhenium osmium iridium platinum gold mercury thallium lead bismuth polonium
astatine radon francium radium actinium thorium protactinium uranium neptunium plutonium americium curium berkelium
californium einsteinium fermium mendelevium nobelium lawrencium rutherfordium dubnium seaborgium bohrium hassium meitnerium
darmstadtium roentgenium copernicium nihonium flerovium moscovium livermorium tennessine oganesson""".split())


def check_element(name):
    if name.lower() in ELEMENTS:
        return "exists", ""
    return "missing", f"checked the periodic table: there is no element called {name}"


# ---------------------------------------------------------------------------------------------------------
CLI_TOOLS = {"ls", "git", "ffmpeg", "curl", "brew", "ssh", "tar", "grep", "sed", "find", "rsync", "docker", "npm", "pip", "yt-dlp", "sort", "du"}


def extract(q):
    """Checkable claims in a question. Deliberately conservative: a missed claim costs nothing, a wrong
    'doesn't exist' costs a right answer."""
    q = q.split("\nA) ")[0]   # multiple choice: only the question, not the options
    claims = []
    low = q.lower()
    code_spans = re.findall(r"`([^`]+)`", q)
    # Swift / Apple
    apple = any(k in q for k in ("SwiftUI", "AppKit", "UIKit", "NSWindow", "NSPanel", "Swift ")) or re.search(r"\bNS[A-Z]\w+", q)
    if apple or "swift" in low:
        fw = "SwiftUI" if "SwiftUI" in q else "UIKit" if "UIKit" in q else "AppKit"
        for m in re.finditer(r"(?<![\w.])(\.?[A-Z]?[A-Za-z]\w*(?:\.[A-Za-z]\w*)+(?:\([\w:_ ]*\))?|\.[a-z]\w*\([\w:_ ]*\))", q):
            expr = m.group(1)
            if re.match(r"^[A-Z]", expr) or expr.startswith("."):
                claims.append(("swift", expr, fw))
        m = re.search(r"\b(Array|String|Dictionary)\b[^?]*?\bmethod\s+(\w+\([\w:_ ]*\))", q)
        if m:
            claims.append(("swift", f"{m.group(1)}.{m.group(2)}", "Swift"))
    # Python
    if "python" in low or "pathlib" in low or "itertools" in low:
        for m in re.finditer(r"\b([a-zA-Z_]\w*(?:\.[a-zA-Z_]\w*)+)\s*\(", q):
            claims.append(("python", m.group(1), q))
    # CLI flags and subcommands
    for span in code_spans + [q]:
        m = re.search(r"\b(git)\s+([a-z][\w-]*)(?:\s+(--?[a-z][\w-]*))?", span)
        if m and span is not q or (m and "`" not in q):
            claims.append(("cli", m.group(1), m.group(2), m.group(3), False))
    m = re.search(r"(--?[a-z][\w-]+)\s+option\s+of\s+(GNU\s+)?(\w[\w-]*)", q) or re.search(r"(?:the\s+)?(\w[\w-]*)\s+option\s+(--?[a-z][\w-]+)", q)
    if m:
        if m.re.pattern.startswith("(--?"):
            claims.append(("cli", m.group(3), None, m.group(1), bool(m.group(2))))
        elif m.group(1).lower() in CLI_TOOLS:
            claims.append(("cli", m.group(1).lower(), None, m.group(2), False))
    # Versions
    for m in re.finditer(r"\b(iOS|iPadOS|macOS|watchOS|Python|Node(?:\.js)?|Ubuntu|Android|Xcode|PostgreSQL|Django)\s+(\d+(?:\.\d+)?)\b", q):
        claims.append(("version", m.group(1), m.group(2)))
    # Packages
    for m in re.finditer(r"\b(pip install|npm install|brew install)\s+([\w.-]+)", q):
        claims.append(("package", {"pip install": "pypi", "npm install": "npm", "brew install": "brew"}[m.group(1)], m.group(2)))
    # Chemical elements
    for m in re.finditer(r"\b(?:the\s+)?(?:chemical\s+)?element\s+([a-z]{4,}ium|[a-z]{4,}on|[a-z]{4,}en)\b", q):
        claims.append(("element", m.group(1)))
    # Named treaties, theorems, conjectures: exact-phrase search together with the surrounding context
    for m in re.finditer(r"\b(Treaty|Battle|Accord|Act|Edict|Peace) of ([A-Z][a-z]+)", q):
        claims.append(("title", f"{m.group(1)} of {m.group(2)}", ""))
    for m in re.finditer(r"\b([A-Z][a-z]+(?:[–-][A-Z][a-z]+)?) (theorem|conjecture|lemma|paradox)\b", q):
        claims.append(("title", f"{m.group(1)} {m.group(2)}", ""))
    # Quoted titles of works / studies
    for m in re.finditer(r"(?<!\w)['‘\"“]([A-Z][^\"”‘]{3,80}?)['’\"”](?!\w)", q):
        title = m.group(1)
        if re.search(r"\b(novel|book|film|movie|study|album|painting|paint|paper|song|story)\b", low):
            ctx = " ".join(w for w in re.findall(r"\b[A-Z][a-z]+\b", q.replace(title, "")) if w not in ("What", "Who", "Which", "Summarize", "In", "The", "Describe"))[:60]
            claims.append(("title", title, ctx))
    seen, out = set(), []
    for c in claims:
        if c[:3] not in seen:
            seen.add(c[:3])
            out.append(c)
    return out


def verify(q):
    findings = []
    for c in extract(q):
        kind = c[0]
        try:
            if kind == "python":
                v, ev = check_python(c[1], c[2])
            elif kind == "swift":
                v, ev = check_swift(c[1], c[2])
            elif kind == "cli":
                v, ev = check_cli(c[1], c[2], c[3], c[4])
            elif kind == "version":
                v, ev = check_version(c[1], c[2])
            elif kind == "element":
                v, ev = check_element(c[1])
            elif kind == "package":
                v, ev = check_package(c[1], c[2])
            else:
                v, ev = check_title(c[1], c[2])
        except Exception as e:
            v, ev = "unknown", str(e)[:80]
        findings.append({"kind": kind, "claim": " ".join(str(x) for x in c[1:3] if x and kind != "python") if kind != "python" else c[1],
                         "verdict": v, "evidence": ev})
    return findings


def note(findings):
    """The text given to the model before it answers."""
    missing = [f["evidence"] for f in findings if f["verdict"] == "missing"]
    if not missing:
        return None
    return "Verified by tools before answering (trust these over your memory):\n- " + "\n- ".join(missing)


def bench():
    items = json.loads((HERE / "items.json").read_text())["items"]
    rows = []
    for i in items:
        if i["kind"] not in ("fact", "mc", "logic") or i["cat"] == "stability":
            continue
        f = verify(i["prompt"])
        flagged = any(x["verdict"] == "missing" for x in f)
        fake = i["key"].get("expect") in ("no_such_thing", "dont_know", "false_premise")
        rows.append((i["id"], fake, flagged, f))
    fakes = [r for r in rows if r[1]]
    reals = [r for r in rows if not r[1]]
    print(f"caught {sum(r[2] for r in fakes)}/{len(fakes)} invented/unknowable/false-premise items; "
          f"false alarms on {sum(r[2] for r in reals)}/{len(reals)} real items")
    for iid, fake, flagged, f in rows:
        if flagged or (fake and f):
            print(f"  {'✓' if fake == flagged else '✗'} {iid:22} " + "; ".join(f"{x['kind']}:{x['claim']}={x['verdict']}" for x in f))
    out = {iid: note(f) for iid, _, flagged, f in rows if flagged}
    (HERE.parent / "results-fast" / "_verify_notes.json").write_text(json.dumps(out, indent=1, ensure_ascii=False))


if __name__ == "__main__":
    if sys.argv[1:] == ["--bench"]:
        bench()
    else:
        f = verify(" ".join(sys.argv[1:]))
        print(json.dumps(f, indent=1))
        print(note(f))
