"""Compile a disposable profile and exercise the selected schema with Weasel x64."""
import ctypes as c
import os
from pathlib import Path
import sys


class Traits(c.Structure):
    _fields_ = [('size', c.c_int)] + [
        (key, c.c_char_p) for key in 'shared user name code version app modules'.split()
    ] + [('level', c.c_int), ('log', c.c_char_p)]


class Commit(c.Structure):
    _fields_ = [('size', c.c_int), ('text', c.c_char_p)]


class Iterator(c.Structure):
    _fields_ = [('ptr', c.c_void_p), ('index', c.c_int), ('text', c.c_char_p),
                ('comment', c.c_char_p), ('reserved', c.c_void_p)]


def first_two():
    it = Iterator()
    rime.RimeCandidateListBegin(session, c.byref(it))
    try:
        words = []
        while len(words) < 2 and rime.RimeCandidateListNext(c.byref(it)):
            words.append((it.text.decode(), (it.comment or b'').decode()))
        return words
    finally:
        rime.RimeCandidateListEnd(c.byref(it))


def check_pending():
    rime.RimeSetOption(session, b'cloud_prediction', 1)
    for key in b'nihao':
        rime.RimeProcessKey(session, key, 0)
    initial = first_two()
    assert initial[1] == ('', '☁'), initial
    rime.RimeProcessKey(session, ord('2'), 0)
    assert first_two() == initial
    rime.RimeSelectCandidateOnCurrentPage(session, 1)
    assert first_two() == initial
    commit = Commit(c.sizeof(Commit) - 4, None)
    assert not rime.RimeGetCommit(session, c.byref(commit))
    rime.RimeProcessKey(session, ord('o'), 1 << 30)
    words = first_two()
    assert words[0][0] == '你好' and words[0][1].endswith('✓'), words
    assert words[1] == ('你号', '☁'), words
    rime.RimeProcessKey(session, ord('2'), 0)
    assert rime.RimeGetCommit(session, c.byref(commit))
    assert commit.text.decode() == '你号'
    rime.RimeFreeCommit(c.byref(commit))


root, profile = map(Path, sys.argv[1:])
os.chdir(profile)
# Stub just the transport in the disposable CI profile. Never send test input online.
assert profile.name == 'profile' and profile.parent.name.startswith('ez-ci-')
plugin = profile / 'lua/wenyun.lua'
source = plugin.read_text('utf-8')
start = source.index('local function worker_request(')
end = source.index('local function init(', start)
fixture = """local ready = false
local function worker_request(request)
    if request.mode == 'start' then ready = false end
    if request.mode == 'finish' then ready = true end
    if not ready then return {pending=true, words={}} end
    return {words={{text='你好'}, {text='你号'}}}
end
"""
plugin.write_text(source[:start] + fixture + source[end:], encoding='utf-8')
with os.add_dll_directory(str(root)):
    rime = c.CDLL(str(root / 'rime.dll'))
    traits = Traits(c.sizeof(Traits) - 4, str(root / 'data').encode(), str(profile).encode(),
                    None, None, None, b'rime.ezcheck', None, 1, b'')
    rime.RimeSetup(c.byref(traits))
    rime.RimeInitialize(c.byref(traits))
    rime.RimeStartMaintenance(1)
    rime.RimeJoinMaintenanceThread()
    assert rime.RimeDeployConfigFile(b'weasel.yaml', b'config_version')
    rime.RimeCreateSession.restype = c.c_void_p
    session = c.c_void_p(rime.RimeCreateSession())
    try:
        assert session.value and rime.RimeSelectSchema(session, b'rime_ice')
        rime.RimeSetOption(session, b'cloud_prediction', 0)
        for key in b'nihao ':
            rime.RimeProcessKey(session, key, 0)
        commit = Commit(c.sizeof(Commit) - 4, None)
        assert rime.RimeGetCommit(session, c.byref(commit))
        assert commit.text.decode() == '你好', commit.text
        rime.RimeFreeCommit(c.byref(commit))
        check_pending()
    finally:
        rime.RimeDestroySession(session)
        rime.RimeFinalize()

schema = (profile / 'build/rime_ice.schema.yaml').read_text('utf-8')
ui = (profile / 'build/weasel.yaml').read_text('utf-8')
assert schema.count('lua_processor@*wenyun*processor') == 1
assert schema.count('lua_filter@*wenyun*filter') == 1
for value in ('name: traditionalization', 'name: cloud_prediction', 'wanxiang-lts-zh-hans',
              'derive/^n/l/', 'derive/^l/n/', 'derive/([ei])n$/$1ng/'):
    assert value in schema, value
assert 'color_scheme: paper_fuji' in ui and 'color_scheme_dark: paper_fuji' in ui
print('Isolated Weasel schema, theme and commit OK')
