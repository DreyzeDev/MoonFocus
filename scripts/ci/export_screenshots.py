#!/usr/bin/env python3
"""Export XCTAttachment screenshots from an .xcresult and print them as base64 JPEGs in the CI log,
so they can be read back from the job log (artifact downloads aren't always reachable)."""
import base64, json, os, subprocess, sys, glob

xcresult, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", xcresult, "--output-path", out], check=True)
manifest = json.load(open(os.path.join(out, "manifest.json")))
print("manifest tests:", [(t.get("testIdentifier"), len(t.get("attachments", []))) for t in manifest], flush=True)
items = []
for test in manifest:
    for att in test.get("attachments", []):
        items.append((att.get("suggestedHumanReadableName") or att["exportedFileName"], att["exportedFileName"]))
seen = set()
for name, fname in items:
    import re
    base = re.sub(r"_\d+_[0-9A-Fa-f-]{36}.*$", "", name)
    if base in seen: continue
    seen.add(base)
    src = os.path.join(out, fname)
    dst = os.path.join(out, base + ".jpg")
    subprocess.run(["sips", "-Z", "760", "-s", "format", "jpeg", "-s", "formatOptions", "55", src, "--out", dst],
                   check=True, stdout=subprocess.DEVNULL)
    print("@@SHOT", base, flush=True)
    print(base64.b64encode(open(dst, "rb").read()).decode(), flush=True)
    print("@@END", flush=True)
