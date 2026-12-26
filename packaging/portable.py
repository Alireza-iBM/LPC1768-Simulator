"""Archive a staged Windows lab without development tools or generated caches."""
from pathlib import Path
import zipfile

root = Path(__file__).resolve().parents[1]
stage = root / 'build/pack/stage'
dest = root / 'dist/LPC1768-Portable-1.0.0-x64.zip'
dest.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(dest, 'w', zipfile.ZIP_DEFLATED, compresslevel=5) as archive:
    for file in sorted(stage.rglob('*')):
        if not file.is_file() or file.is_relative_to(stage / 'python/site-packages/bin'):
            continue
        if '__pycache__' in file.parts or file.suffix == '.pyc':
            continue
        archive.write(file, 'LPC1768/' + file.relative_to(stage).as_posix())
with zipfile.ZipFile(dest) as archive:
    bad = archive.testzip()
    if bad:
        raise ValueError(f'Archive verification failed at {bad}')
    for name in ['LPC1768.exe', 'data/app.so', 'python/python.exe', 'backend/simulator/server.py']:
        archive.getinfo('LPC1768/' + name)
print(dest)
