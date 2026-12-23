#!/usr/bin/env python3
"""Seed fictional saved-game progress in a CI simulator's installed app.
No production code, remote service or real player record is involved.
"""
import os
import plistlib
import sys
import tempfile
from pathlib import Path

if os.environ.get("CI") != "true":
    raise SystemExit("This tool is only for CI scratch simulators.")
container, fixtures = map(Path, sys.argv[1:3])
container = container.resolve()
if "CoreSimulator" not in str(container) or "/Containers/Data/Application/" not in str(container):
    raise SystemExit("Not a simulator application data container")
prefs = container / "Library" / "Preferences" / "com.sanlibrk.rexandteddy.plist"
prefs.parent.mkdir(parents=True, exist_ok=True)
current = plistlib.loads(prefs.read_bytes()) if prefs.exists() else {}
current["RexAndTeddy.story.progress.v3"] = (fixtures / "progress.json").read_bytes()
current["RexAndTeddy.story.checkpoints.v1"] = (fixtures / "checkpoints.json").read_bytes()
with tempfile.NamedTemporaryFile(dir=prefs.parent, delete=False) as handle:
    handle.write(plistlib.dumps(current, fmt=plistlib.FMT_BINARY))
    name = handle.name
Path(name).replace(prefs)
print("Fictional checkpoint and chapter progress fixture installed on scratch simulator.")
