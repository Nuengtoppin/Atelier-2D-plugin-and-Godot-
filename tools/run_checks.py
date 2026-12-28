"""Portable runner for the project's PowerShell test manifest in a disposable copy."""
from pathlib import Path
import json, os, re, shlex, shutil, subprocess, sys, time, argparse
base = Path(__file__).resolve().parents[1]
def jobs(work):
    for line in (base/'tools/RunChecks.ps1').read_text(encoding="utf-8-sig").splitlines():
        if line.startswith("Check '"):
            name, args, minimum = re.match("Check '([^']+)' @\\((.+)\\) (\\d+)", line).groups()
            yield name, re.findall("'([^']+)'",args), int(minimum), 0, False
        elif line.strip().startswith(('Editor ', 'Runtime ')):
            if '$beforeReimport' in line:
                paths=sorted(p for p in (work/'tests/proof').glob('TieIntegrated_Run_*.tscn') if '"file": "res://samples/tie.svg"' in p.read_text(encoding='utf-8'))
                line=line.split('(')[0]+'res://'+paths[0].relative_to(work).as_posix()
            kind,name,target,minimum,*rest=shlex.split(line)
            if kind=='Runtime':
                args=['--script','res://tests/godot/'+target,'--quit-after',rest[0] if rest else '1000']
                yield name,args,int(minimum),0,False
            else:
                defaults=['650','0','res://Workshop.tscn','$true']
                frames,skips,scene,workshop=rest+defaults[len(rest):]
                args=['--editor',scene,'--quit-after',frames,'--']
                if workshop!='$false':args.append('--workshop')
                yield name,args+[target],int(minimum),int(skips),True

def prepare_project(out: Path):
    """Build the throwaway Godot project shared by checks and profilers."""
    out = out.resolve()
    if out == base or base in out.parents:
        raise ValueError("Use a new directory outside the original project")
    out.mkdir(parents=True, exist_ok=False)
    work = out / "project"
    shutil.copytree(base, work, ignore=shutil.ignore_patterns(
        ".git", ".godot", "__pycache__", "dist", "docs", "*.log"))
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
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,required=True,help="new directory outside the project")
    parser.add_argument('--filter',default='.')
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--shard',type=int,choices=[1,2,3,4],help='one of four ordered, independent groups')
    parser.add_argument('--language',default='en')
    parser.add_argument('--gpu',action='store_true',help='render the selected checks with real OpenGL instead of the dummy renderer')
    parser.add_argument('--play-willow',action='store_true',help='include LiveInk, reopen and send F5 in a graphical test copy')
    parser.add_argument('--position',default='0,0',help='graphical window x,y, e.g. --position=-4000,0')
    opt=parser.parse_args()
    if opt.gpu and not re.fullmatch(r'-?\d+,-?\d+',opt.position):parser.error('Expected --position=x,y')
    if opt.play_willow and not opt.gpu:parser.error('--play-willow requires --gpu')
    if opt.gpu and opt.filter=='.':parser.error('Pass a targeted --filter for the graphical run')
    out=opt.out.resolve()
    work, env = prepare_project(out)
    return run_suites(opt, work, out, env)


PLAY_SCENES = {"PlayWillow": "Willow/Studio", "PlayWave": "Wave/Pair"}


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


def run_suites(opt, work, out, env):
    if opt.play_willow:
        configure_playback(work, opt.position, willow=True)
    results=[]
    def run(name,cmd,minimum,skips):
        t=time.monotonic()
        log=out/(name+'.log')
        with log.open('wb') as f:
            try:
                code=subprocess.run(cmd,cwd=work,stdout=f,stderr=subprocess.STDOUT,timeout=270,env=env,
                    creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0).returncode
            except subprocess.TimeoutExpired:code=124
        lines=log.read_text(encoding='utf-8',errors='replace').splitlines()
        warnings=[l for l in lines if re.match(r'^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Unicode parsing error|Assertion failed)\b',l)]
        passed=sum(bool(re.search(r'\bPASS\b',l)) for l in lines)
        skip=sum(bool(re.search(r'\bSKIP\b',l)) for l in lines)
        ok=not code and passed>=minimum and skip==skips and not warnings
        results.append(dict(suite=name,passed=passed,skipped=skip,code=code,warnings=warnings,ok=ok,seconds=round(time.monotonic()-t,2)))
        (out/'results.json').write_text(json.dumps(results,indent=2,ensure_ascii=False),encoding='utf-8')
        print('OK' if ok else 'FAIL',name,passed,skip,code, warnings[:1],flush=True)
    group=1
    manifest=list(jobs(work))
    if opt.gpu:
        for name, script, minimum in [
            ('LineGPU', 'line_style_gpu', 7),
            ('ButlerClipGPU', 'butler_clip_gpu', 4),
            ('QualityGPU', 'render_quality_gpu_check', 30),
            ('GradientGPU', 'svg_gradient_gpu_check', 11),
            ('AffineGPU', 'affine_stroke_gpu_check', 128),
            ('LayerOpacityGPU', 'layer_opacity_gpu_check', 3),
            ('LayerOrderGPU', 'layer_draw_order_gpu_check', 1),
        ]:
            manifest.append((name, ['--script', f'res://tests/godot/{script}.gd', '--quit-after', '900'],
                             minimum, 0, False))
        for name, scene in PLAY_SCENES.items():
            args = ["--editor", f"res://examples/{scene}.tscn", "--quit-after", "3500", "--", "--atelier-play-check"]
            manifest.append((name, args, 3 if name == "PlayWillow" else 2, 0, True))
        args = ["--editor", "res://examples/Willow/Studio.tscn", "--quit-after", "1200", "--", "--butler-input-bench-check"]
        manifest.append(("DirectInput", args, 1, 0, True))
    # These probes consume files saved by a preceding editor session.
    # Preserve the manifest order even when requesting only the last stage.
    selected={name for name,*_ in manifest if re.search(opt.filter,name)}
    if opt.play_willow:selected.update(['LiveInk','LiveReopen'])
    launch_game = bool(selected.intersection(PLAY_SCENES))
    if launch_game and opt.play_willow:
        raise ValueError("Use PlayWillow / PlayWave with the original main scene in a separate run")
    if not selected:
        raise ValueError(f"No suite matches {opt.filter!r}")
    for child,parent in [('LayerOrderGPU','DrawOrderGroup'),('WarpLinksB2','RevisionEffectsRig'),('BezierWarpRuntime','BezierWarp'),
                         ('TemperatureB2Runtime','TemperatureB2'),('MeshRuntime','Mesh'),('MeshAnchorRuntime','MeshAnchor'),
                         ('Q09Actors','Q09Reopen'),('Q09Reopen','Q09Wave'),
                         ('Q02Reopen','Q02'),('Q02Runtime','Q02'),('Q05Reopen','Q05'),('Q05Runtime','Q05'),
                         ('Q07Reopen','Q07Ribbon'),('Q07Runtime','Q07Ribbon'),
                         ('Q12Reopen','Q12Document'),('Q12Runtime','Q12Document'),('Q12LibraryReopen','Q12Library'),
                         ('PoseCorrectionReopen','PoseCorrection'),('PoseCorrectionRuntime','PoseCorrection'),
                         ('WholePathRuntime','WholePath'),('C03Runtime','C03'),('CombinedRuntime','Tie'),('TieRuntime','Tie')]:
        if child in selected:selected.add(parent)
    for name,args,minimum,skips,reset in manifest:
        if name in ['Links','Edit09','Edit11Curves']:group+=1
        if opt.shard and opt.shard!=group and name!='WarmImport':continue
        if name!='WarmImport' and name not in selected:continue
        if reset:
            for file in ['editor_layout.cfg','project_metadata.cfg']:(work/'.godot/editor'/file).unlink(missing_ok=True)
        driver=['--headless']
        if opt.gpu and name!='WarmImport':
            driver=['--rendering-method','gl_compatibility','--single-window','--windowed','--position',opt.position,'--audio-driver','Dummy']
            if '--editor' in args and '--' in args:
                args.append(f'--atelier-test-position={opt.position}')
            if name=='Q02Runtime':minimum=2
            if name=='LiveReopen' and opt.play_willow:
                args[args.index('--quit-after')+1]='3500'
                args.append('--press-f5')
                minimum+=1
            if name in ('C01','C06Svg'):args.append('--atelier-evidence')
        command = [opt.godot, *driver, "--resolution", "1920x1080", "--language", opt.language, "--path", str(work), *args]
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
        if name == "WarmImport" and opt.gpu:
            configure_windows(out, work, opt.position, opt.play_willow or launch_game)
        if name=='WarmImport' and any('Parse Error' in e for e in results[-1]['warnings']):break
    run('Python',[sys.executable,'-B','-m','unittest','discover','-v','-s','tests/animate','-p','test_xfl_static.py'],0,0)
    print(len(results),'suites',sum(r['passed'] for r in results),'PASS',sum(r['skipped'] for r in results),'SKIP')
    return int(any(not r['ok'] for r in results))
if __name__=='__main__':sys.exit(main())
