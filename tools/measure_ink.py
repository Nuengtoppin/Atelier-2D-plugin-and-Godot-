"""Profile GUI input, canvas geometry, overlays and frame intervals in isolated copies.

Requires a graphical display, Python 3.10+ and Godot 4.7.2. No live project
is warmed, modified or saved. The output folder includes instrumented sources.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = 'tests/godot/c03_travel_bench.gd'
FLAG = '--c03-travel-bench-check'


def instrument(work):
    canvas = work / 'addons/atelier/editor/edit_canvas.gd'
    text = canvas.read_text()
    for before, after in [
        ('func _draw():', 'var ink_geometry_us=0\nvar ink_overlay_us=0\n\nfunc _draw():'),
        ('\tfor a in visible_art():\n\t\tvar sink=', '\tvar ink_start=Time.get_ticks_usec()\n\tfor a in visible_art():\n\t\tvar sink='),
        ('\tdraw_guides(contrast)', '\tvar ink_mid=Time.get_ticks_usec()\n\tink_geometry_us=ink_mid-ink_start\n\tdraw_guides(contrast)'),
        ('\t\tscreen.strip.draw_handles()', '\t\tscreen.strip.draw_handles()\n\tink_overlay_us=Time.get_ticks_usec()-ink_mid'),
    ]:
        if text.count(before)!=1:
            raise RuntimeError(f"Unknown canvas implementation near {before!r}")
        text = text.replace(before, after)
    canvas.write_text(text)
    # The 66d4497 artist archive omits tests and calls its fixture TravelQA.
    (work/SCRIPT).parent.mkdir(parents=True,exist_ok=True)
    for name in ['atelier_dev_harness','edit09_check','native_history_check_helper']:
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
    code = harness.read_text()
    if FLAG not in code:
        harness.write_text(code.replace('const CHECKS={', 'const CHECKS={\n\t"'+FLAG+'":"res://'+SCRIPT+'",'))


def run(args):
    out=args.out.resolve()
    source=args.project.resolve()
    if out == source or source in out.parents:
        raise ValueError('Use a new folder outside the project.')
    out.mkdir(parents=True,exist_ok=False)
    work=out/'project'
    shutil.copytree(source,work,ignore=shutil.ignore_patterns('.git','.godot','__pycache__','dist','docs'))
    (work/'tests/.gdignore').unlink(missing_ok=True)
    instrument(work)
    env=dict(os.environ,XDG_CONFIG_HOME=str(out/'config'),XDG_CACHE_HOME=str(out/'cache'),XDG_DATA_HOME=str(out/'data'))
    def command(name, argv):
        log=out/(name+'.log')
        with log.open('wb') as stream:
            subprocess.run([args.godot,'--path',str(work)]+argv,stdout=stream,
                           stderr=subprocess.STDOUT,env=env,check=True,timeout=300)
        lines=log.read_text(errors='replace').splitlines()
        for line in lines:
            if ' Edit | ' in line or line.startswith('PASS'):print(line,flush=True)
        if any('SCRIPT ERROR' in line for line in lines) or (name!='Import' and not any(line.startswith('PASS') for line in lines)):
            raise RuntimeError(f"Check the editor log {log}")
    command('Import',['--headless','--import'])
    for name in ['Simple','Travel']:
        for file in ['editor_layout.cfg','project_metadata.cfg']:(work/'.godot/editor'/file).unlink(missing_ok=True)
        argv=['--editor','res://examples/Sprout/Travel.tscn','--rendering-method','gl_compatibility',
              '--resolution','1920x1080','--position','0,0','--disable-vsync',
              '--audio-driver','Dummy','--quit-after','750','--',FLAG]
        if name=='Simple':argv.append('--simple-drag')
        command(name,argv)


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--project',type=Path,default=ROOT)
    parser.add_argument('--out',type=Path,required=True)
    run(parser.parse_args())
