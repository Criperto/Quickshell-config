#!/usr/bin/env -S python3 -B
"""
parse_xdg_desktop.py
Escanea y parsea archivos .desktop en XDG data dirs para Quickshell AppService.
"""
import sys
sys.dont_write_bytecode = True

import os
import sys
import json

def parse_desktop_entries():
    desktop = sys.argv[1] if len(sys.argv) > 1 else ""
    desktops = [d.strip() for d in desktop.split(':') if d.strip()]

    lang_env = os.environ.get('LANG', '')
    langs_to_check = []
    if lang_env:
        lang_full = lang_env.split('.')[0]
        lang_base = lang_full.split('_')[0]
        langs_to_check.append(lang_full)
        if lang_base != lang_full:
            langs_to_check.append(lang_base)

    if not desktops:
        sys.exit(0)

    home = os.path.expanduser('~')
    xdg_data_home = os.environ.get('XDG_DATA_HOME') or os.path.join(home, '.local/share')
    xdg_data_dirs = os.environ.get('XDG_DATA_DIRS') or '/usr/local/share:/usr/share'
    data_roots = [xdg_data_home] + [d for d in xdg_data_dirs.split(':') if d]
    for extra in ('/var/lib/flatpak/exports/share',
                  os.path.join(home, '.local/share/flatpak/exports/share')):
        if extra not in data_roots:
            data_roots.append(extra)

    dirs = []
    for r in data_roots:
        p = os.path.join(r, 'applications')
        if p not in dirs:
            dirs.append(p)

    seen = set()
    for base_dir in dirs:
        if not os.path.isdir(base_dir):
            continue
        for fname in sorted(os.listdir(base_dir)):
            if not fname.endswith('.desktop') or fname in seen:
                continue
            seen.add(fname)
            fpath = os.path.join(base_dir, fname)
            only_in = None
            not_in  = None
            actions_list = []
            entry_extra = {}
            try:
                with open(fpath, encoding='utf-8', errors='replace') as fh:
                    in_entry = False
                    in_action = None
                    action_data = {}
                    for raw in fh:
                        s = raw.strip()
                        if s.startswith('[Desktop Action '):
                            if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                                actions_list.append(action_data)
                            in_action = s[16:-1].strip()
                            action_data = {'id': in_action}
                            in_entry = False
                            continue
                        elif s.startswith('['):
                            if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                                actions_list.append(action_data)
                            in_action = None
                            in_entry = (s == '[Desktop Entry]')
                            continue

                        if in_entry:
                            if s.startswith('OnlyShowIn='):
                                only_in = [x for x in s.split('=', 1)[1].split(';') if x]
                            elif s.startswith('NotShowIn='):
                                not_in  = [x for x in s.split('=', 1)[1].split(';') if x]
                            elif '=' in s:
                                k2, v2 = s.split('=', 1)
                                k2 = k2.strip()
                                if k2 in ('GenericName', 'Categories', 'Keywords', 'Icon', 'StartupWMClass', 'Name', 'Exec') or \
                                   k2.startswith('GenericName[') or k2.startswith('Keywords[') or k2.startswith('Name['):
                                    entry_extra[k2] = v2.strip()
                        elif in_action:
                            if s.startswith('Name'):
                                if '=' in s:
                                    k, v = s.split('=', 1)
                                    action_data[k.strip()] = v.strip()
                            elif s.startswith('Exec='):
                                action_data['exec'] = s.split('=', 1)[1].strip()
                    if in_action and ('Name' in action_data or any(k.startswith('Name[') for k in action_data)) and 'exec' in action_data:
                        actions_list.append(action_data)
            except Exception:
                continue

            for act in actions_list:
                best_name = act.get('Name', act['id'])
                for l in reversed(langs_to_check):
                    lk = f'Name[{l}]'
                    if lk in act:
                        best_name = act[lk]
                act['name'] = best_name

            name = entry_extra.get('Name', '')
            for l in reversed(langs_to_check):
                lk = f'Name[{l}]'
                if lk in entry_extra:
                    name = entry_extra[lk]

            generic = entry_extra.get('GenericName', '')
            for l in reversed(langs_to_check):
                lk = f'GenericName[{l}]'
                if lk in entry_extra:
                    generic = entry_extra[lk]

            cats_raw = entry_extra.get('Categories', '')
            cats = [x for x in cats_raw.split(';') if x]

            kw_raw = entry_extra.get('Keywords', '')
            for l in reversed(langs_to_check):
                lk = f'Keywords[{l}]'
                if lk in entry_extra:
                    kw_raw = entry_extra[lk]
            kw = [x for x in kw_raw.split(';') if x]

            app_id = fname[:-8]
            hide = False
            if only_in is not None and not any(x in desktops for x in only_in):
                hide = True
            if not_in is not None and any(x in desktops for x in not_in):
                hide = True

            is_local = (base_dir == os.path.join(xdg_data_home, 'applications')) or (home in base_dir)
            icon = entry_extra.get('Icon', '')
            startup_wm_class = entry_extra.get('StartupWMClass', '')

            out = {"id": app_id, "hide": hide, "actions": actions_list}
            if icon:             out['icon'] = icon
            if startup_wm_class: out['startup_class'] = startup_wm_class
            if name:             out['name'] = name
            if generic:          out['generic'] = generic
            if cats:             out['cats'] = cats
            if kw:               out['kw'] = kw
            if is_local:         out['is_local'] = True
            out['path'] = fpath
            print(json.dumps(out))

if __name__ == '__main__':
    parse_desktop_entries()
