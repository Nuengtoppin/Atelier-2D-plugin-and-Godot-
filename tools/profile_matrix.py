"""Temporary source probes for isolated Godot 4.7 profile runs. Never patch an artist project."""
import argparse
from pathlib import Path
import os
import re
import subprocess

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


def instrument(work):
    if (work / ".git").exists() or work.resolve() == base:
        raise ValueError("Use only a disposable profiling project")
    for path, probes in PROBES.items():
        target = work / "addons/atelier" / path
        code = target.read_text(encoding="utf-8")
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
        target.write_text(code, encoding="utf-8", newline="\n")


def profile(work, out, env, godot, position, editor=False, window_input=False):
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
    log = out / ("editor.log" if editor else "runtime.log")
    with log.open("wb") as stream:
        result = subprocess.run(args, cwd=work, stdout=stream, stderr=subprocess.STDOUT, env=env,
                                creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0,
                                timeout=300)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    for line in lines:
        if line.startswith(("BENCH ", "UI ", "SCENE ", "PASS ", "MESH ", "DEVICE ")):
            print(line, flush=True)
    expected = 7 if editor else 5
    if (result.returncode or sum(line.startswith("BENCH ") for line in lines) != expected
            or (editor and not any(line.startswith("UI ") for line in lines))
            or not any(line.startswith("PASS ") for line in lines)
            or any(re.match(r"^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Assertion failed)\b", s) for s in lines)):
        raise RuntimeError(f"Check {log}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new directory outside the project")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--position", default="0,0")
    parser.add_argument("--window-input", action="store_true", help="send editor events through Input instead of Control")
    opt = parser.parse_args()
    if not re.fullmatch(r"-?\d+,-?\d+", opt.position):
        parser.error("Expected --position=x,y")
    out = opt.out.resolve()
    work, env = prepare_project(out)
    instrument(work)
    with (out / "import.log").open("wb") as stream:
        subprocess.run([opt.godot, "--headless", "--path", str(work), "--import"],
                       cwd=work, env=env, stdout=stream, stderr=subprocess.STDOUT,
                       timeout=270, check=True)
    errors = re.compile(r"^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Assertion failed)\b", re.M)
    if errors.search((out / "import.log").read_text(encoding="utf-8", errors="replace")):
        raise RuntimeError(f"Check {out / 'import.log'}")
    profile(work, out, env, opt.godot, opt.position)
    profile(work, out, env, opt.godot, opt.position, editor=True, window_input=opt.window_input)


if __name__ == "__main__":
    main()
