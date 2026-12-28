"""Check source paths before testing or packaging. Run with Python 3.10+."""
from graphlib import CycleError, TopologicalSorter
from pathlib import Path
import posixpath
import re
import sys
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parents[1]
ROOT_FILES = {"README.md", "LICENSE", ".gitattributes", ".gitignore", "project.godot", "Workshop.tscn"}
FOLDERS = {"addons", "examples", "samples", "docs", "tools"}
OPTIONAL = {"tests", "dist", "Documentation"}
REPOSITORY = {".github", "CONTRIBUTING.md"}
LOCAL = {".git", ".godot", ".import", ".idea", ".vs"}
errors = []


def require(condition, message):
    if not condition:
        errors.append(message)


def check_plugin_dependencies(files):
    """Check literal GDScript references, including relative paths in the add-on."""
    graph = TopologicalSorter()
    scripts = {f for f in files if f.startswith("addons/atelier/") and f.endswith(".gd")}
    for name in sorted(scripts):
        graph.add(name)
        body = (ROOT / name).read_text(encoding="utf-8-sig")
        for raw in re.findall(r"""(?:\b(?:preload|load)\(\s*|^extends\s+)["']([^"'\n]+\.gd)["']""", body, re.M):
            path = raw.removeprefix("res://") if raw.startswith("res://") else posixpath.join(posixpath.dirname(name), raw)
            dep = posixpath.normpath(path)
            require(dep in scripts, f"{name} references missing or non-plugin script: {dep}")
            if name.startswith("addons/atelier/runtime/"):
                require(dep.startswith("addons/atelier/runtime/"), f"Runtime depends on editor: {name} -> {dep}")
            graph.add(name, dep)
    try:
        graph.prepare()
    except CycleError as error:
        errors.append("Circular plugin dependency: " + " -> ".join(error.args[1]))


def main():
    names = {path.name for path in ROOT.iterdir()}
    for missing in sorted((ROOT_FILES | FOLDERS) - names):
        errors.append(f"Missing root entry: {missing}")
    for extra in sorted(names - ROOT_FILES - FOLDERS - OPTIONAL - LOCAL - REPOSITORY):
        if not (extra.endswith(".log") and (ROOT / extra).is_file()):
            errors.append(f"Unexpected root entry: {extra}")
    for name in sorted(names & (OPTIONAL | {"docs", "tools"})):
        require((ROOT / name / ".gdignore").is_file(), f"Missing {name}/.gdignore")

    files = {f.relative_to(ROOT).as_posix() for folder in FOLDERS | {"tests"}
             for f in (ROOT / folder).rglob("*") if f.is_file()}
    files |= {f for f in ROOT_FILES | REPOSITORY if (ROOT / f).is_file()}
    files |= {f.relative_to(ROOT).as_posix() for f in (ROOT / ".github").rglob("*") if f.is_file()}
    # Compare exact spelling even on Windows, where exists() ignores case.
    public = {p for p in files if p.split("/")[0] in {"addons", "examples", "samples"}} | ROOT_FILES
    check_plugin_dependencies(files)
    uids = {}
    scenes = 0
    for name in sorted(files):
        path = ROOT / name
        if name.endswith(".gd"):
            require(name + ".uid" in files, f"Missing script UID: {name}")
        if name.endswith(".gd.uid"):
            uid = path.read_text().strip()
            require(name[:-4] in files, f"Orphan UID: {name}")
            require(uid.startswith("uid://") and uid not in uids, f"Invalid or duplicate UID: {name}, {uids.get(uid)}")
            uids[uid] = name
        if name in public and path.suffix in {".tscn", ".tres", ".gd", ".godot"}:
            body = path.read_text(encoding="utf-8-sig")
            if path.suffix == ".gd":
                deps = re.findall(r'\b(?:preload|load)\(\s*["\']res://([^"\'\n]+)["\']\s*\)', body)
            else:
                deps = re.findall(r'"res://([^"\n]+)"', body)
            for dep in set(deps):
                require(dep in public, f"{name} references missing or private file: {dep}")
            scenes += name.endswith(".tscn")
        if name in {"README.md", "CONTRIBUTING.md"} or (name.startswith("docs/") and path.suffix == ".md" and path.parent == ROOT / "docs"):
            for raw in re.findall(r'\]\(([^)]+)\)', path.read_text(encoding="utf-8")):
                link = unquote(raw.split("#")[0])
                if link and not link.startswith(("https://", "http://", "mailto:")):
                    target = (path.parent / link).resolve()
                    require(target.is_relative_to(ROOT) and target.relative_to(ROOT).as_posix() in files,
                            f"Broken link from {name}: {raw}")
    if errors:
        sys.exit("\n".join(errors))
    print(f"PASS project layout, {scenes} scenes, {len(uids)} script UIDs, resource paths and Markdown links")


if __name__ == "__main__":
    main()
