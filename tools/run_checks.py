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
                paths=sorted(p for p in (work/'tests/proof').glob('TieIntegrated_Run_*.tscn') if '"file": "res://samples/tie.svg"' in p.read_text())
                line=line.split('(')[0]+'res://'+str(paths[0].relative_to(work))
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

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out',type=Path,required=True,help="new directory outside the project")
    parser.add_argument('--filter',default='.')
    parser.add_argument('--godot',default='godot')
    parser.add_argument('--shard',type=int,choices=[1,2,3,4],help='one of four ordered, independent groups')
    parser.add_argument('--language',default='en')
    opt=parser.parse_args()
    out=opt.out.resolve()
    if out==base or base in out.parents:parser.error('Use a new directory outside the original project')
    out.mkdir(parents=True,exist_ok=False)
    work=out/'project'
    shutil.copytree(base,work,ignore=shutil.ignore_patterns('.git','.godot','__pycache__','dist','docs'))
    (work/'tests/.gdignore').unlink(missing_ok=True)
    subprocess.run([sys.executable,'-B','tests/animate/mole_fixture.py'],cwd=work,check=True)
    env=dict(os.environ,XDG_CONFIG_HOME=str(out/'config'), XDG_CACHE_HOME=str(out/'cache'),XDG_DATA_HOME=str(out/'data'))
    results=[]
    def run(name,cmd,minimum,skips):
        t=time.monotonic()
        log=out/(name+'.log')
        with log.open('wb') as f:
            try: code=subprocess.run(cmd,cwd=work,stdout=f,stderr=subprocess.STDOUT,timeout=270,env=env).returncode
            except subprocess.TimeoutExpired:code=124
        lines=log.read_text(errors='replace').splitlines()
        warnings=[l for l in lines if re.match(r'^\s*(SCRIPT ERROR|ERROR|WARNING|FAIL)\b',l)]
        passed=sum(bool(re.search(r'\bPASS\b',l)) for l in lines)
        skip=sum(bool(re.search(r'\bSKIP\b',l)) for l in lines)
        ok=not code and passed>=minimum and skip==skips and not warnings
        results.append(dict(suite=name,passed=passed,skipped=skip,code=code,warnings=warnings,ok=ok,seconds=round(time.monotonic()-t,2)))
        (out/'results.json').write_text(json.dumps(results,indent=2,ensure_ascii=False))
        print('OK' if ok else 'FAIL',name,passed,skip,code, warnings[:1],flush=True)
    group=1
    for name,args,minimum,skips,reset in jobs(work):
        if name in ['Links','Edit09','Edit11Curves']:group+=1
        if opt.shard and opt.shard!=group and name!='WarmImport':continue
        if name!='WarmImport' and not re.search(opt.filter,name):continue
        if reset:
            for file in ['editor_layout.cfg','project_metadata.cfg']:(work/'.godot/editor'/file).unlink(missing_ok=True)
        run(name,[opt.godot,'--headless','--resolution','1920x1080','--language',opt.language,'--path',str(work)]+args,minimum,skips)
        if name=='WarmImport' and any('Parse Error' in e for e in results[-1]['warnings']):break
    run('Python',[sys.executable,'-B','-m','unittest','discover','-v','-s','tests/animate','-p','test_xfl_static.py'],0,0)
    print(len(results),'suites',sum(r['passed'] for r in results),'PASS',sum(r['skipped'] for r in results),'SKIP')
    return int(any(not r['ok'] for r in results))
if __name__=='__main__':sys.exit(main())
