"""Build the Windows release from an explicit list, independent of the local Git index."""
import os
import subprocess
from hashlib import sha256
from pathlib import Path
from zipfile import ZipFile, ZIP_DEFLATED

files = '''README.md LICENSE versions.json default.custom.yaml rime_ice.custom.yaml weasel.custom.yaml
rime-ezsetup.recipe.yaml docs/THIRD-PARTY-NOTICES.md models/README.md
install.cmd update.cmd update-dictionaries.cmd verify.cmd restore.cmd
scripts/install.ps1 scripts/package.ps1 scripts/common.ps1 scripts/update.ps1 scripts/verify.ps1
scripts/wenyun_worker.exe worker/go.mod worker/go.sum worker/main_windows.go worker/query.go worker/query_test.go
licenses/go-BSD.txt licenses/go-sys-BSD.txt lua/wenyun.lua lua/wenyun/json.lua licenses/opencc-Apache-2.0.txt
licenses/rime-ice-GPL-3.0.txt licenses/rime-wenyun-MIT.txt licenses/rxi-json-MIT.txt
licenses/wanxiang-CC-BY-4.0.txt licenses/paper-fuji-MIT.txt'''.split()
path = Path('dist/rime-ezsetup-windows-fuji.zip')
path.parent.mkdir(exist_ok=True)
subprocess.run([
    'go', '-C', 'worker', 'build', '-trimpath', '-buildvcs=false', '-mod=readonly',
    '-ldflags', '-s -w -H windowsgui', '-o', '../scripts/wenyun_worker.exe', '.',
], env={**os.environ, 'GOOS': 'windows', 'GOARCH': 'amd64', 'CGO_ENABLED': '0'}, check=True)
with ZipFile(path, 'w', compression=ZIP_DEFLATED) as archive:
    for name in files:
        data = Path(name).read_bytes()
        if name.endswith(('.ps1', '.cmd')):
            data = data.replace(b'\r\n', b'\n').replace(b'\n', b'\r\n')
        archive.writestr(path.stem + '/' + name, data)
with ZipFile(path) as archive:
    assert archive.testzip() is None
path.with_suffix('.zip.sha256').write_text(sha256(path.read_bytes()).hexdigest() + '  ' + path.name + '\n')
