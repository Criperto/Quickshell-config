#!/usr/bin/env -S python3 -B
import sys
sys.dont_write_bytecode = True

import re, glob, os

def rd(f):
    try: return open(f).read()
    except Exception: return ""

base_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
os.chdir(base_dir)

decl_re = r'(?:property\s+(?:var|real|int|bool|string|color|url|double)\s+|readonly property \w+ |function\s+|signal\s+)(\w+)'
decl = set(re.findall(decl_re, rd('LockscreenState.qml'))) | {'visible', 'width', 'height', 'x', 'y', 'opacity', 'enabled', 'clip'}
files = [f for f in glob.glob('*.qml') + glob.glob('widgets/*.qml')
         if os.path.exists(f) and os.path.basename(f) != 'LockscreenState.qml']
used = {}
for f in files:
    for m in re.finditer(r'\b(?:editorState|sharedEditorState)\.(\w+)', rd(f)):
        used.setdefault(m.group(1), set()).add(f)
missing = {k: v for k, v in used.items() if k not in decl}
for k, v in sorted(missing.items()):
    print(f"{k:32s} {sorted(v)}")
print(f"\n{len(missing)} miembros usados en producción sin declarar en LockscreenState")
