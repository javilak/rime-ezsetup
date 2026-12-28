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


root, profile = map(Path, sys.argv[1:])
os.chdir(profile)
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
    finally:
        rime.RimeDestroySession(session)
        rime.RimeFinalize()

schema = (profile / 'build/rime_ice.schema.yaml').read_text('utf-8')
ui = (profile / 'build/weasel.yaml').read_text('utf-8')
assert schema.count('lua_filter@*wenyun*filter') == 1
for value in ('name: traditionalization', 'name: cloud_prediction', 'wanxiang-lts-zh-hans',
              'derive/^n/l/', 'derive/^l/n/', 'derive/([ei])n$/$1ng/'):
    assert value in schema, value
assert 'color_scheme: paper_fuji' in ui and 'color_scheme_dark: paper_fuji' in ui
print('Isolated Weasel schema, theme and commit OK')
