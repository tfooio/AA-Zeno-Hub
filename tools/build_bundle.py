# Build the single-file Luarmor script: loader.lua with every src/*.lua module inside it -> dist/ZenoHub.luarmor.lua.
# Upload that file to Luarmor (it protects one file; the multi-file loader cannot be protected). Run from the repo root:
#   python tools/build_bundle.py --boot 'loadstring(game:HttpGet("<url from your Luarmor loader file>"))()'
# --boot is the line from the loader Luarmor gives you (without the script_key line): teleports and reloads run it again.
# Without it (first upload, before the loader exists) the build still works but the hub does not come back after a teleport.
import argparse, os, re, subprocess, sys

ap = argparse.ArgumentParser()
ap.add_argument("--boot", default=None)
ap.add_argument("--key-link", required=True, help="the ads.luarmor.net/get_key?for=... page people get their free key on")
ap.add_argument("--script-id", default=None, help="Luarmor script ID; default: the hash in the --boot loader URL")
args = ap.parse_args()
sid = args.script_id or (re.search(r"/loaders/([0-9a-f]{32})\.lua", args.boot or "") or [None, None])[1]
assert sid, "need --script-id (or a --boot loader URL that contains it)"

loader = open("loader.lua", encoding="utf-8").read()
assert loader.count("local BUNDLED = nil") == 1 and loader.count("local BOOT = nil") == 1, "loader.lua lost its BUNDLED / BOOT lines"

def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'

mods = []
for f in sorted(os.listdir("src")):
    if f.endswith(".lua"):
        body = open(os.path.join("src", f), encoding="utf-8").read()
        # shortcut: each module becomes a function(...) so its own `local Hub = ...` works; a module that is not a plain chunk breaks here, caught by the compile check below.
        mods.append(f'["{f[:-4]}"] = function(...)\n{body}\nend')
bundled = "{\n" + ",\n".join(mods) + "\n}"

out = loader.replace("local BUNDLED = nil", "local BUNDLED = " + bundled, 1)
out = out.replace("local BOOT = nil", "local BOOT = " + (lua_str(args.boot) if args.boot else "\"\""), 1)

# every Hub.require("x") in the loader and the modules must be in the bundle
names = {f[:-4] for f in os.listdir("src") if f.endswith(".lua")}
used = set(re.findall(r'Hub\.require\("([^"]+)"\)', loader + "".join(open(os.path.join("src", f), encoding="utf-8").read() for f in os.listdir("src") if f.endswith(".lua"))))
assert used <= names, f"modules required but missing from src/: {used - names}"

rev = subprocess.check_output(["git", "rev-parse", "--short", "HEAD"], text=True).strip()
dirty = subprocess.check_output(["git", "status", "--porcelain", "loader.lua", "src"], text=True).strip()
os.makedirs("dist", exist_ok=True)
path = os.path.join("dist", "ZenoHub.luarmor.lua")
prompt = open(os.path.join("tools", "key_prompt.lua"), encoding="utf-8").read().replace("__KEY_LINK__", args.key_link).replace("__SCRIPT_ID__", sid)
open(path, "w", encoding="utf-8", newline="\n").write(f"-- Zeno Hub {rev}\n" + prompt + "\n" + out)
# Test copy for any Roblox game (no Anime Adventures needed): shows the window, prints the result. LRM_INIT_SCRIPT only exists inside Luarmor, so it is stubbed here.
open(os.path.join("dist", "key_prompt_test.lua"), "w", encoding="utf-8", newline="\n").write(
    "LRM_INIT_SCRIPT = function(f) f() end\n" + prompt + '\nprint("script_key now:", tostring(script_key))\n')
print("script id:", sid, "| key link:", args.key_link)
print(f"{path}: {len(mods)} modules, {os.path.getsize(path) // 1024} KB" + (" (UNCOMMITTED changes included)" if dirty else ""))
if not args.boot:
    print("warning: no --boot, the hub will not re-inject after a teleport", file=sys.stderr)
