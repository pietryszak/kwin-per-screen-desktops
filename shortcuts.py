#!/usr/bin/env python3
"""Global shortcut handling for the KWin script "per-screen-desktops" (AI-generated).

  shortcuts.py free     release the keys the script needs from the actions that hold them
                        now and remember them for "restore"
  shortcuts.py assign   give the script's (already registered) actions their keys
  shortcuts.py restore  give the released keys back to their former actions
  shortcuts.py list     show the script's actions and their current keys
"""
import json
import os
import sys

from gi.repository import Gio, GLib

META, CTRL, ALT = 0x10000000, 0x04000000, 0x08000000
DIGITS = "1234567890"
SHIFTED = "!@#$%^&*()"  # Shift+digit on US and Polish layouts
COMPONENT = "kwin"
STATE = os.path.expanduser("~/.local/share/per-screen-desktops/released-shortcuts.json")

bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)


def call(method, signature, *args, reply=None):
    result = bus.call_sync("org.kde.kglobalaccel", "/kglobalaccel", "org.kde.KGlobalAccel", method,
                           GLib.Variant(signature, args), reply, Gio.DBusCallFlags.NONE, 5000, None)
    return result.unpack() if result is not None else None


def actions():
    """name of every action of the script -> key code"""
    table = {}
    for screen, (switch, send, keys) in enumerate([(META, META | CTRL, DIGITS),
                                                   (META, META | CTRL, SHIFTED),
                                                   (META | ALT, META | CTRL | ALT, DIGITS)], start=1):
        for slot, key in enumerate(keys, start=1):
            table[f"Per-screen desktops: switch screen {screen} to desktop {slot}"] = switch | ord(key)
            table[f"Per-screen desktops: send window to screen {screen} desktop {slot}"] = send | ord(key)
    return table


def owners(key):
    """(component, action, component name, action name, keys) of the actions using this key"""
    (found,) = call("globalShortcutsByKey", "((ai)(i))", ([key, 0, 0, 0],), (0,))
    return [(c, a, cf, af, keys) for (a, af, c, cf, _ctx, _ctxf, keys, _default) in found]


def set_keys(action_id, keys):
    call("setForeignShortcutKeys", "(asa(ai))", list(action_id), [([key, 0, 0, 0],) for key in keys])


def free():
    released = []
    if os.path.exists(STATE):
        released = json.load(open(STATE))
    mine = actions()
    for name, key in mine.items():
        for component, action, component_name, action_name, keys in owners(key):
            if component == COMPONENT and action in mine:
                continue
            print(f"releasing {key:#x} from {component_name}: {action_name}")
            set_keys((component, action, component_name, action_name), [k for k in keys if k != key])
            if not any(r["id"][:2] == [component, action] for r in released):
                released.append({"id": [component, action, component_name, action_name], "keys": keys})
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    json.dump(released, open(STATE, "w"), indent=1)


def current_keys(name):
    (keys,) = call("shortcutKeys", "(as)", [COMPONENT, name, "KWin", name])
    return [seq[0][0] for seq in keys if seq[0] and seq[0][0]]


def assign():
    missing = 0
    for name, key in actions().items():
        if current_keys(name) != [key]:
            set_keys((COMPONENT, name, "KWin", name), [key])
        if current_keys(name) != [key]:
            missing += 1
            print(f"could not assign {key:#x} to: {name}")
    print(f"{len(actions()) - missing} of {len(actions())} shortcuts assigned")
    return 1 if missing else 0


def restore():
    if not os.path.exists(STATE):
        return
    for entry in json.load(open(STATE)):
        print(f"restoring {entry['id'][2]}: {entry['id'][3]}")
        set_keys(entry["id"], entry["keys"])
    os.remove(STATE)


def show():
    for name, key in actions().items():
        print(f"{name}: {[hex(k) for k in current_keys(name)]} (wanted {key:#x})")


if __name__ == "__main__":
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    sys.exit({"free": free, "assign": assign, "restore": restore, "list": show}.get(command, lambda: print(__doc__))() or 0)
