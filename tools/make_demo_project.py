"""Writes the demo project's GameMaker resource files (.yyp / .yy) and copies in the GMQRCode scripts the demo uses.

    python tools/make_demo_project.py [--uws D:/Github/GMuWebSockets/source/uWebSockets_gml] [--qr D:/Github/GMQRCode/source/GMQRCode_gml]

The GML and the included files are ours; everything else is boilerplate, kept here so that the project can be rebuilt.
Only for the demo: games just need the extension, the scripts and datafiles/phonecontroller (see README).
"""
import argparse, json, os, re, shutil

ap = argparse.ArgumentParser()
ap.add_argument("--uws", default="D:/Github/GMuWebSockets/source/uWebSockets_gml")
ap.add_argument("--qr", default="D:/Github/GMQRCode/source/GMQRCode_gml")
args = ap.parse_args()
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "source", "GMPhoneController_gml")


def write(path, text):
    path = os.path.join(OUT, path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def read(path):
    return open(path, encoding="utf-8").read()


# --- GMQRCode's two scripts the demo needs, if that repository is here (they stay as they are otherwise) ---
QR = ["GMQRCode", "GMQRCode_kanji"]
for name in QR:
    src = os.path.join(args.qr, "scripts", name, name + ".gml")
    if os.path.exists(src):
        os.makedirs(os.path.join(OUT, "scripts", name), exist_ok=True)
        shutil.copy(src, os.path.join(OUT, "scripts", name))

SCRIPTS = {"GMPhoneController_server": "GMPhoneController", "GMPhoneController_API": "GMPhoneController", "GMPhoneController_sim": "GMPhoneController",
           "scr_phone_ui": "Demo/Scripts", "scr_phone_party": "Demo/Scripts", "scr_phone_autotest": "Demo/Scripts", "scr_phone_world": "Demo/Scripts",
           "scr_phone_show": "Demo/Scripts", **{n: "Demo/GMQRCode" for n in QR}}
for name, folder in SCRIPTS.items():
    assert os.path.exists(os.path.join(OUT, f"scripts/{name}/{name}.gml")), name
    write(f"scripts/{name}/{name}.yy", """{
  "$GMScript":"v1",
  "%%Name":"%s",
  "isCompatibility":false,
  "isDnD":false,
  "name":"%s",
  "parent":{
    "name":"%s",
    "path":"folders/%s.yy",
  },
  "resourceType":"GMScript",
  "resourceVersion":"2.0",
}""" % (name, name, folder.split("/")[-1], folder))

# their .yy files are written by hand
SHADERS = ["shd_phone_world", "shd_phone_glow"]

# --- objects ---
EVENTS = {"Create_0": (0, 0), "CleanUp_0": (12, 0), "Step_0": (3, 0), "Draw_64": (8, 64), "Draw_75": (8, 75), "Other_3": (7, 3), "Other_68": (7, 68)}
TEMPLATE = read(os.path.join(args.uws, "objects/obj_uws_demo_app/obj_uws_demo_app.yy"))
OBJECTS = sorted(os.listdir(os.path.join(OUT, "objects")))
for name in OBJECTS:
    events = [f[:-4] for f in sorted(os.listdir(os.path.join(OUT, "objects", name))) if f.endswith(".gml")]
    lines = "".join('    {"$GMEvent":"v1","%%Name":"","collisionObjectId":null,"eventNum":%d,"eventType":%d,"isDnD":false,"name":"","resourceType":"GMEvent","resourceVersion":"2.0",},\n'
                    % (EVENTS[e][1], EVENTS[e][0]) for e in events)
    t = re.sub(r'"eventList":\[.*?\n  \],', lambda m: '"eventList":[\n' + lines + "  ],", TEMPLATE, flags=re.S).replace("obj_uws_demo_app", name)
    write(f"objects/{name}/{name}.yy", t if name == "obj_phone_app" else t.replace('"persistent":true', '"persistent":false'))

# --- rooms ---
ROOMS = {"rm_phone_start": ["obj_phone_app"], "rm_phone_party": ["obj_phone_party"], "rm_phone_tester": ["obj_phone_tester"], "rm_phone_show": ["obj_phone_show"]}
room_t = read(os.path.join(args.uws, "rooms/rm_uws_menu/rm_uws_menu.yy"))
inst_line = re.search(r'^ +\{"\$GMRInstance".*$', room_t, flags=re.M).group(0)
for name, objs in ROOMS.items():
    order = insts = ""
    for i, o in enumerate(objs):
        inst = f"inst_{name.upper()}_{i}"
        order += '    {"name":"%s","path":"rooms/%s/%s.yy",},\n' % (inst, name, name)
        insts += inst_line.replace("inst_RM_UWS_MENU_0", inst).replace("obj_uws_demo_app", o) + "\n"
    t = re.sub(r'"instanceCreationOrder":\[.*?\n  \],', lambda m: '"instanceCreationOrder":[\n' + order + "  ],", room_t, flags=re.S)
    t = re.sub(r'"instances":\[\n.*?\n      \]', lambda m: '"instances":[\n' + insts + "      ]", t, flags=re.S)
    write(f"rooms/{name}/{name}.yy", t.replace("rm_uws_menu", name))

# --- the project file ---
t = read(os.path.join(args.uws, "uWebSockets.yyp")).replace('Name":"uWebSockets",\n  "AudioGroups"', 'Name":"GMPhoneController",\n  "AudioGroups"').replace('"name":"uWebSockets",\n  "resources"', '"name":"GMPhoneController",\n  "resources"')
folder = lambda n, p: '    {"$GMFolder":"","%%Name":"%s","folderPath":"folders/%s.yy","name":"%s","resourceType":"GMFolder","resourceVersion":"2.0",},\n' % (n, p, n)
t = t.replace(folder("ExtensionCore", "ExtensionCore"), folder("GMPhoneController", "GMPhoneController") + folder("ExtensionCore", "ExtensionCore"))
t = t.replace(folder("Scripts", "Demo/Scripts"), folder("Scripts", "Demo/Scripts") + folder("GMQRCode", "Demo/GMQRCode"))
t = "".join(l for l in t.splitlines(True) if not re.search(r'"name":"(obj_uws|rm_uws|scr_uws)', l))
res = lambda n, kind: '    {"id":{"name":"%s","path":"%s/%s/%s.yy",},},\n' % (n, kind, n, n)
t = t.replace('  "resources":[\n', '  "resources":[\n' + "".join([res(n, "scripts") for n in SCRIPTS] + [res(n, "objects") for n in OBJECTS] + [res(n, "rooms") for n in ROOMS] + [res(n, "shaders") for n in SHADERS] + [res("GMPhoneController", "extensions")]))
t = re.sub(r'"RoomOrderNodes":\[.*?\n  \],', lambda m: '"RoomOrderNodes":[\n' + "".join('    {"roomId":{"name":"%s","path":"rooms/%s/%s.yy",},},\n' % (n, n, n) for n in ROOMS) + "  ],", t, flags=re.S)
files = ""
for root, _, names in sorted(os.walk(os.path.join(OUT, "datafiles"))):
    for n in sorted(names):
        files += '    {"$GMIncludedFile":"","%%Name":"%s","CopyToMask":-1,"filePath":"%s","name":"%s","resourceType":"GMIncludedFile","resourceVersion":"2.0",},\n' % (n, os.path.relpath(root, OUT).replace("\\", "/"), n)
t = t.replace('"IncludedFiles":[\n', '"IncludedFiles":[\n' + files)
assert "_uws" not in t
write("GMPhoneController.yyp", t)

# every .yy must parse once its trailing commas are gone, and every resource must exist
for root, _, names in os.walk(OUT):
    for f in names:
        if f.endswith((".yy", ".yyp")):
            json.loads(re.sub(r",(\s*[}\]])", r"\1", read(os.path.join(root, f))))
for path in re.findall(r'"id":\{"name":"[^"]*","path":"([^"]*)"', t):
    assert os.path.exists(os.path.join(OUT, path)), path
print("ok:", len(SCRIPTS), "scripts,", len(OBJECTS), "objects,", len(ROOMS), "rooms")
