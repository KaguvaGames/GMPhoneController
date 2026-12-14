# Writes docs/API.md from the /// comments, structs and enums of the library's scripts. Run it after changing them:
#   python tools/make_api_docs.py
import os, re

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
S = "source/GMPhoneController_gml/scripts/"
NATIVE = """The native part, in `GMPhoneController_API`. Its GML is written by extgen from `spec.gmidl`.

### phonecontroller_get_adapters

`phonecontroller_get_adapters()`

The machine's IPv4 addresses, the most likely home network first: to let the player choose one for `phonecontroller_set_address`.

Returns `Array<Struct.PhoneControllerAdapter>`: `address`, `name`, `kind` (PhoneControllerAdapterKind), `is_default` (the way to the internet goes through it) and `score` (what they are sorted by)

### phonecontroller_port_is_free

`phonecontroller_port_is_free(port)`

Whether nobody on this machine is listening on a TCP port.

Returns `Bool`

### phonecontroller_random_hex

`phonecontroller_random_hex(bytes)`

Random hex digits from the system's secure generator, two per byte.

Returns `String`"""
FILES = [
    (S + "GMPhoneController_server/GMPhoneController_server.gml", "GMPhoneController_server", "The library. Needs the GMPhoneController and GMuWebSockets extensions."),
    (S + "GMPhoneController_sim/GMPhoneController_sim.gml", "GMPhoneController_sim", "Pretend phones, to try a game without phones. Optional."),
    (S + "GMPhoneController_API/GMPhoneController_API.gml", "GMPhoneController extension", NATIVE),
]
cell = lambda s: s.replace("|", "\\|")
out = ["# GMPhoneController API", "", "Written by `tools/make_api_docs.py` from the comments in the scripts; edit those, not this file.", ""]
missing = []

for path, name, intro in FILES:
    lines = open(os.path.join(ROOT, path), encoding="utf-8").read().splitlines()
    out += [f"## {name}", "", intro, ""]
    doc = []
    i = 0
    while i < len(lines):
        ln = lines[i]
        if ln.startswith("///"):
            doc.append(ln[3:].strip())
        elif m := re.match(r"enum (\w+)", ln):
            out += [f"### enum {m[1]}", "", "| Member | Value | |", "|---|---|---|"]
            i += 2
            while not lines[i].startswith("}"):
                if e := re.match(r"\s+(\w+)\s*=\s*(-?\w+),?\s*(?://\s*(.*))?", lines[i]):
                    out.append(f"| {e[1]} | {e[2]} | {cell(e[3] or '')} |")
                i += 1
            out.append("")
            doc = []
        elif m := re.match(r"(?:function (\w+)|    static ([a-z]\w*) = function)\((.*?)\)( constructor|;|$| \{ )", ln):
            m = [m[0], m[1] or m[2], m[3], m[4] if m[4] == ' constructor' else '']
            if not (ln.startswith(" ") and not name.endswith("_sim")) and not m[1].startswith("__") and m[1] not in ("PhoneControllerAdapter", "phonecontroller_get_adapters", "phonecontroller_port_is_free", "phonecontroller_random_hex") and "@ignore" not in doc:
                desc, params, ret, where = [], [], "", "desc"
                for d in doc:
                    if d.startswith("@desc"): desc.append(d[5:].strip()); where = "desc"
                    elif p := re.match(r"@param \{(.+?)\} (\S+)\s*(.*)", d): params.append([p[2], p[1], p[3]]); where = "param"
                    elif r := re.match(r"@returns \{(.+?)\}\s*(.*)", d): ret = f"`{r[1]}` {r[2]}".strip(); where = "ret"
                    elif where == "desc": desc.append(d)
                    elif where == "param": params[-1][2] += " " + d
                    else: ret += " " + d
                if not desc and not ret: missing.append(m[1])
                args = re.sub(r"(?<!\w)_(\w+)", r"\1", m[2]) if not m[3] else m[2].replace("_", "", 1).replace(", _", ", ")
                out += [f"### {'struct ' if m[3] else ''}{m[1]}", "", f"`{'new ' if m[3] else ''}{m[1]}({args})`", ""]
                if desc: out += [re.sub(r"(?<![\w])_([a-z])", r"\1", " ".join(desc)), ""]
                for p in params: out.append(f"- `{p[0].replace('_', '', 1)}` ({p[1]}) {p[2]}".rstrip())
                if params: out.append("")
                if ret: out += [f"Returns {ret}", ""]
                if m[3] and name == "-":
                    fields = []
                    i += 2
                    while lines[i].strip() and not lines[i].startswith("}"):
                        if f := re.match(r"    ([a-z]\w*) = (.+?);\s*(?://\s*(.*))?$", lines[i]):
                            fields.append(f"| {f[1]} | `{cell(re.sub(r'^_', '', f[2]))}` | {cell(f[3] or '')} |")
                        i += 1
                    if fields: out += ["| Field | Starts as | |", "|---|---|---|"] + fields + [""]
            doc = []
        elif ln.strip().startswith("/// ") and ln.startswith("    "):
            doc.append(ln.strip()[3:].strip())
        elif ln.strip() == "" or not ln.startswith("//"):
            doc = []
        i += 1

os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
open(os.path.join(ROOT, "docs/API.md"), "w", encoding="utf-8", newline="\n").write("\n".join(out).rstrip() + "\n")
print("docs/API.md:", sum(l.startswith("### ") for l in out), "entries; undocumented:", missing)
