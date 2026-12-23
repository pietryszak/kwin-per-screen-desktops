#!/bin/bash
# pager.sh install   install the per-screen pager widget and put it in place of the stock
#                    pager in every panel
# pager.sh remove    put the stock pager back and remove the widget
# AI-generated - see README.md.
set -euo pipefail

id=local.perscreendesktops.pager
stock=org.kde.plasma.pager
here=$(dirname "$(readlink -f "$0")")

swap() { # swap <from> <to>: replace widget <from> with <to> in every panel
    qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
        var out = [];
        panels().forEach(function (panel) {
            var present = panel.widgets('$2').length > 0;
            panel.widgets('$1').forEach(function (old) {
                if (!present) {
                    var g = old.geometry;
                    panel.addWidget('$2', g.x, g.y, g.width, g.height);
                    present = true;
                }
                old.remove();
                out.push('panel ' + panel.id + ': $1 -> $2');
            });
        });
        print(out.join('\n'));"
}

case "${1:-}" in
install)
    if [ -d "$HOME/.local/share/plasma/plasmoids/$id" ]; then
        kpackagetool6 --type Plasma/Applet --upgrade "$here/pager" >/dev/null
        echo "Widget updated; panels show the new version after the next login."
    else
        kpackagetool6 --type Plasma/Applet --install "$here/pager" >/dev/null
    fi
    swap "$stock" "$id"
    ;;
remove)
    swap "$id" "$stock"
    sleep 1
    if [ -d "$HOME/.local/share/plasma/plasmoids/$id" ]; then
        kpackagetool6 --type Plasma/Applet --remove "$id" >/dev/null
    fi
    ;;
*)
    echo "usage: $0 install|remove"
    exit 1
    ;;
esac
