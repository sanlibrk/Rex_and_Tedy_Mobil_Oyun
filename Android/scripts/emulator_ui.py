"""Drive real Android native widgets and record visual evidence via ADB."""
import subprocess,time,re,xml.etree.ElementTree as ET,shlex
from pathlib import Path
out=Path("Android/test-output")
out.mkdir(parents=True,exist_ok=True)
def adb(*args):
    return subprocess.check_output(["adb",*args],stderr=subprocess.STDOUT,timeout=25)
def dump(name=None):
    adb("shell","rm","-f","/sdcard/rex-step.xml")
    adb("shell","uiautomator","dump","/sdcard/rex-step.xml")
    raw=adb("shell","cat","/sdcard/rex-step.xml")
    if name:
        (out/(name+".xml")).write_bytes(raw)
        (out/(name+".png")).write_bytes(adb("exec-out","screencap","-p"))
    return ET.fromstring(raw)
def target(label,timeout=30):
    until=time.monotonic()+timeout
    while time.monotonic()<until:
        try:root=dump()
        except (subprocess.CalledProcessError,subprocess.TimeoutExpired,ET.ParseError):
            time.sleep(.3);continue
        # Newly installed immersive Android apps may get this one-time OS
        # tutorial. Dismiss only this tutorial, not application dialogs.
        for n in root.iter("node"):
            if n.get("package")=="com.android.systemui" and n.get("resource-id")=="com.android.systemui:id/ok" and n.get("text","").casefold()=="got it":
                values=list(map(int,re.findall(r"\d+",n.get("bounds",""))))
                if len(values)==4:adb("shell","input","tap",str((values[0]+values[2])//2),str((values[1]+values[3])//2));time.sleep(.6)
        for n in root.iter("node"):
            if n.get("package")=="com.sanlibrk.rexandteddy" and (n.get("text","").casefold()==label.casefold() or n.get("content-desc","").casefold()==label.casefold()):
                values=list(map(int,re.findall(r"\d+",n.get("bounds",""))))
                if len(values)==4:return ((values[0]+values[2])//2,(values[1]+values[3])//2)
        time.sleep(.3)
    try:dump("failed-ui")
    except Exception:pass
    raise AssertionError("Could not reach UI control: "+label)
def tap(label):
    x,y=target(label)
    adb("shell","input","tap",str(x),str(y))
    time.sleep(.3)
def nodes(root):
    return " ".join(n.get("text","") for n in root.iter("node"))
adb("shell","am","force-stop","com.sanlibrk.rexandteddy")
adb("shell","am","start","-W","-n","com.sanlibrk.rexandteddy/.MainActivity")
target("Story")
dump("menu")
tap("Story")
level=None
for n in dump("chapters").iter("node"):
    label=n.get("text","")
    if n.get("content-desc")=="Level 1" and n.get("enabled")=="true":
        level="Level 1";break
assert level,"First chapter button"
tap(level)
target("Start the adventure")
dump("story-intro")
tap("Start the adventure")
adb("shell","dumpsys","gfxinfo","com.sanlibrk.rexandteddy","reset")
right=target("Move right")
adb("shell","input","swipe",str(right[0]),str(right[1]),str(right[0]),str(right[1]),"700")
dump("story-playing")
tap("Pause")
target("Resume")
dump("story-pause")
tap("Audio settings")
target("Music: on")
tap("Music: on")
tap("Close")
tap("Resume")
tap("Pause")
tap("Exit to menu")
target("Story")
try:
    tap("Endless Run · Rex")
except AssertionError:
    size=adb("shell","wm","size").decode()
    # Landscape display has long axis horizontally; use the active UI bounds.
    match=re.search(r"(\d+)x(\d+)",size)
    width=max(map(int,match.groups()));height=min(map(int,match.groups()))
    adb("shell","input","swipe",str(width//2),str(height*3//4),str(width//2),str(height//4),"450")
    tap("Endless Run · Rex")
tap("Start running")
(out/"endless-playing.png").write_bytes(adb("exec-out","screencap","-p"))
target("Run finished",timeout=90)
result=nodes(dump("endless-result"))
(out/"gfxinfo.txt").write_bytes(adb("shell","dumpsys","gfxinfo","com.sanlibrk.rexandteddy","framestats"))
(out/"renderer-perf.txt").write_bytes(adb("logcat","-d","-s","RexPerf:I"))
# SurfaceFlinger latency is optional on CI virtual displays. Retain actual
# display-layer data when supported; submitted-buffer throughput is separate.
try:
    layers=adb("shell","dumpsys","SurfaceFlinger","--list").decode()
    layer=next((l for l in layers.splitlines() if "SurfaceView" in l and "com.sanlibrk.rexandteddy" in l),None)
    if layer:(out/"surface-present.txt").write_bytes(adb("shell","dumpsys SurfaceFlinger --latency "+shlex.quote(layer)))
except (subprocess.CalledProcessError,subprocess.TimeoutExpired):pass
assert "Personal best" in result and "Exit to menu" in result,result
# A finished run must be persisted before the player chooses any action.
# Force-stop from the result screen itself, without entering the menu.
best_match=re.search(r"Personal best:\s*(\d+)",result)
assert best_match,best_match
expected_best=int(best_match.group(1))
adb("shell","am","force-stop","com.sanlibrk.rexandteddy")
adb("shell","am","start","-W","-n","com.sanlibrk.rexandteddy/.MainActivity")
target("Story")
persisted=nodes(dump("menu-relaunch"))
saved_match=re.search(r"Rex:\s*(\d+)",persisted)
assert saved_match and int(saved_match.group(1))==expected_best,persisted
# Exercise direct exit separately after the no-menu crash/relaunch test.
tap("Endless Run · Rex")
tap("Start running")
target("Run finished",timeout=90)
tap("Exit to menu")
target("Story")
print("Actual native UI story controls, pause/audio, endless death/exit and relaunch record passed (force-stop before menu).")
