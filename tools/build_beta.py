"""Build the two release candidates locally with Python 3.10+ and the standard library."""
from __future__ import annotations

import hashlib
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "dist" / "candidate"
ADDON = "addons/atelier"
PROJECT_FILES = (
    "project.godot", "Workshop.tscn", "LICENSE", "README.md",
    "examples/Mole/Studio.tscn", "examples/Mole/Mole.tscn", "examples/Mole/Playground.tscn",
    "examples/Mole/playground.gd", "examples/Mole/playground.gd.uid",
    "examples/Tie/Tie.tscn", "examples/Tie/import06_tie_revised.svg",
    "examples/Sleeve/PoseSleeveDemo.tscn", "samples/sleeve.svg", "samples/sleeve_motif.svg",
    "docs/.gdignore", "docs/architecture.md", "docs/README.md", "docs/INSTALL.md", "docs/beta-tests.md",
    "docs/structure.md", "docs/tools.md", "docs/limitations.md", "docs/release-notes.md", "docs/releasing.md",
    "docs/screenshots/beta-tie.png", "docs/screenshots/beta-mole.png",
    "docs/screenshots/beta-playground.png",
)


def data(name: str) -> bytes:
    path = ROOT / name
    if not path.resolve().is_relative_to(ROOT) or not path.is_file():
        raise ValueError(f"Missing file or path outside project: {name}")
    content = path.read_bytes()
    if name.endswith((".gd", ".uid", ".tscn", ".tres", ".cfg", ".md", ".godot", ".svg")):
        content = content.replace(b"\r\n", b"\n")
    return content


def write_zip(path: Path, contents: dict[str, bytes]) -> str:
    with ZipFile(path, "w") as archive:
        for name, payload in sorted(contents.items()):
            # A fixed timestamp, entry order and attributes keep rebuilds reproducible.
            info = ZipInfo(name, date_time=(2026, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            archive.writestr(info, payload, compress_type=ZIP_DEFLATED, compresslevel=9)
    with ZipFile(path) as archive:
        if archive.testzip() is not None or set(archive.namelist()) != set(contents):
            raise ValueError(f"Failed to verify {path}")
    print(f"{path.name}  {len(contents)} files  {path.stat().st_size} bytes")
    return f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.name}\n"


def main() -> None:
    cfg = data(f"{ADDON}/plugin.cfg").decode("utf-8")
    match = re.search(r'^version="(\d+\.\d+\.\d+(?:-(?:beta|rc)\.\d+)?)"$', cfg, re.MULTILINE)
    if not match:
        raise ValueError("Expected X.Y.Z, X.Y.Z-beta.N or X.Y.Z-rc.N")
    version = match.group(1)
    for name in ("README.md", "docs/release-notes.md"):
        if version not in data(name).decode("utf-8"):
            raise ValueError(f"Update {name} for {version} first")
    addon = {}
    for folder in ("editor", "runtime"):
        for path in (ROOT / ADDON / folder).rglob("*"):
            if path.is_file() and path.name.endswith((".gd", ".gd.uid", ".tres")):
                key = path.relative_to(ROOT).as_posix()
                addon[key] = data(key)
    # The approved toolbar icons are embedded path geometry. Their upstream
    # MIT attribution must be bundled with both plugin and example project.
    tabler_notice = f"{ADDON}/editor/TABLER-LICENSE.txt"
    addon[tabler_notice] = data(tabler_notice)
    for file in ("plugin.cfg", "plugin.gd", "plugin.gd.uid"):
        addon[f"{ADDON}/{file}"] = data(f"{ADDON}/{file}")
    for name in addon:
        if name.endswith(".gd") and name + ".uid" not in addon:
            raise ValueError(f"Missing .uid for {name}. Import once in Godot.")
    plugin = {**addon, "INSTALL.md": data("docs/INSTALL.md"), f"{ADDON}/LICENSE": data("LICENSE")}
    project = {**addon, **{name: data(name) for name in PROJECT_FILES}}
    # Use a separate user:// folder for the packaged project.
    project["project.godot"] = re.sub(
        rb'^(config/name|project/assembly_name)="[^"]*"$',
        rb'\1="Atelier 2D Beta Test Project"', project["project.godot"], flags=re.MULTILINE)
    for name, payload in project.items():
        if name.endswith((".tscn", ".tres")):
            for dep in re.findall(rb'res://([^"\r\n]+)', payload):
                if dep.decode("utf-8") not in project:
                    raise ValueError(f"Missing dependency in {name}: {dep!r}")
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT.parent / ".gdignore").touch()
    checksums = []
    for kind, contents in (("plugin", plugin), ("test-project", project)):
        path = OUT / f"Atelier2D-{version}-{kind}.zip"
        checksums.append(write_zip(path, contents))
    (OUT / "SHA256SUMS.txt").write_bytes("".join(checksums).encode("ascii"))


if __name__ == "__main__":
    main()
