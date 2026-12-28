"""Refresh only the audited download pins. Publish a PR after Windows validation."""
import base64
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

LOCK = Path('versions.json')


def api(path, data=None, method='POST'):
    cmd = ['gh', 'api', path]
    if data is not None:
        cmd += ['--method', method, '--input', '-']
    return json.loads(subprocess.check_output(cmd, input=json.dumps(data).encode() if data else None))


def download_hash(url):
    with tempfile.TemporaryDirectory() as temp:
        file = Path(temp) / 'asset'
        subprocess.run(['curl', '-fsSL', '--retry', '2', '--max-time', '1200', '-o', file, url], check=True)
        with file.open('rb') as stream:
            return hashlib.file_digest(stream, 'sha256').hexdigest()


def refresh(lock):
    ice = lock['rime_ice']
    commit = api('repos/iDvel/rime-ice/commits/main')['sha']
    if not re.fullmatch('[0-9a-f]{40}|[0-9a-f]{64}', commit):
        raise ValueError('Invalid upstream commit')
    archive = 'https://codeload.github.com/iDvel/rime-ice/zip/' + commit
    ice.update(commit=commit, archive=archive, sha256=download_hash(archive))
    model = lock['wanxiang']
    release = api('repos/amzxyz/rime-wanxiang-data/releases/tags/' + model['release'])
    asset, = [a for a in release['assets'] if a['name'] == model['file']]
    digest = asset.get('digest') or ''
    if digest != 'sha256:' + model['sha256']:
        checksum = download_hash(asset['browser_download_url'])
        if digest and digest != 'sha256:' + checksum:
            raise ValueError('Model digest mismatch')
        model['sha256'] = checksum
    for repo, current in [('rime/weasel', lock['weasel']['version']),
                          ('on-the-roof/squirrel-paper-seasons', lock['custom']['theme_version'])]:
        latest = api('repos/' + repo + '/releases/latest')['tag_name']
        if current != latest:
            print(f'::notice::{repo} {current} → {latest}，请人工评估兼容性。')
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as summary:
            print(f'- {repo} · {current} → {latest}', file=summary)


def propose():
    repo = os.environ['GITHUB_REPOSITORY']
    root = 'repos/' + repo
    sha = os.environ['GITHUB_SHA']
    if api(root + '/commits/main')['sha'] != sha:
        raise RuntimeError('main changed during validation. Rerun on main.')
    data = base64.b64decode(os.environ['CANDIDATE'], validate=True)
    lock = json.loads(data)
    branch = 'automation/pins-' + hashlib.sha256(data).hexdigest()[:16]
    title = 'chore: 更新雾凇与万象依赖清单'
    path = root + '/contents/versions.json'
    if not api(root + '/git/matching-refs/heads/' + branch):
        api(root + '/git/refs', {'ref': 'refs/heads/' + branch, 'sha': sha})
    current = api(path + '?ref=' + branch)
    if base64.b64decode(current['content']) != data:
        api(path, {'message': title, 'branch': branch, 'sha': current['sha'],
                   'content': os.environ['CANDIDATE']}, 'PUT')
    if not api(root + '/pulls?state=open&head=' + repo.split('/')[0] + ':' + branch):
        body = (f"Windows 隔离编译通过。雾凇 {lock['rime_ice']['commit']}，"
                f"万象 SHA-256 {lock['wanxiang']['sha256']}。\n\n"
                f"https://github.com/{repo}/actions/runs/{os.environ['GITHUB_RUN_ID']}")
        api(root + '/pulls', {'title': title, 'base': 'main', 'head': branch, 'body': body})


if __name__ == '__main__':
    if sys.argv[1] == 'propose':
        propose()
    else:
        original = LOCK.read_bytes()
        lock = json.loads(original)
        if sys.argv[1] == 'refresh':
            refresh(lock)
        data = (json.dumps(lock, indent=2, ensure_ascii=False) + '\n').encode()
        with open(os.environ['GITHUB_OUTPUT'], 'a') as out:
            print('changed=' + str(json.loads(original) != lock).lower(), file=out)
            print('candidate=' + base64.b64encode(data).decode(), file=out)
