# Publish the last commit as the public friend build (repo tfooio/zeno-hub-dist): loader.lua with BASE_URL
# set + src/. Run from the repo root:  python tools/publish_dist.py          (build the local clone and commit)
#                                      python tools/publish_dist.py --push   (also push it)
# The clone lives in dist/zeno-hub-dist (dist/ is gitignored). The dev repo stays private.
import io, os, shutil, subprocess, sys, tarfile

OWNER, NAME = "tfooio", "zeno-hub-dist"
RAW = f"https://raw.githubusercontent.com/{OWNER}/{NAME}/main/"
ROOT = os.path.join("dist", NAME)

def git(*a, cwd=None, text=True):
    return subprocess.check_output(["git", *a], cwd=cwd, text=text)

rev = git("rev-parse", "--short", "HEAD").strip()
date = git("log", "-1", "--format=%cs", "HEAD").strip()
subj = git("log", "-1", "--format=%s", "HEAD").strip()
tar = git("archive", "--format=tar", "HEAD", "loader.lua", "src", text=False)

os.makedirs(ROOT, exist_ok=True)
if not os.path.isdir(os.path.join(ROOT, ".git")):
    git("init", "-b", "main", ROOT)
    git("remote", "add", "origin", f"https://github.com/{OWNER}/{NAME}.git", cwd=ROOT)
shutil.rmtree(os.path.join(ROOT, "src"), ignore_errors=True)  # modules that were deleted must disappear

tf = tarfile.open(fileobj=io.BytesIO(tar))
for m in tf:
    if not m.isfile():
        continue
    data = tf.extractfile(m).read()
    if m.name == "loader.lua":
        text = data.decode("utf-8")
        assert "local BASE_URL = nil" in text, "loader.lua no longer has the BASE_URL line to patch"
        data = text.replace("local BASE_URL = nil", f'local BASE_URL = "{RAW}"', 1).encode("utf-8")
    out = os.path.join(ROOT, m.name)
    os.makedirs(os.path.dirname(out) or ROOT, exist_ok=True)
    open(out, "wb").write(data)

open(os.path.join(ROOT, "VERSION.txt"), "w", newline="\n").write(f"{rev} {date}\n{subj}\n")
open(os.path.join(ROOT, "README.md"), "w", newline="\n").write(f"""# Zeno Hub

Anime Adventures script hub. Run this in your executor:

```lua
loadstring(game:HttpGet("{RAW}loader.lua"))()
```

To start it by itself, save that same line as a file in your executor's `autoexec` folder.

- Right Ctrl hides or shows the window.
- Needs an executor with `loadstring`, `game:HttpGet`, `getgenv`, `gethui`, `readfile`, `writefile`, `appendfile`, `isfile`, `isfolder`, `makefolder`, `listfiles`, `delfile`. `queue_on_teleport` re-runs the hub after each teleport. Recording macros also needs `hookmetamethod`, `newcclosure`, `checkcaller`, `getnamecallmethod`.
- Your settings are saved per Roblox account in `workspace/Zeno Hub/Config/<name>/`; macros in `Zeno Hub/Macro/AnimeAdventures/`; logs in `Zeno Hub/Logs/`.
- Updates reach you the next time you run it (GitHub can take about 5 minutes to serve a new push).
- Using scripts in Roblox can get an account banned. Use at your own risk.

Version: {rev} ({date})
""")

git("add", "-A", cwd=ROOT)
if git("status", "--porcelain", cwd=ROOT).strip():
    git("-c", "user.name=" + git("config", "user.name").strip(), "-c", "user.email=" + git("config", "user.email").strip(),
        "commit", "-q", "-m", f"Zeno Hub {rev}: {subj}", cwd=ROOT)
    print("committed", rev)
else:
    print("nothing new to publish for", rev)
if "--push" in sys.argv:
    subprocess.check_call(["git", "push", "-u", "origin", "main"], cwd=ROOT)
print("local clone:", os.path.abspath(ROOT))
# Last step: re-sync the executor's Dev mirror (what autoexec loads) so this machine runs the same code it just published.
if os.name == "nt":
    subprocess.call(["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", os.path.join("tools", "sync.ps1")])
