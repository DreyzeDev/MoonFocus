#!/usr/bin/env python3
"""Export XCTAttachment screenshots from an .xcresult as JPEGs (one per unique name).
Never aborts on a single bad image; everything it does is printed so shots.log explains gaps."""
import json, os, re, shutil, subprocess, sys

xcresult, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
r = subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", xcresult, "--output-path", out],
                   capture_output=True, text=True)
print("export rc", r.returncode, r.stderr[-500:], flush=True)
manifest = json.load(open(os.path.join(out, "manifest.json")))
seen = set()
for test in manifest:
    atts = test.get("attachments", [])
    print("test", test.get("testIdentifier"), "attachments", len(atts), flush=True)
    for att in atts:
        name = att.get("suggestedHumanReadableName") or att["exportedFileName"]
        base = re.sub(r"_\d+_[0-9A-Fa-f-]{36}.*$", "", name)
        if base in seen:
            continue
        seen.add(base)
        src = os.path.join(out, att["exportedFileName"])
        dst = os.path.join(out, base + ".jpg")
        res = subprocess.run(["sips", "-Z", "900", "-s", "format", "jpeg", "-s", "formatOptions", "70", src, "--out", dst],
                             capture_output=True, text=True)
        if res.returncode != 0 or not os.path.exists(dst):
            print("sips failed for", base, res.stderr[-200:], flush=True)
            ext = os.path.splitext(src)[1] or ".png"
            shutil.copy(src, os.path.join(out, base + ext))
        else:
            print("ok", base, flush=True)
