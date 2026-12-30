"""Profile GUI input, canvas geometry, overlays and frame intervals in isolated copies.

Requires a graphical display, Python 3.10+ and Godot 4.7.2. No live project
is warmed, modified or saved. The output folder includes instrumented sources.
"""
import argparse
import re
import os
from pathlib import Path
import shutil
import subprocess

if __package__:
    from .run_checks import PROJECT_PATHS, ignore_local_files
else:
    from run_checks import PROJECT_PATHS, ignore_local_files

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = 'tests/godot/c03_travel_bench.gd'
FLAG = '--c03-travel-bench-check'


def instrument_canvas(text):
    # Include the layer walk in both implementations. Older Travel builds
    # enumerate art directly in the loop, Edit retains it for its view stamp.
    walk = '\tvar items = visible_art()\n'
    if walk in text:
        # Hover setup can sit between collecting the layers and drawing them.
        loop = '\tfor a in items:\n\t\tvar sink='
        if text.count(loop) != 1 or text.index(loop) < text.index(walk):
            raise RuntimeError(f"Unknown canvas implementation near {loop!r}")
    else:
        walk = '\tfor a in visible_art():\n\t\tvar sink='
    for before, after in [
        ('func _draw():', 'var ink_geometry_us=0\nvar ink_overlay_us=0\n\nfunc _draw():'),
        (walk, '\tvar ink_start=Time.get_ticks_usec()\n' + walk),
        ('\tdraw_guides(contrast)', '\tvar ink_mid=Time.get_ticks_usec()\n\tink_geometry_us=ink_mid-ink_start\n\tdraw_guides(contrast)'),
        ('\t\tscreen.strip.draw_handles()', '\t\tscreen.strip.draw_handles()\n\tink_overlay_us=Time.get_ticks_usec()-ink_mid'),
    ]:
        if text.count(before)!=1:
            raise RuntimeError(f"Unknown canvas implementation near {before!r}")
        text = text.replace(before, after)
    return text


def instrument(work):
    work = work.resolve()
    if work == ROOT or ROOT in work.parents or (work / '.git').exists():
        raise ValueError('Use a disposable project outside the checkout.')
    canvas = work / 'addons/atelier/editor/edit_canvas.gd'
    text = canvas.read_text(encoding='utf-8')
    text = instrument_canvas(text)
    canvas.write_text(text,encoding='utf-8',newline='\n')
    # The 66d4497 artist archive omits tests and calls its fixture TravelQA.
    (work/SCRIPT).parent.mkdir(parents=True,exist_ok=True)
    for name in ['atelier_dev_harness', 'legacy_canvas_fixture', 'edit09_check', 'native_history_check_helper']:
        dest=work/'tests/godot'/(name+'.gd')
        if not dest.exists():shutil.copyfile(ROOT/'tests/godot'/dest.name,dest)
    travel=work/'examples/Sprout/Travel.tscn'
    if not travel.exists():
        travel.parent.mkdir(parents=True,exist_ok=True)
        (work/'TravelQA.tscn').rename(travel)
    if travel.read_bytes()!=(ROOT/'examples/Sprout/Travel.tscn').read_bytes():
        raise ValueError('Different Travel artwork. Use identical input for both releases.')
    shutil.copyfile(ROOT/SCRIPT,work/SCRIPT)
    harness = work/'tests/godot/atelier_dev_harness.gd'
    code = harness.read_text(encoding='utf-8')
    if FLAG not in code:
        harness.write_text(code.replace('const CHECKS={', 'const CHECKS={\n\t"'+FLAG+'":"res://'+SCRIPT+'",'),encoding='utf-8',newline='\n')


def run(args):
    out=args.out.resolve()
    source=args.project.resolve()
    if out == source or source in out.parents:
        raise ValueError('Use a new folder outside the project.')
    out.mkdir(parents=True,exist_ok=False)
    work=out/'project'

    def ignore(directory, names):
        if Path(directory) == source:
            return set(names) - PROJECT_PATHS - {"TravelQA.tscn"}
        return ignore_local_files(directory, names)

    shutil.copytree(source, work, ignore=ignore)
    (work/'tests/.gdignore').unlink(missing_ok=True)
    instrument(work)
    env=dict(os.environ,XDG_CONFIG_HOME=str(out/'config'),XDG_CACHE_HOME=str(out/'cache'),XDG_DATA_HOME=str(out/'data'))
    if os.name=='nt':
        for name in ('APPDATA','LOCALAPPDATA'):
            folder=out/name
            folder.mkdir()
            env[name]=str(folder)
    def command(name, argv):
        log=out/(name+'.log')
        with log.open('wb') as stream:
            subprocess.run([args.godot,'--path',str(work)]+argv,stdout=stream,
                           stderr=subprocess.STDOUT,env=env,check=True,timeout=300,
                           creationflags=subprocess.CREATE_NO_WINDOW if os.name=='nt' else 0)
        lines=log.read_text(encoding='utf-8',errors='replace').splitlines()
        for line in lines:
            if ' Edit | ' in line or line.startswith(('PASS','BENCH')):print(line,flush=True)
        if any(re.match(r'^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL|Unicode parsing error|Assertion failed)\b',line) for line in lines) or (name!='Import' and not any(line.startswith('PASS') for line in lines)):
            raise RuntimeError(f"Check the editor log {log}")
    command('Import',['--headless','--import'])
    # Auto scale can differ by display. Use the same editor scale for old and new.
    for settings in out.rglob('editor_settings-4.7.tres'):
        if work in settings.parents:continue
        text=settings.read_text(encoding='utf-8')
        text=re.sub(r'(?m)^interface/editor/appearance/display_scale = \d+', 'interface/editor/appearance/display_scale = 2',text)
        settings.write_text(text,encoding='utf-8')
    for name in ['Simple','Travel']:
        for file in ['editor_layout.cfg','project_metadata.cfg']:(work/'.godot/editor'/file).unlink(missing_ok=True)
        argv=['--editor','res://examples/Sprout/Travel.tscn','--rendering-method','gl_compatibility',
              '--resolution','1920x1080','--position',args.position,'--disable-vsync','--windowed','--single-window','--language','en',
              '--audio-driver','Dummy','--quit-after','750','--',FLAG,f'--atelier-test-position={args.position}']
        if name=='Simple':argv.append('--simple-drag')
        if args.baseline:argv.append('--baseline')
        command(name,argv)
    if args.willow:
        command('Willow',['--rendering-method','gl_compatibility','--windowed','--single-window',
                          '--position',args.position,'--resolution','1920x1080','--disable-vsync',
                          '--audio-driver','Dummy','--script','res://tests/godot/live_ink_runtime.gd',
                          '--quit-after','2400','--','--bench-willow'])


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--project',type=Path,default=ROOT)
    parser.add_argument('--position',default='0,0',help='window x,y, e.g. --position=-4000,0')
    parser.add_argument('--baseline',action='store_true',help='allow the known Travel gap only on the historical build')
    parser.add_argument('--willow',action='store_true',help='also profile 1, 4 and 8 animated Willow instances')
    parser.add_argument('--out',type=Path,required=True)
    options=parser.parse_args()
    if options.baseline and (options.willow or options.project.resolve()==ROOT):
        parser.error('Use --baseline only with the historical project, without --willow.')
    run(options)
