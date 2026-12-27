#!/bin/sh
# Runs on the NAC as root, from the unpacked package. Backup and its check first, changes later.
set -u
R="${NAC_ROOT:-}"   # for tests on a PC only
SRC=$(cd "$(dirname "$0")" && pwd)
QML="$R/media/datastore/ui/HMIApplications/Vehicle/ClimateHMILib/qml/ClimateHMILib"
BAK="$R/media/datastore/ui/przyciski-klimy.orig.tgz"
REMOUNT="$R/usr/bin/ovip-ssw-remount-eMMC.sh"
fail() { echo "ERROR: $*"; exit 1; }
[ "$(id -u)" = "0" ] || [ -n "$R" ] || fail "root needed"
for n in sha256sum awk gzip tar df; do which $n >/dev/null 2>&1 || fail "program $n is missing, nothing was changed"; done
[ -d "$QML" ] || fail "$QML not found"
[ -x "$REMOUNT" ] || fail "$REMOUNT not found"
( cd "$SRC/nowe" && sha256sum -c ../nowe.sumy >/dev/null 2>&1 ) || fail "damaged package, nothing was changed"
free=$(df -k "$QML" | tail -n 1 | awk '{print $4}')
[ "$free" -gt 20480 ] || fail "not enough space (${free} KB)"
ORYG=$(awk '{print $2}' "$SRC/oryginaly.sumy")

# The backup must hold the factory files of 21.08.90.52, otherwise stop.
check_backup() {
    rm -rf "$SRC/spr"; mkdir "$SRC/spr" && gzip -t "$1" && tar xzf "$1" -C "$SRC/spr" &&
    ( cd "$SRC/spr" && sha256sum -c "$SRC/oryginaly.sumy" >/dev/null 2>&1 )
}
trap '"$REMOUNT" RWRO >/dev/null 2>&1' EXIT
if [ -f "$BAK" ]; then
    check_backup "$BAK" || fail "the existing backup is wrong: $BAK, nothing was changed"
    "$REMOUNT" RORW
else
    ( cd "$QML" && sha256sum -c "$SRC/oryginaly.sumy" >/dev/null 2>&1 ) || fail "the files on the NAC are not the factory ones of 21.08.90.52, nothing was changed"
    "$REMOUNT" RORW
    tar czf "$BAK.tmp" -C "$QML" $ORYG && check_backup "$BAK.tmp" && mv "$BAK.tmp" "$BAK" && sync || { rm -f "$BAK.tmp"; fail "backup failed, nothing was changed"; }
fi
echo "backup on the NAC checked: $BAK"

install_files() {
    # new files first, then the factory ones that use them
    for f in $(cd "$SRC/nowe" && ls Klima*) $ORYG; do
        cp "$SRC/nowe/$f" "$QML/$f.nowy" && chmod 644 "$QML/$f.nowy" && mv -f "$QML/$f.nowy" "$QML/$f" || return 1
    done
    sync
    ( cd "$QML" && sha256sum -c "$SRC/nowe.sumy" >/dev/null 2>&1 )
}
if ! install_files; then
    echo "Installing failed, restoring the originals..."
    sh "$SRC/revert.sh"
    fail "the buttons were not installed"
fi
echo "DONE: buttons installed, checksums match."
echo "Now: ignition OFF, wait until the NAC and ESP LEDs go out, ignition ON. Never use 'reboot'."
