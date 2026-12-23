#!/bin/bash
# Removes the KWin script "per-screen-desktops" and gives the keys back. AI-generated.
set -euo pipefail

id=per-screen-desktops
here=$(dirname "$(readlink -f "$0")")

"$here/pager.sh" remove || true
kwriteconfig6 --file kwinrc --group Plugins --key "${id}Enabled" false
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null
sleep 1
if [ -d "$HOME/.local/share/kwin/scripts/$id" ]; then
    kpackagetool6 --type=KWin/Script --remove "$id" >/dev/null
fi
python3 "$here/shortcuts.py" restore
kwriteconfig6 --file kwinrc --group "Script-$id" --key Screens --delete

echo "Removed. The desktops keep their names (1-1, 2-1, ...); rename or remove them in"
echo "System Settings > Window Management > Virtual Desktops. Per-screen switching stays on."
