"""Build two reproducible release ZIPs from a committed Git tree (Python 3.10+)."""
from __future__ import annotations

import argparse
import hashlib
from io import BytesIO
from pathlib import Path
import re
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = "addons/atelier/"
PROJECT_ROOT_FILES = {"project.godot", "Workshop.tscn", "LICENSE", "README.md", "CONTRIBUTING.md"}
PROJECT_FOLDERS = ("examples/", "samples/", "docs/")


def committed_files(ref: str) -> tuple[str, dict[str, bytes]]:
    """Never include working-tree edits, local photos, caches or untracked assets."""
    commit = subprocess.check_output(["git", "rev-parse", "--verify", f"{ref}^{{commit}}"], cwd=ROOT, text=True).strip()
    archive = subprocess.check_output(["git", "archive", "--format=zip", commit], cwd=ROOT)
    with ZipFile(BytesIO(archive)) as source:
        files = {item.filename: source.read(item) for item in source.infolist() if not item.is_dir()}
    return commit, files


def write_zip(path: Path, contents: dict[str, bytes]) -> str:
    with ZipFile(path, "w") as archive:
        for name, payload in sorted(contents.items()):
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
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ref", default="HEAD", help="tested commit, tag or branch (committed content only)")
    parser.add_argument("--out", type=Path, default=ROOT / "dist" / "candidate")
    opt = parser.parse_args()
    commit, files = committed_files(opt.ref)
    cfg = files[f"{ADDON}plugin.cfg"].decode("utf-8")
    match = re.search(r'^version="(\d+\.\d+\.\d+(?:-(?:alpha|beta|rc)\.\d+)?)"$', cfg, re.MULTILINE)
    if not match:
        raise ValueError("Expected X.Y.Z or X.Y.Z-(alpha|beta|rc).N")
    version = match.group(1)
    for name in ("README.md", "docs/release-notes.md"):
        if version not in files[name].decode("utf-8"):
            raise ValueError(f"Update {name} for {version} first")
    addon = {name: payload for name, payload in files.items() if name.startswith(ADDON)}
    for name in addon:
        if name.endswith(".gd") and name + ".uid" not in addon:
            raise ValueError(f"Missing committed .uid for {name}.")
    plugin = {**addon, "INSTALL.md": files["docs/INSTALL.md"], f"{ADDON}LICENSE": files["LICENSE"]}
    project = {**addon, **{name: payload for name, payload in files.items()
                          if name in PROJECT_ROOT_FILES or name.startswith(PROJECT_FOLDERS)}}
    missing = PROJECT_ROOT_FILES - project.keys()
    if missing:
        raise ValueError(f"Missing committed project files: {sorted(missing)}")
    # Use separate user:// data for the packaged project, without changing the source scene.
    project["project.godot"] = re.sub(
        rb'^(config/name|project/assembly_name)="[^"\r\n]*"$',
        rb'\1="Atelier 2D Test Project"', project["project.godot"], flags=re.MULTILINE)
    for name, payload in project.items():
        if name.endswith((".tscn", ".tres")):
            for dep in re.findall(rb'"res://([^"\r\n]+)"', payload):
                if dep.decode("utf-8") not in project:
                    raise ValueError(f"Missing dependency in {name}: {dep!r}")
    out = opt.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    if out == (ROOT / "dist" / "candidate").resolve():
        (out.parent / ".gdignore").touch()
    checksums = []
    for kind, contents in (("plugin", plugin), ("test-project", project)):
        path = out / f"Atelier2D-{version}-{kind}.zip"
        checksums.append(write_zip(path, contents))
    (out / "SHA256SUMS.txt").write_bytes("".join(checksums).encode("ascii"))
    print(f"Commit: {commit}")


if __name__ == "__main__":
    main()
