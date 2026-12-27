#!/bin/sh
# Runs on the NAC as root. Restores the factory temperature file and removes everything install.sh added.
set -u
R="${NAC_ROOT:-}"
SRC=$(cd "$(dirname "$0")" && pwd)
F=SETTINGS_0002_Group_OutsideTemperatureLogic.qml
QML="$R/media/datastore/ui/HMIApplications/UIFramework/UIFwkApplications/HMIInternalApplication/qml/StatusBar"
CEL="$R/media/datastore/ui/ekran-auta"
SYS="$R/etc/systemd/system"
REMOUNT="$R/usr/bin/ovip-ssw-remount-eMMC.sh"
fail() { echo "ERROR: $*"; exit 1; }
sum_of() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }
ORYG=$(cat "$SRC/oryginal.suma")
touch "$SYS/.proba" 2>/dev/null || mount -o remount,rw / || fail "system partition is read-only"
rm -f "$SYS/.proba"
trap '"$REMOUNT" RWRO >/dev/null 2>&1' EXIT
"$REMOUNT" RORW
if [ "$(sum_of "$QML/$F")" != "$ORYG" ]; then
    [ "$(sum_of "$CEL/$F.orig")" = "$ORYG" ] || fail "the backup of the temperature file is wrong, nothing was changed"
    cp "$CEL/$F.orig" "$QML/$F.nowy" && chmod 644 "$QML/$F.nowy" && mv -f "$QML/$F.nowy" "$QML/$F"; sync
    [ "$(sum_of "$QML/$F")" = "$ORYG" ] || fail "wrong checksum after restoring, run it again"
fi
rm -f "$SYS/lazy.target.wants/ekran-auta.path" "$QML/$F.nowy"
for f in ekran-auta.path ekran-auta.service ekran-dane.service; do rm -f "$SYS/$f" "$SYS/$f.nowy"; done
for f in strona.html nac.sh start.sh dane.sh sygnaly "$F.orig"; do rm -f "$CEL/$f" "$CEL/$f.nowy"; done
rmdir "$CEL" 2>/dev/null; sync
echo "DONE: factory status bar restored, added files removed."
echo "Now: ignition OFF, wait until the NAC and ESP LEDs go out, ignition ON. Never use 'reboot'."
