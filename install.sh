#!/bin/bash
# Installs (or updates) the KWin script "per-screen-desktops" for the current user.
# AI-generated - see README.md. Needs a Plasma 6.7+ Wayland session.
set -euo pipefail

id=per-screen-desktops
here=$(dirname "$(readlink -f "$0")")

for tool in kpackagetool6 gdbus kwriteconfig6 kreadconfig6 kscreen-doctor kwin_wayland python3; do
    command -v "$tool" >/dev/null || { echo "Missing: $tool"; exit 1; }
done
if [ "${XDG_SESSION_TYPE:-}" != wayland ]; then
    echo "This needs a Plasma Wayland session."
    exit 1
fi
version=$(kwin_wayland --version | awk '{print $2}')
if [ "$(printf '%s\n' 6.7 "$version" | sort -V | head -1)" != 6.7 ]; then
    echo "KWin $version is too old: per-screen desktops need Plasma 6.7 or newer."
    exit 1
fi

# 1. Let every screen switch desktops on its own.
if [ "$(kreadconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops)" != true ]; then
    kwriteconfig6 --file kwinrc --group Windows --key PerOutputVirtualDesktops true
    echo "Enabled 'Switch desktops independently for each screen'."
fi

# 2. Screen numbers follow the current screen order (priority) and then stay tied to the
#    output names. Edit the Screens entry in kwinrc to renumber them.
screens=$(kreadconfig6 --file kwinrc --group "Script-$id" --key Screens)
if [ -z "$screens" ]; then
    screens=$(kscreen-doctor -o | sed 's/\x1b\[[0-9;]*m//g' |
        awk '/^Output:/{name=$3} /priority/{print $2, name}' | sort -n | awk '{print $2}' | paste -sd,)
    kwriteconfig6 --file kwinrc --group "Script-$id" --key Screens "$screens"
fi
echo "Screen numbers: $screens"

# 3. Release the keys from the actions that use them now (remembered for uninstall.sh).
backup="$HOME/.config/kglobalshortcutsrc.before-$id"
[ -e "$backup" ] || cp "$HOME/.config/kglobalshortcutsrc" "$backup"
python3 "$here/shortcuts.py" free

# 4. Install the script and (re)start it.
if [ -d "$HOME/.local/share/kwin/scripts/$id" ]; then
    kpackagetool6 --type=KWin/Script --upgrade "$here/package" >/dev/null
    kwriteconfig6 --file kwinrc --group Plugins --key "${id}Enabled" false
    gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null
    sleep 1
else
    kpackagetool6 --type=KWin/Script --install "$here/package" >/dev/null
fi
kwriteconfig6 --file kwinrc --group Plugins --key "${id}Enabled" true
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null
sleep 2

# 5. Make sure every action of the script has its key.
python3 "$here/shortcuts.py" assign

echo
echo "Done. Meta+digit switches screen 1, Meta+Shift+digit screen 2, Meta+Alt+digit screen 3;"
echo "add Ctrl to send the active window there. To undo: $here/uninstall.sh"
