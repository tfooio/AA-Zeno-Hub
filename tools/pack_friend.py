# Build the friend zip from the last commit (git archive HEAD): python tools/pack_friend.py -> dist/ZenoHub-<rev>.zip
# Layout inside: Zeno Hub/Dev/loader.lua + src/, Zeno Hub/README.txt. Run it from the repo root.
import subprocess, tarfile, io, zipfile, sys
rev = subprocess.check_output(["git","rev-parse","--short","HEAD"], text=True).strip()
subj = subprocess.check_output(["git","log","-1","--format=%s","HEAD"], text=True).strip()
date = subprocess.check_output(["git","log","-1","--format=%cs","HEAD"], text=True).strip()
tar = subprocess.check_output(["git","archive","--format=tar","HEAD","loader.lua","src"])
readme = f"""ZENO HUB (Anime Adventures)        version {rev}, {date}
=====================================================================

WHAT YOU NEED
  A Roblox executor on Windows with these functions (most paid or popular ones have them):
    always:      loadstring, game:HttpGet, getgenv, gethui,
                 readfile, writefile, appendfile, isfile, isfolder, makefolder, listfiles, delfile
    recommended: queue_on_teleport  (re-runs the hub by itself after every teleport)
    macro record only: hookmetamethod, newcclosure, checkcaller, getnamecallmethod
  Quick check: run this and read the output. Anything it prints is missing.
    for _, f in {{"loadstring","getgenv","gethui","readfile","writefile","appendfile","isfile","isfolder","makefolder","listfiles","delfile","queue_on_teleport","hookmetamethod","newcclosure","checkcaller","getnamecallmethod"}} do if getgenv()[f] == nil then print("missing:", f) end end

INSTALL
  1. Unzip this file INTO your executor's "workspace" folder, so that you end up with
       workspace\Zeno Hub\Dev\loader.lua
       workspace\Zeno Hub\Dev\src\...
     (If your executor calls it something else, it is the folder readfile/writefile use.)
  2. Join Anime Adventures and run:
       loadstring(readfile("Zeno Hub/Dev/loader.lua"))()
     Run it once in the lobby or in a match. Press RIGHT CTRL to hide or show the window.
  3. To start it by itself: save that same line as a file in your executor's "autoexec" folder
     (for example autoexec\zeno.lua).

WHERE THINGS ARE SAVED (all inside workspace\Zeno Hub\)
  Config\<your Roblox name>\   your settings, one folder per account (never share these)
  Macro\AnimeAdventures\       macro files (.json), shared by all your accounts
  Data\                         run records and logs the hub writes
  Logs\<name>_<date>.log        what the hub did; send this file if something goes wrong

FIRST STEPS
  - Webhook tab: paste YOUR OWN Discord webhook URL if you want match reports. Never share it.
  - Joiner tab: pick what to join and the order (Priority 1 to 6).
  - Game tab: Auto Skip Wave, Auto Sell/Leave, Smart Auto Ability (pick the units), Performance.
  - Macro tab: pick a macro for each mode and map, or record your own (Record Macro).
  - Settings tab: config save/load.

UPDATING
  Delete workspace\Zeno Hub\Dev and unzip the new version over it. Your Config, Macro and
  Data folders are not touched.

NOTES
  - Using scripts in Roblox can get an account banned. Use at your own risk.
  - If the hub does not appear: check Logs\ for lines starting with ERROR.
"""
out = f"dist/ZenoHub-{rev}.zip"
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    tf = tarfile.open(fileobj=io.BytesIO(tar))
    for m in tf:
        if m.isfile():
            z.writestr("Zeno Hub/Dev/" + m.name, tf.extractfile(m).read())
    z.writestr("Zeno Hub/Dev/VERSION.txt", f"{rev} {date}\n{subj}\n")
    z.writestr("Zeno Hub/README.txt", readme.replace("\n", "\r\n"))
with zipfile.ZipFile(out) as z:
    for i in z.infolist(): print(i.file_size, i.filename)
print(out)
