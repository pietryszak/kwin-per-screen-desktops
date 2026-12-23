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
    gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
        --method org.kde.PlasmaShell.evaluateScript "
        var out = [];
        panels().forEach(function (panel) {
            panel.currentConfigGroup = ['General'];
            var order = String(panel.readConfig('AppletOrder')).split(';');
            var present = panel.widgets('$2').length > 0;
            panel.widgets('$1').forEach(function (old) {
                if (!present) {
                    // A hidden widget has no usable position (the stock pager hides itself
                    // while there is one desktop), so aim at the end of the last visible
                    // widget in front of it.
                    var x = 0, y = 0;
                    order.slice(0, Math.max(0, order.indexOf(String(old.id)))).forEach(function (id) {
                        var before = panel.widgetById(Number(id));
                        var g = before ? before.geometry : null;
                        if (g && g.width > 0 && g.height > 0) {
                            x = g.x + g.width - 1;
                            y = g.y + g.height - 1;
                        }
                    });
                    panel.addWidget('$2', x, y, 0, 0);
                    present = true;
                }
                old.remove();
                out.push('panel ' + panel.id + ': $1 -> $2');
            });
        });
        print(out.join(', '));"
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
