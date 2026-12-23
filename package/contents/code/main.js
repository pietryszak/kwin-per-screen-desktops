// Per-screen desktops for KWin - AI-generated (Claude by Anthropic).
//
// Needs Plasma 6.7+ on Wayland with "Switch desktops independently for each screen".
//
// KWin has one shared list of virtual desktops; every screen shows one of them. This script
// gives each screen its own block of up to ten desktops, named "<screen>-<number>"
// ("1-3" is desktop 3 of screen 1). Like in i3, a desktop is created when it is first
// used and removed again once it is empty and no longer shown - KWin allows only 25
// desktops in total.
//
// Screen numbers are tied to output names, so they stay put when a monitor is switched
// off: the list comes from the "Screens" entry in the [Script-per-screen-desktops] group
// of kwinrc (e.g. Screens=DP-1,DP-2,HDMI-A-1); screens that are not listed are added in
// Plasma's screen order.

const SLOTS = 10;
const NAME = /^(\d+)-(\d+)$/;
// Shift+digit reaches KWin as the shifted symbol (US and Polish layouts)
const DIGITS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"];
const SHIFTED = ["!", "@", "#", "$", "%", "^", "&", "*", "(", ")"];

let busy = false;
// output names; the position in this list is the screen number
const blocks = String(readConfig("Screens", "")).split(",").map(name => name.trim()).filter(name => name.length > 0);

function learnScreens() {
    for (const output of workspace.screenOrder) {
        if (blocks.indexOf(output.name) === -1) {
            blocks.push(output.name);
        }
    }
}

// The connected output with the given screen number, or null.
function outputFor(screen) {
    if (screen >= blocks.length) {
        return null;
    }
    for (const output of workspace.screens) {
        if (output.name === blocks[screen]) {
            return output;
        }
    }
    return null;
}

function keyOf(desktop) {
    const match = NAME.exec(desktop.name);
    if (!match) {
        return null;
    }
    const screen = parseInt(match[1], 10) - 1;
    const slot = parseInt(match[2], 10);
    if (screen < 0 || slot < 1 || slot > SLOTS) {
        return null;
    }
    return { screen: screen, slot: slot, order: screen * 100 + slot };
}

function nameFor(screen, slot) {
    return (screen + 1) + "-" + slot;
}

function find(screen, slot) {
    const name = nameFor(screen, slot);
    for (const desktop of workspace.desktops) {
        if (desktop.name === name) {
            return desktop;
        }
    }
    return null;
}

function isOn(window, desktop) {
    for (const d of window.desktops) {
        if (d.id === desktop.id) {
            return true;
        }
    }
    return false;
}

// Helpers such as xwaylandvideobridge keep a fully transparent window open all the time.
function invisible(window) {
    return window.opacity === 0;
}

function inUse(desktop) {
    for (const output of workspace.screens) {
        const current = workspace.currentDesktopForScreen(output);
        if (current && current.id === desktop.id) {
            return true;
        }
    }
    for (const window of workspace.windowList()) {
        if (!window.deleted && !invisible(window) && isOn(window, desktop)) {
            return true;
        }
    }
    return false;
}

// Remove the script's own desktops that are empty and not shown anywhere.
function cleanup() {
    if (busy) {
        return;
    }
    busy = true;
    try {
        for (const desktop of workspace.desktops.slice()) {
            if (workspace.desktops.length <= 1) {
                break;
            }
            if (keyOf(desktop) !== null && !inUse(desktop)) {
                workspace.removeDesktop(desktop);
            }
        }
    } finally {
        busy = false;
    }
}

function create(screen, slot) {
    const order = screen * 100 + slot;
    let position = workspace.desktops.length;
    for (let i = 0; i < workspace.desktops.length; i++) {
        const key = keyOf(workspace.desktops[i]);
        if (key !== null && key.order > order) {
            position = i;
            break;
        }
    }
    workspace.createDesktop(position, nameFor(screen, slot));
    return find(screen, slot);
}

function ensure(screen, slot) {
    let desktop = find(screen, slot);
    if (!desktop) {
        desktop = create(screen, slot);
    }
    if (!desktop) {
        // the limit of desktops is reached: make room and try once more
        cleanup();
        desktop = create(screen, slot);
    }
    return desktop;
}

// Give the keyboard focus to the screen: to its topmost window on the desktop, or to
// the desktop background if there is none.
function activate(output, desktop) {
    const order = workspace.stackingOrder;
    for (let i = order.length - 1; i >= 0; i--) {
        const window = order[i];
        if (window.deleted || window.minimized || invisible(window) || !window.wantsInput || window.output !== output) {
            continue;
        }
        if (!window.normalWindow && !window.dialog) {
            continue;
        }
        if (window.onAllDesktops || isOn(window, desktop)) {
            workspace.activeWindow = window;
            return;
        }
    }
    for (const window of order) {
        if (window.desktopWindow && window.output === output) {
            workspace.activeWindow = window;
            return;
        }
    }
}

function switchTo(screen, slot) {
    const output = outputFor(screen);
    if (!output) {
        return;
    }
    const desktop = ensure(screen, slot);
    if (!desktop) {
        return;
    }
    workspace.setCurrentDesktopForScreen(desktop, output);
    const active = workspace.activeWindow;
    if (!active || active.output !== output || active.desktopWindow
        || !(active.onAllDesktops || isOn(active, desktop))) {
        activate(output, desktop);
    }
    tidy.start();
}

// Send the active window to a desktop of a screen; the focus stays where it was.
function sendTo(screen, slot) {
    const window = workspace.activeWindow;
    const output = outputFor(screen);
    if (!window || window.specialWindow || !output) {
        return;
    }
    const fromOutput = window.output;
    const fromDesktop = workspace.currentDesktopForScreen(fromOutput);
    const target = ensure(screen, slot);
    if (!target) {
        return;
    }
    if (window.output !== output) {
        workspace.sendClientToScreen(window, output);
    }
    window.desktops = [target];
    const stillShownHere = output === fromOutput && fromDesktop && fromDesktop.id === target.id;
    if (!stillShownHere && fromDesktop) {
        activate(fromOutput, fromDesktop);
    }
    tidy.start();
}

// Bring the session into the scheme: default-named desktops become the desktops of
// screen 1; a window that sits on a screen but on a desktop of another screen's block
// (an existing session, or windows KWin moved because their monitor went away) moves to
// the same number in the block of the screen it is on; and a screen that shows a desktop
// of another block switches to the same number in its own.
function adopt() {
    if (busy) {
        return;
    }
    busy = true;
    try {
        learnScreens();
        const desktops = workspace.desktops;
        for (let i = 0; i < desktops.length && i < SLOTS; i++) {
            const match = /^(Desktop|Pulpit) (\d+)$/.exec(desktops[i].name);
            if (match && parseInt(match[2], 10) === i + 1 && !find(0, i + 1)) {
                desktops[i].name = nameFor(0, i + 1);
            }
        }

        for (const window of workspace.windowList()) {
            if (window.deleted || window.specialWindow || window.onAllDesktops) {
                continue;
            }
            const screen = blocks.indexOf(window.output.name);
            if (screen < 0) {
                continue;
            }
            const moved = [];
            let changed = false;
            for (const desktop of window.desktops) {
                const key = keyOf(desktop);
                const own = (key !== null && key.screen !== screen) ? ensure(screen, key.slot) : null;
                if (own) {
                    changed = true;
                    if (moved.indexOf(own) === -1) {
                        moved.push(own);
                    }
                } else if (moved.indexOf(desktop) === -1) {
                    moved.push(desktop);
                }
            }
            if (changed) {
                window.desktops = moved;
            }
        }

        for (const output of workspace.screens) {
            const screen = blocks.indexOf(output.name);
            const current = workspace.currentDesktopForScreen(output);
            const key = current ? keyOf(current) : null;
            if (screen >= 0 && key !== null && key.screen !== screen) {
                const own = ensure(screen, key.slot);
                if (own) {
                    workspace.setCurrentDesktopForScreen(own, output);
                }
            }
        }
    } finally {
        busy = false;
    }
    cleanup();
}

function register(screen, switchModifier, sendModifier, keys) {
    for (let i = 0; i < SLOTS; i++) {
        const slot = i + 1;
        registerShortcut(
            "Per-screen desktops: switch screen " + (screen + 1) + " to desktop " + slot,
            "Per-screen desktops: switch screen " + (screen + 1) + " to desktop " + slot,
            switchModifier + keys[i],
            function () { switchTo(screen, slot); });
        registerShortcut(
            "Per-screen desktops: send window to screen " + (screen + 1) + " desktop " + slot,
            "Per-screen desktops: send window to screen " + (screen + 1) + " desktop " + slot,
            sendModifier + keys[i],
            function () { sendTo(screen, slot); });
    }
}

register(0, "Meta+", "Meta+Ctrl+", DIGITS);
register(1, "Meta+", "Meta+Ctrl+", SHIFTED);
register(2, "Meta+Alt+", "Meta+Ctrl+Alt+", DIGITS);

// A screen only ever shows desktops of its own block: if something else (the stock
// pager, KWin's own desktop shortcuts, ...) puts it on a desktop of another screen, it
// goes to the same number in its own block instead.
function enforce() {
    for (const output of workspace.screens) {
        const screen = blocks.indexOf(output.name);
        const current = workspace.currentDesktopForScreen(output);
        const key = current ? keyOf(current) : null;
        if (screen >= 0 && key !== null && key.screen !== screen) {
            const own = ensure(screen, key.slot);
            if (own) {
                workspace.setCurrentDesktopForScreen(own, output);
            }
        }
    }
}

// Tidying up is deferred, so desktops are never switched or removed while KWin is still
// in the middle of announcing a change.
const tidy = new QTimer();
tidy.interval = 50;
tidy.singleShot = true;
tidy.timeout.connect(function () {
    enforce();
    cleanup();
});

// When monitors come and go, KWin moves windows around; adopt them once it has settled.
const settle = new QTimer();
settle.interval = 1500;
settle.singleShot = true;
settle.timeout.connect(adopt);

workspace.currentDesktopChanged.connect(function () { tidy.start(); });
workspace.windowRemoved.connect(function () { tidy.start(); });
workspace.screensChanged.connect(function () { settle.start(); });

adopt();
