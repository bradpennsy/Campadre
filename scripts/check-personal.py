#!/usr/bin/env -S python3 -I
"""Looks for your own places in what's about to become public: everything in this folder that Git would push, compared with the map on this Mac.

    scripts/check-personal.py

Also checks the email address on commits. Prints what it finds and fails if there is anything. It can't read pictures."""
import json, pathlib, re, subprocess, sys

root = pathlib.Path(__file__).resolve().parent.parent
def git(*args): return subprocess.run(["git", "-C", root, *args], capture_output=True, text=True, errors="ignore", check=True).stdout

words, spots = {str(pathlib.Path.home())}, set()
def collect(value, key=""):
    if isinstance(value, dict):
        if "latitude" in value and "longitude" in value: spots.add((f"{value['latitude']:.3f}", f"{value['longitude']:.3f}"))
        for k, v in value.items(): collect(v, k)
    elif isinstance(value, list):
        for v in value: collect(v, key)
    elif isinstance(value, str) and key in ("name", "address", "notes", "confirmation") and len(value) > 3: words.add(value)
saved = pathlib.Path.home() / "Library/Application Support/Campadre/travel.json"
if saved.exists():
    data = json.loads(saved.read_text())
    data.pop("types", None)
    collect(data)
# "Moab State Park" is also looked for as "Moab", with the same capitals, because "red rock" can be any rock.
kinds = r"\b(state|national|county|city|park|forest|recreation|area|campground|camp|rv|resort|lake|beach|canyon)\b"
short = {s for w in words if "/" not in w and len(s := " ".join(re.sub(kinds, " ", w, flags=re.I).split())) > 4}

found = []
def look(where, text):
    for some, flags in ((words, re.I), (short, 0)):
        found.extend(f"{where}: {w}" for w in some if re.search(r"(?<!\w)" + re.escape(w) + r"(?!\w)", text, flags))
    found.extend(f"{where}: {', '.join(s)}" for s in spots if all(re.search(r"(?<![\d.-])" + re.escape(part), text) for part in s))
for name in git("ls-files", "--cached", "--others", "--exclude-standard").splitlines():
    path = root / name
    look(name, name)
    if path.is_file() and path.suffix not in (".png", ".jpg") and path.name != "states-10m.json": look(name, path.read_text(errors="ignore"))
# Anything committed since the last push goes public too, even if a later commit took it out.
look("commits not pushed yet", git("log", "--format=%an %ae %B", "origin/main..HEAD"))
patch = git("log", "-p", "-U0", "--format=", "origin/main..HEAD")
look("commits not pushed yet", "\n".join(line for line in patch.splitlines() if line.startswith("+")))
for email in {git("config", "user.email").strip(), *git("log", "--format=%ae%n%ce", "origin/main..HEAD").split()}:
    if not email.endswith("noreply.github.com"): found.append(f"commits: signed with {email}, not a GitHub noreply address")
print("\n".join(sorted(set(found))) or "Nothing from your map is in here. Look at any new pictures yourself.")
sys.exit(bool(found))
