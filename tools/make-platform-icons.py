"""Generate deterministic packaging variants using only existing original game art."""
from pathlib import Path
from PIL import Image, ImageOps, ImageDraw
import json
import math
ROOT = Path(__file__).resolve().parents[1]
APPLE = ROOT / "Apple"
SOURCE = APPLE / "Assets.xcassets"
INFO = {"author": "xcode", "version": 1}


def metadata(path, **data):
    path.mkdir(parents=True, exist_ok=True)
    (path / "Contents.json").write_text(json.dumps({**data, "info": INFO}, indent=2) + "\n")


def save(image, path):
    image.save(path, optimize=True)


mac = APPLE / "Platform/MacAssets.xcassets"
metadata(mac)
icon = mac / "MacAppIcon.appiconset"
icon.mkdir(exist_ok=True)
original = Image.open(SOURCE / "AppIcon.appiconset/app-icon.png").convert("RGB")
entries = []
for points in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        name = f"icon-{points}-{scale}x.png"
        px = points * scale
        save(original.resize((px, px), Image.Resampling.LANCZOS), icon / name)
        entries.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{points}x{points}"})
metadata(icon, images=entries)

tv = APPLE / "TV/TVAssets.xcassets"
metadata(tv)
brand = tv / "TVBrand.brandassets"
metadata(brand, assets=[
    {"idiom": "tv", "filename": "Large.imagestack", "role": "primary-app-icon", "size": "1280x768"},
    {"idiom": "tv", "filename": "Small.imagestack", "role": "primary-app-icon", "size": "400x240"},
    {"idiom": "tv", "filename": "TopShelf.imageset", "role": "top-shelf-image", "size": "1920x720"},
    {"idiom": "tv", "filename": "TopShelfWide.imageset", "role": "top-shelf-image-wide", "size": "2320x720"},
])
rex = Image.open(SOURCE / "Rex.imageset/rex.png").convert("RGBA")
teddy = Image.open(SOURCE / "Teddy.imageset/teddy.png").convert("RGBA")
rex = rex.crop(rex.getbbox())
teddy = teddy.crop(teddy.getbbox())
backdrop = Image.open(SOURCE / "MainMenuBackdrop.imageset/main-menu.jpg").convert("RGB")

def layers(w, h):
    bg = ImageOps.fit(backdrop, (w,h), method=Image.Resampling.LANCZOS)
    bg = Image.blend(bg, Image.new("RGB", (w,h),(20,33,50)), .58)
    light = Image.new("RGBA",(w,h)); d = ImageDraw.Draw(light)
    cx, cy, rad = w*.5, h*.48, h*.29
    d.ellipse((cx-rad,cy-rad,cx+rad,cy+rad), fill=(242,197,104,145))
    for x,y in [(0.23,0.22),(0.76,0.24),(0.32,0.15),(0.68,0.14)]:
        r=h*.023;cx=x*w;cy=y*h
        d.polygon([(cx,cy-r),(cx+r*.32,cy-r*.32),(cx+r,cy),(cx+r*.32,cy+r*.32),(cx,cy+r),(cx-r*.32,cy+r*.32),(cx-r,cy),(cx-r*.32,cy-r*.32)],fill=(255,230,167,255))
    fg = Image.new("RGBA",(w,h))
    for src,cx in [(rex,w*.37),(teddy,w*.68)]:
        s=min(h*.63/src.height, w*.38/src.width)
        bounded=src.resize((round(src.width*s),round(src.height*s)),Image.Resampling.LANCZOS)
        fg.alpha_composite(bounded,(round(cx-bounded.width/2),round(h*.81-bounded.height)))
    return [fg,light,bg]

for name, sizes in [('Large',[(1280,768,1)]),('Small',[(400,240,1),(800,480,2)])]:
    stack = brand/(name+'.imagestack')
    layernames=["Front","Glow","Background"]
    metadata(stack,layers=[{"filename":s+".imagestacklayer"} for s in layernames])
    for index, lname in enumerate(layernames):
        layer = stack / (lname+".imagestacklayer")
        metadata(layer)
        image_set=layer/"Content.imageset"
        image_set.mkdir(exist_ok=True)
        images=[]
        for w,h,scale in sizes:
            fn=f"layer-{scale}x.png"
            save(layers(w,h)[index],image_set/fn)
            images.append({"filename":fn,"idiom":"tv","scale":f"{scale}x"})
        metadata(image_set,images=images)

for name,width in [('TopShelf',1920),('TopShelfWide',2320)]:
    folder=brand/(name+'.imageset');folder.mkdir(exist_ok=True)
    scaled=[]
    for scale in (1,2):
        w,h=width*scale,720*scale
        result=ImageOps.fit(backdrop,(w,h),method=Image.Resampling.LANCZOS)
        result=Image.blend(result,Image.new("RGB",(w,h),(13,26,40)),.25)
        fn=f"shelf-{scale}x.jpg"
        result.save(folder/fn,quality=88,optimize=True,subsampling=0)
        scaled.append({"filename":fn,"idiom":"tv","scale":f"{scale}x"})
    metadata(folder,images=scaled)
