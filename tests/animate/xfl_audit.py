"""Strict read-only XFL directory audit, not a renderer/converter.

Usage: python xfl_audit.py path/to/uncompressed/project.xfl
       python xfl_audit.py path/to/uncompressed/folder
Only reads DOMDocument.xml and reports selected frame/layers. Never reads
binary FLA, external assets or linked library files, or modifies a project.
"""
from pathlib import Path
import argparse
import collections
import json
import re
import xml.etree.ElementTree as ET

LIMIT = 16 * 1024 * 1024

def tag(n):
    return n.tag.rsplit("}", 1)[-1]

def children(n, label):
    return [c for c in n if tag(c) == label]

def audit(path, frame=0):
    path = Path(path)
    if path.suffix.lower() == ".fla":
        raise ValueError("Packed FLA not accepted; Save As uncompressed XFL first.")
    if path.is_file():
        if path.name != "DOMDocument.xml" and path.suffix.lower() != ".xfl":
            raise ValueError("Choose the XFL marker or DOMDocument.xml.")
        path = path.parent
    doc = path / "DOMDocument.xml"
    if not doc.is_file():
        raise ValueError("DOMDocument.xml missing. Select the full uncompressed project folder.")
    if doc.stat().st_size > LIMIT:
        raise ValueError("Main XML exceeds diagnostic size limit.")
    b = doc.read_bytes()
    if re.search(br"<!\s*(DOCTYPE|ENTITY)", b, re.I) or b"\x00" in b:
        raise ValueError("Only ordinary UTF-8 XML without custom entities is accepted.")
    root = ET.fromstring(b)
    if tag(root) != "DOMDocument":
        raise ValueError("Expected DOMDocument root.")
    report = {"kind": "xfl-read-only", "frame": frame, "timelines": [], "warnings": [],
              "geometry_converted": False}
    for tlc in children(root, "timelines"):
        for tl in children(tlc, "DOMTimeline"):
            rows = []
            for lc in children(tl, "layers"):
                for layer in children(lc, "DOMLayer"):
                    row = {"index": len(rows), "name": layer.get("name", ""),
                           "type": layer.get("layerType", "normal"),
                           "source_parent_layer_index": layer.get("parentLayerIndex"),
                           "visible": layer.get("visible", "true"),
                           "active": False, "elements": {}}
                    for fc in children(layer, "frames"):
                        for fr in children(fc, "DOMFrame"):
                            start = int(fr.get("index", "0"))
                            duration = int(fr.get("duration", "1"))
                            if start <= frame < start + duration:
                                row["active"] = True
                                count = collections.Counter()
                                for ec in children(fr, "elements"):
                                    for element in ec:
                                        count[tag(element)] += 1
                                row["elements"] = dict(count)
                                if fr.get("tweenType", "none") != "none":
                                    row["tween"] = fr.get("tweenType")
                    rows.append(row)
            report["timelines"].append({"name": tl.get("name", ""), "layers": rows})
    if not report["timelines"]:
        report["warnings"].append("No top-level timeline found.")
    for tl in report["timelines"]:
        names = collections.Counter(row["name"] for row in tl["layers"])
        if any(v > 1 for v in names.values()):
            report["warnings"].append(f"Duplicate names in {tl['name']!r}; names are not stable shape IDs.")
        for row in tl["layers"]:
            if set(row["elements"]) - {"DOMShape", "DOMGroup"}:
                report["warnings"].append(f"{row['name']!r}: symbols/media need explicit conversion.")
            if row["type"] not in ("normal", "folder"):
                report["warnings"].append(f"{row['name']!r}: special layer type {row['type']!r}.")
            if row.get("tween"):
                report["warnings"].append(f"{row['name']!r}: tween data is not interpreted.")
    report["warnings"].append("Layer names/indexes are descriptive, not correspondence IDs. Shape edge streams and library symbols are not converted.")
    return report

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("path")
    parser.add_argument("--frame", type=int, default=0, help="zero-based source frame")
    args = parser.parse_args()
    if args.frame < 0:
        parser.error("Frame must be nonnegative.")
    try:
        print(json.dumps(audit(args.path, args.frame), ensure_ascii=False, indent=2))
    except (ValueError, OSError, ET.ParseError) as exc:
        parser.exit(2, f"XFL audit: {exc}\n")

if __name__ == "__main__":
    main()
