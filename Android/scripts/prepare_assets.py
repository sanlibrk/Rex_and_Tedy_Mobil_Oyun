"""Use original Build 5 art and localization verbatim; no replacement assets."""
from pathlib import Path
import json,re,shutil
root=Path(__file__).resolve().parents[2]
app=root/"Android/app/src/main"
art=app/"assets/art"
lang=app/"assets/lang"
art.mkdir(parents=True,exist_ok=True)
lang.mkdir(parents=True,exist_ok=True)
for folder in (root/"Apple/Assets.xcassets").glob("*.imageset"):
    for image in folder.iterdir():
        if image.suffix in (".png",".jpg"):
            shutil.copyfile(image,art/image.name)
for folder in (root/"Apple/Resources").glob("*.lproj"):
    data={}
    for p in folder.glob("*.strings"):
        source=p.read_text(encoding="utf-8-sig")
        for m in re.finditer(r'"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;',source,re.S):
            k,v=m.groups()
            data[json.loads('"'+k+'"')]=json.loads('"'+v+'"')
    assert "mode.story" in data
    (lang/(folder.stem+".json")).write_text(json.dumps(data,ensure_ascii=False),encoding="utf8")
assert len(list(lang.glob("*.json")))==8
icon=app/"res/mipmap-xxxhdpi/ic_launcher.png"
icon.parent.mkdir(parents=True,exist_ok=True)
shutil.copyfile(root/"Apple/Assets.xcassets/AppIcon.appiconset/app-icon.png",icon)
print("Build 5: 8 localizations, original art copied")
