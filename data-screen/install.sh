#!/bin/sh
# Runs on the NAC as root, from the unpacked package. Backup and its check first, changes later.
set -u
R="${NAC_ROOT:-}"   # for tests on a PC only
SRC=$(cd "$(dirname "$0")" && pwd)
F=SETTINGS_0002_Group_OutsideTemperatureLogic.qml
QML="$R/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StatusBar"
CEL="$R/media/datastore/ui/ekran-auta"
SYS="$R/etc/systemd/system"
REMOUNT="$R/usr/bin/ovip-ssw-remount-eMMC.sh"
fail() { echo "ERROR: $*"; exit 1; }
sum_of() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }
[ "$(id -u)" = "0" ] || fail "root needed"
[ -f "$QML/$F" ] && [ -d "$SYS/lazy.target.wants" ] && [ -x "$REMOUNT" ] || fail "different file layout on this NAC, nothing was changed"
( cd "$SRC/nowe" && sha256sum -c "$SRC/nowe.sumy" >/dev/null 2>&1 ) || fail "damaged package, nothing was changed"
ORYG=$(cat "$SRC/oryginal.suma"); JEST=$(sum_of "$QML/$F")
[ "$JEST" = "$ORYG" ] || [ "$(sum_of "$CEL/$F.orig")" = "$ORYG" ] || fail "the temperature file is not the factory one and there is no backup, nothing was changed"
[ "$(df -k "$QML" | tail -n 1 | awk '{print $4}')" -gt 20480 ] || fail "not enough space, nothing was changed"
touch "$SYS/.proba" 2>/dev/null || mount -o remount,rw / || fail "system partition is read-only, nothing was changed"
rm -f "$SYS/.proba"
trap '"$REMOUNT" RWRO >/dev/null 2>&1' EXIT
"$REMOUNT" RORW

# an unchanged file is not written again
put() { [ "$(sum_of "$1")" = "$(sum_of "$2")" ] && return 0; echo "writing: ${2##*/}"; cp "$1" "$2.nowy" && chmod "$3" "$2.nowy" && mv -f "$2.nowy" "$2"; }
install_files() {
    mkdir -p "$CEL" || return 1
    if [ "$JEST" = "$ORYG" ]; then put "$QML/$F" "$CEL/$F.orig" 644 || return 1; fi
    sync; [ "$(sum_of "$CEL/$F.orig")" = "$ORYG" ] || return 1
    echo "backup on the NAC checked: $CEL/$F.orig"
    for f in strona.html nac.sh start.sh dane.sh sygnaly; do put "$SRC/nowe/$f" "$CEL/$f" 755 || return 1; done
    for f in ekran-auta.path ekran-auta.service ekran-dane.service; do put "$SRC/nowe/$f" "$SYS/$f" 644 || return 1; done
    ln -sf /etc/systemd/system/ekran-auta.path "$SYS/lazy.target.wants/ekran-auta.path" || return 1
    put "$SRC/nowe/$F" "$QML/$F" 644 || return 1     # status bar last, when the rest is in place
    sync
    while read s n; do
        case "$n" in "$F") p="$QML/$n" ;; *.path|*.service) p="$SYS/$n" ;; *) p="$CEL/$n" ;; esac
        [ "$(sum_of "$p")" = "$s" ] || { echo "wrong checksum: $n"; return 1; }
    done < "$SRC/nowe.sumy"
}
if ! install_files; then echo "Installing failed, reverting..."; sh "$SRC/revert.sh"; fail "the screen was not installed"; fi
echo "DONE: screen installed, checksums match."
echo "Now: ignition OFF, wait until the NAC and ESP LEDs go out, ignition ON. Never use 'reboot'."
