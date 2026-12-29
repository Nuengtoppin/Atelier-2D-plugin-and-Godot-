"""Run the project's PowerShell test manifest against a disposable Godot project."""
import argparse
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import time

base = Path(__file__).resolve().parents[1]
PROJECT_PATHS = {"addons", "examples", "samples", "tests", "tools", "Workshop.tscn", "project.godot"}


def jobs(work):
    """Expand the Check, Editor and Runtime forms in RunChecks.ps1 in file order."""
    for line in (base / "tools/RunChecks.ps1").read_text(encoding="utf-8-sig").splitlines():
        if line.startswith("Check '"):
            name, args, minimum = re.fullmatch(r"Check '([^']+)' @\((.+)\) (\d+)", line.strip()).groups()
            yield name, re.findall("'([^']+)'", args), int(minimum), 0, False
        elif line.strip().startswith(("Editor ", "Runtime ")):
            if "$beforeReimport" in line:
                paths = sorted(p for p in (work / "tests/proof").glob("TieIntegrated_Run_*.tscn")
                               if '"file": "res://samples/tie.svg"' in p.read_text(encoding="utf-8"))
                if not paths:
                    raise ValueError("Missing tests/proof/TieIntegrated_Run_*.tscn with samples/tie.svg")
                line = line.split('(')[0] + 'res://' + paths[0].relative_to(work).as_posix()
            kind, name, target, minimum, *rest = shlex.split(line)
            if kind == "Runtime":
                args = ["--script", f"res://tests/godot/{target}", "--quit-after", rest[0] if rest else "1000"]
                yield name, args, int(minimum), 0, False
            else:
                defaults = ["650", "0", "res://Workshop.tscn", "$true"]
                frames, skips, scene, workshop = rest + defaults[len(rest):]
                args = ["--editor", scene, "--quit-after", frames, "--"]
                if workshop != "$false":
                    args.append("--workshop")
                yield name, args + [target], int(minimum), int(skips), True


def ignore_local_files(directory, names):
    if Path(directory) == base:
        return set(names) - PROJECT_PATHS
    return shutil.ignore_patterns(".git", ".godot", "__pycache__", "*.log", "*.tmp", "*.import",
                                  ".env", ".env.*", "export_credentials.cfg")(directory, names)


def prepare_project(out: Path):
    """Build the throwaway Godot project shared by checks and profilers."""
    out = out.resolve()
    if out == base or base in out.parents:
        raise ValueError("Use a new directory outside the original project")
    out.mkdir(parents=True, exist_ok=False)
    work = out / "project"
    shutil.copytree(base, work, ignore=ignore_local_files)
    (work / "tests/.gdignore").unlink(missing_ok=True)
    subprocess.run([sys.executable, "-B", "tests/animate/mole_fixture.py"], cwd=work, check=True)
    env = dict(os.environ, XDG_CONFIG_HOME=str(out / "config"), XDG_CACHE_HOME=str(out / "cache"),
               XDG_DATA_HOME=str(out / "data"))
    if os.name == "nt":
        for name in ("APPDATA", "LOCALAPPDATA"):
            folder = out / name
            folder.mkdir()
            env[name] = str(folder)
    return work, env


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True, help="new directory outside the project")
    parser.add_argument("--filter", default=".", help="regular expression matching suite names")
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--shard", type=int, choices=[1, 2, 3, 4], help="one of four ordered groups")
    parser.add_argument("--language", default="en")
    parser.add_argument("--gpu", action="store_true", help="use OpenGL for selected graphical checks")
    parser.add_argument("--play-willow", action="store_true", help="include LiveInk, reopen and send F5")
    parser.add_argument("--position", default="0,0", help="graphical window x,y, e.g. --position=-4000,0")
    opt = parser.parse_args()
    if opt.gpu and not re.fullmatch(r"-?\d+,-?\d+", opt.position):
        parser.error("Expected --position=x,y")
    if opt.play_willow and not opt.gpu:
        parser.error("--play-willow requires --gpu")
    if opt.gpu and opt.filter == ".":
        parser.error("Pass a targeted --filter for the graphical run")
    out = opt.out.resolve()
    work, env = prepare_project(out)
    return run_suites(opt, work, out, env)


# Later checks load scenes, parity records or native tracks produced by these
# earlier editor sessions. Keep the order from RunChecks.ps1 for every filter.
PREREQUISITES = {
    "GroupRuntime": ("Group",),
    "SharedRuntime": ("Shared",),
    "FigureXYReopen": ("FigureXY",),
    "FigureXYRuntime": ("FigureXY",),
    "PublishRuntime": ("Publish",),
    "PoseCorrectionReopen": ("PoseCorrection",),
    "PoseCorrectionRuntime": ("PoseCorrection",),
    "KeyformsReopen": ("Keyforms",),
    "KeyformsRuntime": ("KeyformsReopen",),
    "TurnVariantsRuntime": ("TurnVariants",),
    "ClipLibraryRuntime": ("ClipLibrary",),
    "AuthoringRuntime": ("AuthoringWorkspace",),
    "CanvasDockReopen": ("CanvasDock",),
    "CanvasDockMixedReopen": ("CanvasDockMixed",),
    "XYMultiReopen": ("XYMulti",),
    "XYPinReopen": ("XYPin",),
    "ParameterRangesRuntime": ("ParameterRanges",),
    "LinksRuntime": ("Links",),
    "ContactRuntime": ("Contact",),
    "MeshRuntime": ("Mesh",),
    "MeshAnchorRuntime": ("MeshAnchor",),
    "CombinedRuntime": ("Tie",),
    "TieRuntime": ("Tie",),
    "WarpLinksB2": ("RevisionEffectsRig",),
    "BezierWarpRuntime": ("BezierWarp",),
    "WholePathRuntime": ("WholePath",),
    "TemperatureB2Runtime": ("TemperatureB2",),
    "TimelineFinishRuntime": ("TimelineFinish",),
    "TimelineGroupClipboardRuntime": ("TimelineGroupClipboard",),
    "RevisionMixedImportRuntime": ("RevisionImportReport",),
    "WindowArtistReopen": ("WindowArtist",),
    "WindowArtistRuntime": ("WindowArtistReopen",),
    "PlayArtist": ("WindowArtistReopen",),
    "PlayWorkspace": ("WorkspaceActions",),
    "PlayBrush": ("Pencil",),
    "PlayRegionArtist": ("ArtistRegion",),
    "DrawingPrefs": ("DrawingHierarchy",),
    "PencilRuntime": ("Pencil",),
    "DeformUXRuntime": ("DeformUX",),
    "SeamSurfaceRuntime": ("Edit13Links", "Edit14Surface"),
    "SurfaceXYFillRuntime": ("SurfaceXYFill",),
    "Edit15Runtime": ("Edit15Keys",),
    "Edit16Runtime": ("Edit16Motion",),
    "LayerRigRuntime": ("LayerRig",),
    "LayerOrderGPU": ("DrawOrderGroup",),
    "Edit22Runtime": ("Edit22Library",),
    "Edit23Reopen": ("Edit23Linked",),
    "Edit23Runtime": ("Edit23Reopen",),
    "C03Runtime": ("C03",),
    "Q02Reopen": ("Q02",),
    "Q02Runtime": ("Q02",),
    "Q05Reopen": ("Q05",),
    "Q05Runtime": ("Q05",),
    "Q07Reopen": ("Q07Ribbon",),
    "Q07Runtime": ("Q07Ribbon",),
    "Q09Reopen": ("Q09Wave",),
    "Q09Actors": ("Q09Reopen",),
    "Q12Reopen": ("Q12Document",),
    "Q12Runtime": ("Q12Document",),
    "Q12LibraryReopen": ("Q12Library",),
    "LiveReopen": ("LiveInk",),
}


def select_suites(manifest, pattern, shard=None, play_willow=False):
    selected, order = set(), {}
    group = 1
    for index, (name, *_) in enumerate(manifest):
        if name in order:
            raise ValueError(f"Duplicate suite {name}")
        order[name] = index
        if name in {"Links", "Edit09", "Edit11Curves"}:
            group += 1
        if (not shard or group == shard or name == "WarmImport") and re.search(pattern, name):
            selected.add(name)
    if play_willow:
        selected.add("LiveReopen")
    if not selected:
        raise ValueError(f"No suite matches {pattern!r} in the requested group")
    pending = list(selected)
    while pending:
        child = pending.pop()
        for parent in PREREQUISITES.get(child, ()):
            if parent not in order or order[parent] >= order[child]:
                raise ValueError(f"{child} requires {parent} earlier in the manifest")
            if parent not in selected:
                pending.append(parent)
                selected.add(parent)
    return selected | {"WarmImport"}


PLAY_SCENES = {
    "PlayWillow": "res://examples/Willow/Studio.tscn",
    "PlayWave": "res://examples/Wave/Pair.tscn",
    "PlayArtist": "res://tests/proof/WindowArtist.tscn",
    "PlayWorkspace": "res://tests/proof/WorkspaceActions.tscn",
    "PlayBrush": "res://tests/proof/Brush.tscn",
    "PlayRegionArtist": "res://tests/proof/ArtistRegion.tscn",
}


def configure_playback(work, position, *, willow=False):
    """Only modify the disposable test project's launch configuration."""
    config = work / "project.godot"
    data = config.read_text(encoding="utf-8")
    if willow:
        data = re.sub(r'(?m)^run/main_scene=.*$', 'run/main_scene="res://examples/Willow/Studio.tscn"', data)
    else:
        data += '\n[autoload]\nAtelierPlayProbe="*res://tests/godot/play_observer.gd"\n'
    data += f'\n[editor]\nrun/main_run_args="--position {position} --windowed --single-window --audio-driver Dummy --quit-after 2400"\n'
    config.write_text(data, encoding="utf-8", newline="\n")


def configure_windows(out, work, position, launch_game):
    for settings in out.rglob("editor_settings-4.7.tres"):
        if work in settings.parents:
            continue
        text = settings.read_text(encoding="utf-8")
        text = re.sub(r"(?m)^interface/editor/appearance/display_scale = \d+",
                      "interface/editor/appearance/display_scale = 2", text)
        if launch_game:
            for name, value in (("game_embed_mode", "-1"), ("rect", "2"),
                                ("rect_custom_position", f"Vector2({position})")):
                key = "run/window_placement/" + name
                text = re.sub(r"(?m)^" + key + r" = .*\n?", "", text)
                text += f"\n{key} = {value}\n"
        settings.write_text(text, encoding="utf-8")


def graphical_jobs():
    for name, script, minimum in [
        ("LineGPU", "line_style_gpu", 7),
        ("ButlerClipGPU", "butler_clip_gpu", 4),
        ("QualityGPU", "render_quality_gpu_check", 35),
        ("GradientGPU", "svg_gradient_gpu_check", 11),
        ("AffineGPU", "affine_stroke_gpu_check", 128),
        ("LayerOpacityGPU", "layer_opacity_gpu_check", 3),
        ("LayerOrderGPU", "layer_draw_order_gpu_check", 1),
    ]:
        yield name, ["--script", f"res://tests/godot/{script}.gd", "--quit-after", "900"], minimum, 0, False
    for name, scene in PLAY_SCENES.items():
        args = ["--editor", scene, "--quit-after", "3500", "--", "--atelier-play-check"]
        yield name, args, 3 if name == "PlayWillow" else 2, 0, True
    args = ["--editor", "res://examples/Willow/Studio.tscn", "--quit-after", "1200", "--", "--butler-input-bench-check"]
    yield "DirectInput", args, 1, 0, True


def engine_command(opt, work, name, args, minimum):
    driver = ["--headless"]
    args = list(args)
    if opt.gpu and name != "WarmImport":
        driver = ["--rendering-method", "gl_compatibility", "--single-window", "--windowed",
                  "--position", opt.position, "--audio-driver", "Dummy"]
        if "--editor" in args and "--" in args:
            args.append(f"--atelier-test-position={opt.position}")
        if name == "Q02Runtime":
            minimum = 2
        if name == "LiveReopen" and opt.play_willow:
            args[args.index("--quit-after") + 1] = "3500"
            args.append("--press-f5")
            minimum += 1
        if name in ("C01", "C06Svg"):
            args.append("--atelier-evidence")
    command = [opt.godot, *driver, "--resolution", "1920x1080", "--language", opt.language, "--path", str(work), *args]
    return command, minimum


def check_log(text, name, code, minimum, skips):
    lines = text.splitlines()
    warnings = [line for line in lines if re.match(
        r"^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Unicode parsing error|Assertion failed)\b", line)]
    passed = sum(bool(re.search(r"\bPASS\b", line)) for line in lines)
    skipped = sum(bool(re.search(r"\bSKIP\b", line)) for line in lines)
    if name == "Python" and not re.search(r"^Ran [1-9]\d* tests? in ", text, re.M):
        warnings.append("Python bridge test discovery did not report any tests")
    ok = not code and passed >= minimum and skipped == skips and not warnings
    return dict(suite=name, passed=passed, skipped=skipped, code=code, warnings=warnings, ok=ok)


def run_suites(opt, work, out, env):
    manifest = list(jobs(work))
    if opt.gpu:
        manifest.extend(graphical_jobs())
    selected = select_suites(manifest, opt.filter, opt.shard, opt.play_willow)
    launch_game = bool(selected.intersection(PLAY_SCENES))
    if launch_game and opt.play_willow:
        raise ValueError("Run graphical Play suites separately from --play-willow")
    if opt.play_willow:
        configure_playback(work, opt.position, willow=True)
    results = []

    def record(result, text):
        results.append(result)
        (out / "results.json").write_text(json.dumps(results, indent=2, ensure_ascii=False), encoding="utf-8")
        print("OK" if result["ok"] else "FAIL", result["suite"], result["passed"], result["skipped"], result["code"],
              result["warnings"][:1], flush=True)
        if not result["ok"]:
            print("\n".join(text.splitlines()[-12:]), flush=True)

    def run(name, cmd, minimum, skips):
        started = time.monotonic()
        log = out / (name + ".log")
        with log.open("wb") as stream:
            try:
                code = subprocess.run(cmd, cwd=work, stdout=stream, stderr=subprocess.STDOUT, timeout=270, env=env,
                                      creationflags=subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0).returncode
            except subprocess.TimeoutExpired:
                code = 124
        text = log.read_text(encoding="utf-8", errors="replace")
        result = check_log(text, name, code, minimum, skips)
        result["seconds"] = round(time.monotonic() - started, 2)
        record(result, text)

    failed = set()
    for name, args, minimum, skips, reset in manifest:
        if name not in selected:
            continue
        # A previous output file does not establish that its producer passed.
        blocked = failed.intersection(PREREQUISITES.get(name, ()))
        if blocked:
            reason = "Blocked by failed prerequisite: " + ", ".join(sorted(blocked))
            (out / (name + ".log")).write_text(reason + "\n", encoding="utf-8")
            record(dict(suite=name, passed=0, skipped=1, code=None, warnings=[reason], ok=False, seconds=0), reason)
            failed.add(name)
            continue
        if reset:
            for file in ("editor_layout.cfg", "project_metadata.cfg"):
                (work / ".godot/editor" / file).unlink(missing_ok=True)
        command, minimum = engine_command(opt, work, name, args, minimum)
        if name in PLAY_SCENES:
            # F5 needs the original main scene. Limit the runtime observer
            # to this one child-process test and restore the copy on failure.
            config = work / "project.godot"
            original = config.read_bytes()
            try:
                configure_playback(work, opt.position)
                run(name, command, minimum, skips)
            finally:
                config.write_bytes(original)
        else:
            run(name, command, minimum, skips)
        if not results[-1]["ok"]:
            failed.add(name)
        if name == "WarmImport":
            if not results[-1]["ok"]:
                break
            if opt.gpu:
                configure_windows(out, work, opt.position, opt.play_willow or launch_game)
    run("Python", [sys.executable, "-B", "-m", "unittest", "discover", "-v",
                   "-s", "tests/animate", "-p", "test_xfl_static.py"], 0, 0)
    print(len(results), "suites", sum(r["passed"] for r in results), "PASS",
          sum(r["skipped"] for r in results), "SKIP")
    return int(any(not r["ok"] for r in results) or len(results) != len(selected) + 1)


if __name__ == "__main__":
    sys.exit(main())
