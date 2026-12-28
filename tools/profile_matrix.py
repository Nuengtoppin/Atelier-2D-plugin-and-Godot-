"""Temporary source probes for isolated Godot 4.7 profile runs. Never patch an artist project."""
import argparse
from contextlib import contextmanager
from pathlib import Path
import os
import re
import subprocess

if __package__:
    from .run_checks import base, prepare_project
else:
    from run_checks import base, prepare_project

PROBES = {
    "runtime/art.gd": [
        ("render_to", "sink,record_overlay", "render", False),
        ("_can_refine_layer", "", "contour", True),
        ("_rendered_contour", "shape,marks,screen_xf,allow_refine", "contour", True),
        ("_process", "delta", "tick", False),
        ("refresh_values", "", "parameters", False),
    ],
    "runtime/parameter.gd": [("source_map", "figure", "sources", True)],
    "runtime/screen_renderer.gd": [("fringe_mesh", "points,c,winding,feather,limit_turns", "fringe", True)],
    "runtime/profile_mesh.gd": [("build", "s,path,material,cut", "mesh", True)],
    "editor/edit_screen.gd": [("refresh", "", "refresh", False)],
    "editor/edit_canvas.gd": [("_draw", "", "canvas", False)],
}


def disposable(work):
    work = work.resolve()
    if (work / ".git").exists() or work == base or base in work.parents:
        raise ValueError("Use only a disposable profiling project outside the checkout")
    return work


@contextmanager
def historical_sources(work, commit):
    """Use one temporary project and the same harness for both revisions."""
    work = disposable(work)
    if not re.fullmatch(r"[a-fA-F0-9]{7,40}", commit):
        raise ValueError("Expected a trusted local commit hash")

    def git(*args):
        return subprocess.check_output(["git", *args], cwd=base)

    reference = git("rev-parse", "--verify", commit + "^{commit}").decode().strip()
    changes = git("diff", "--no-renames", "--name-only", "-z", reference, "--",
                  "addons/atelier", "examples", "project.godot", "Workshop.tscn", "samples")
    paths = {Path(p.decode()) for p in changes.split(b"\0") if p}
    if any(not p.name.endswith((".gd", ".gd.uid")) for p in paths):
        raise ValueError("The reference must use the same scenes, resources, inputs and project settings")
    paths.update(Path("addons/atelier") / path for path in PROBES)
    originals = {}
    try:
        for path in sorted(paths):
            target = (work / path).resolve()
            if not target.is_relative_to(work) or not target.parent.is_dir():
                raise ValueError(f"Incompatible reference path {path}")
            originals[target] = target.read_bytes() if target.exists() else None
            if git("ls-tree", "-z", reference, "--", path.as_posix()):
                target.write_bytes(git("show", f"{reference}:{path.as_posix()}"))
            else:
                target.unlink(missing_ok=True)
        yield reference
    finally:
        for target, content in originals.items():
            if content is None:
                target.unlink(missing_ok=True)
            else:
                target.write_bytes(content)


def instrument_code(path, code):
    probes = PROBES[path]
    if path == "runtime/art.gd" and "func _rendered_contour(" not in code:
        # Earlier versions did the shared guide checks inside every path.
        probes = [p for p in probes if p[2] != "contour"]
        probes.append(("rendered_contour", "shape,marks,screen_xf", "contour", True))
    code += '\nconst _Meter = preload("res://tests/godot/profile_meter.gd")\n'
    for method, args, metric, returns in probes:
        pattern = rf"^(?:static )?func {method}\(.*$"
        signature, = re.findall(pattern, code, re.MULTILINE)
        call = f"_timed_{method}({args})"
        wrapper = [signature, "\tvar started := Time.get_ticks_usec()",
                   "\t" + ("var measured = " if returns else "") + call,
                   f"\t_Meter.{metric} += Time.get_ticks_usec() - started"]
        if method == "render_to":
            wrapper.append("\t_Meter.shapes += 1")
        if returns:
            wrapper.append("\treturn measured")
        wrapper.extend(["", signature.replace(f"func {method}(", f"func _timed_{method}(")])
        code = code.replace(signature, "\n".join(wrapper))
    if path.endswith("screen_renderer.gd"):
        lines = []
        for n, line in enumerate(code.splitlines()):
            statement = line.lstrip()
            if not statement.startswith(("item.draw_", "RenderingServer.canvas_item_add_")):
                lines.append(line)
                continue
            indent = line[:len(line) - len(statement)]
            lines.extend([f"{indent}var dispatch_{n} := Time.get_ticks_usec()", line,
                          f"{indent}_Meter.submit += Time.get_ticks_usec() - dispatch_{n}"])
            if not statement.startswith("item.draw_set_transform"):
                lines.append(f"{indent}_Meter.calls += 1")
            if statement.startswith("RenderingServer.canvas_item_add_triangle_array"):
                indices = statement.split(",")[1].strip()
                lines.append(f"{indent}_Meter.triangles += {indices}.size() / 3")
        code = "\n".join(lines) + "\n"
    return code


def instrument(work):
    work = disposable(work)
    for path in PROBES:
        target = work / "addons/atelier" / path
        code = target.read_text(encoding="utf-8")
        code = instrument_code(path, code)
        target.write_text(code, encoding="utf-8", newline="\n")


def read_frames(path):
    frames = {}
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("FRAME "):
            _, label, signature = line.split(" ", 2)
            if label in frames or not re.match(r"[0-9a-f]{64} ", signature):
                raise ValueError(f"Invalid frame {label} in {path}")
            frames[label] = signature
    return frames


def compare_frames(before, current, expected):
    reference, result = read_frames(before), read_frames(current)
    for path, frames in ((before, reference), (current, result)):
        if len(frames) != expected:
            raise RuntimeError(f"Expected {expected} frames in {path}, got {len(frames)}")
    errors = sorted(k for k in reference.keys() | result.keys() if reference.get(k) != result.get(k))
    if errors:
        raise RuntimeError(f"Frame mismatch in {current}: {', '.join(errors)}")
    print(f"{current.name}: {expected} matching frames", flush=True)


def profile(work, out, env, godot, position, editor=False, window_input=False, frames=False):
    args = [godot, "--path", str(work), "--rendering-method", "gl_compatibility", "--windowed",
            "--single-window", "--position", position, "--resolution", "1920x1080",
            "--disable-vsync", "--audio-driver", "Dummy", "--language", "en", "--quit-after", "2600"]
    if editor:
        for name in ("editor_layout.cfg", "project_metadata.cfg"):
            (work / ".godot/editor" / name).unlink(missing_ok=True)
        args += ["--editor", "res://examples/Willow/Studio.tscn", "--", "--atelier-profile-check", f"--atelier-test-position={position}"]
        if window_input:
            args.append("--window-input")
    else:
        args += ["--fixed-fps", "60", "--script", "res://tests/godot/profile_runtime.gd"]
    name = "editor" if editor else "runtime"
    if frames:
        if not editor:
            args.append("--")
        args.append("--compare-frames")
        name += "-frames"
    log = out / (name + ".log")
    with log.open("wb") as stream:
        result = subprocess.run(args, cwd=work, stdout=stream, stderr=subprocess.STDOUT, env=env,
                                creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
                                timeout=300)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    for line in lines:
        if line.startswith(("BENCH ", "UI ", "SCENE ", "PASS ", "MESH ", "DEVICE ")):
            print(line, flush=True)
    expected = 0 if frames else (7 if editor else 5)
    if (result.returncode or sum(line.startswith("BENCH ") for line in lines) != expected
            or (editor and not frames and not any(line.startswith("UI ") for line in lines))
            or not any(line.startswith("PASS ") for line in lines)
            or any(re.match(r"^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Assertion failed|Unicode parsing error)\b", s) for s in lines)):
        raise RuntimeError(f"Check {log}")


def collect(work, out, env, godot, position, window_input, frames=False):
    if not frames:
        instrument(work)
    log = out / ("import-frames.log" if frames else "import.log")
    with log.open("wb") as stream:
        subprocess.run([godot, "--headless", "--path", str(work), "--import"],
                       cwd=work, env=env, stdout=stream, stderr=subprocess.STDOUT,
                       timeout=270, check=True)
    errors = re.compile(r"^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Assertion failed|Unicode parsing error)\b", re.M)
    if errors.search(log.read_text(encoding="utf-8", errors="replace")):
        raise RuntimeError(f"Check {log}")
    profile(work, out, env, godot, position, frames=frames)
    profile(work, out, env, godot, position, editor=True, window_input=window_input, frames=frames)


def conditions(path):
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    return [s for s in lines if s.startswith(("Godot Engine ", "OpenGL API ", "DEVICE ", "SCENE ", "MESH "))]


def compare(work, out, env, godot, position, window_input, against, frames):
    before = out / "before"
    before.mkdir()
    with historical_sources(work, against) as reference:
        print("Profiling reference", reference, flush=True)
        (before / "commit.txt").write_text(reference + "\n", encoding="ascii")
        if frames:
            collect(work, before, env, godot, position, window_input, frames=True)
        collect(work, before, env, godot, position, window_input)
    print("Profiling current sources", flush=True)
    if frames:
        collect(work, out, env, godot, position, window_input, frames=True)
        for name, count in (("runtime-frames.log", 84), ("editor-frames.log", 42)):
            compare_frames(before / name, out / name, count)
    collect(work, out, env, godot, position, window_input)
    for name in ("runtime.log", "editor.log"):
        if conditions(before / name) != conditions(out / name):
            raise RuntimeError(f"Different benchmark conditions in {name}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new directory outside the project")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--position", default="0,0")
    parser.add_argument("--window-input", action="store_true", help="send editor events through Input instead of Control")
    parser.add_argument("--against", help="trusted local commit hash with identical scenes and compatible APIs")
    parser.add_argument("--compare-frames", action="store_true", help="compare uninstrumented GPU frames with --against")
    opt = parser.parse_args()
    if opt.compare_frames and not opt.against:
        parser.error("--compare-frames requires --against")
    if not re.fullmatch(r"-?\d+,-?\d+", opt.position):
        parser.error("Expected --position=x,y")
    out = opt.out.resolve()
    work, env = prepare_project(out)
    if opt.against:
        compare(work, out, env, opt.godot, opt.position, opt.window_input, opt.against, opt.compare_frames)
    else:
        collect(work, out, env, opt.godot, opt.position, opt.window_input)


if __name__ == "__main__":
    main()
