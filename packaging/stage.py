"""Stage the offline runtime using a full CPython 3.14 x64 installation."""
from pathlib import Path
import shutil, os, sys, subprocess, zipfile

root = Path(__file__).resolve().parents[1]
stage = root / 'build/pack/stage'
runtime = stage / 'python'
packages = runtime / 'site-packages'
base = Path(sys.base_prefix)
if sys.version_info[:2] != (3, 14) or sys.maxsize < 2**32:
    sys.exit("Use py -3.14 (x64)")
runtime.mkdir(parents=True, exist_ok=True)
if '--reuse-wheels' not in sys.argv:
    deps = [s for s in (root / 'backend/requirements.txt').read_text().splitlines()
            if s and not s.startswith('pytest')]
    subprocess.run([sys.executable, '-m', 'pip', 'install', '--only-binary=:all:',
                    '--no-compile', '--target', str(packages), *deps], check=True)
for name in ['python.exe','python314.dll','python3.dll','LICENSE.txt']:
    shutil.copy2(base / name, runtime)
for f in (base / 'DLLs').iterdir():
    if f.suffix in ('.pyd','.dll') and not f.name.startswith(('_test','_ctypes_test','tk86','tcl86','_tkinter')):
        shutil.copy2(f, runtime)
with zipfile.ZipFile(runtime / 'python314.zip','w',zipfile.ZIP_DEFLATED) as z:
    for f in (base / 'Lib').rglob('*.py'):
        rel = f.relative_to(base / 'Lib')
        if rel.parts[0] not in {'site-packages','test','idlelib','tkinter','turtledemo','ensurepip','venv'}:
            z.write(f,rel.as_posix())
(runtime / 'python314._pth').write_text('python314.zip\n.\n../backend\nsite-packages\n',encoding='ascii')
crt = max(Path(os.environ['ProgramFiles']).glob('Microsoft Visual Studio/*/*/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT'),key=lambda f:f.stat().st_mtime)
for f in crt.glob('*.dll'):
    shutil.copy2(f,stage)
    shutil.copy2(f,runtime)
for folder in ['simulator','examples','board','toolchain']:
    shutil.copytree(root / 'backend' / folder, stage / 'backend' / folder,
                    dirs_exist_ok=True,ignore=shutil.ignore_patterns('__pycache__','*.pyc'))
release = root / 'app/build/windows/x64/runner/Release'
if not (release / 'LPC1768.exe').is_file():
    sys.exit('Build the Windows release first')
shutil.copytree(release,stage,dirs_exist_ok=True)
for doc in ['README.md','README.fa.md']:
    shutil.copy2(root / doc, stage)
shutil.copytree(root / 'docs/screenshots', stage / 'docs/screenshots',dirs_exist_ok=True)
subprocess.run([str(runtime / 'python.exe'),'-B','-c','import simulator.server, ziglang, unicorn, flask, elftools, intelhex'],check=True)
