"""Drive real Android native widgets and record visual evidence via ADB."""
import subprocess,time,re,xml.etree.ElementTree as ET
from pathlib import Path
out=Path("Android/test-output")
out.mkdir(parents=True,exist_ok=True)
def adb(*args):
    return subprocess.check_output(["adb",*args],stderr=subprocess.STDOUT)
def dump(name=None):
    adb("shell","uiautomator","dump","/sdcard/rex-step.xml")
    raw=adb("shell","cat","/sdcard/rex-step.xml")
    if name:
        (out/(name+".xml")).write_bytes(raw)
        (out/(name+".png")).write_bytes(adb("exec-out","screencap","-p"))
    return ET.fromstring(raw)
def target(label,timeout=15):
    until=time.monotonic()+timeout
    while time.monotonic()<until:
        root=dump()
        for n in root.iter("node"):
            if n.get("text")==label or n.get("content-desc")==label:
                values=list(map(int,re.findall(r"\d+",n.get("bounds",""))))
                if len(values)==4:return ((values[0]+values[2])//2,(values[1]+values[3])//2)
        time.sleep(.3)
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
dump("endless-playing")
target("Run finished",timeout=60)
result=nodes(dump("endless-result"))
(out/"gfxinfo.txt").write_bytes(adb("shell","dumpsys","gfxinfo","com.sanlibrk.rexandteddy","framestats"))
assert "Personal best" in result,result
tap("Exit to menu")
target("Story")
adb("shell","am","force-stop","com.sanlibrk.rexandteddy")
adb("shell","am","start","-W","-n","com.sanlibrk.rexandteddy/.MainActivity")
target("Story")
persisted=nodes(dump("menu-relaunch"))
assert re.search(r"Rex:\s*[1-9]\d*",persisted),persisted
print("Actual native UI story controls, pause/audio, endless death/exit and relaunch record passed.")
