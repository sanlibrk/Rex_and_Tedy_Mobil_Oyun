import pathlib, subprocess,re,sys,shutil
sdk,out,triple,readelf=sys.argv[1:]
sdk=pathlib.Path(sdk); out=pathlib.Path(out)
system={"libc.so","libm.so","libdl.so","liblog.so","libandroid.so","libz.so","libatomic.so","libgcc.so","libpthread.so","librt.so"}
def machine(p):
    try:return subprocess.check_output([readelf,"-h",str(p)],text=True,stderr=subprocess.DEVNULL)
    except subprocess.CalledProcessError:return ""
def needed(p):
    output=subprocess.check_output([readelf,"-d",str(p)],text=True)
    return re.findall(r"Shared library: \[(.*?)\]",output)
marker="AArch64" if triple=="aarch64" else "X86-64"
queue=list(out.glob("*.so")); seen=set()
while queue:
    p=queue.pop()
    if p.name in seen:continue
    seen.add(p.name)
    for dep in needed(p):
        if dep in system or (out/dep).exists():continue
        candidate=next((x for x in sdk.rglob(dep) if marker.lower() in machine(x).lower()),None)
        if candidate is None:raise RuntimeError(f"{p.name}: missing {dep} for {triple}")
        shutil.copyfile(candidate,out/dep);queue.append(out/dep)
print("Native dependencies verified:",triple,sorted(seen))

# Android Play requires every 64-bit native LOAD segment to be 16 KiB aligned.
for so in sorted(out.glob("*.so")):
    rows=subprocess.check_output([readelf,"-lW",str(so)],text=True).splitlines()
    align=[int(r.split()[-1],16) for r in rows if r.strip().startswith("LOAD ")]
    if not align or min(align)<16384: raise RuntimeError(f"{so.name}: non-16KiB LOAD alignment {align}")
    print(f"ELF page alignment {so.name}: min={min(align)}")
