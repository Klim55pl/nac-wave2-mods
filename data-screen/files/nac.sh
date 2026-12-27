#!/bin/sh
# Strona NAC: otworz | czytaj | zamknij. Pisze tylko do /tmp/dane-auta.
K=/tmp/dane-auta
U="file://$K/strona.html"
wyw() { dbus-send --system --print-reply --reply-timeout=5000 --dest="$B" "$@" 2>&1; }
okno() {
  B=$(dbus-send --system --print-reply --dest=org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus.ListNames 2>/dev/null | grep -o 'conn\.brw\.Browser[0-9][0-9]*' | head -n 1)
  [ -n "$B" ] || return 1
  N=$(wyw /Browser conn.brw.IBrowser.getPageWindows | grep -o 'int64 [0-9]*' | head -n 1 | cut -d' ' -f2)
  [ -n "$N" ] || return 1
  P="/Browser/IWebPageWindow$N"; I=conn.brw.IWebPageWindow
}
napis() { sed -n 's/^ *string "\(.*\)"$/\1/p' | head -n 1; }
pokaz() { dbus-send --system --type=method_call --dest=com.ovip.hmi.PortalBrowserService /OPortalBrowserHMIService com.ovip.hmi.PortalBrowserHMIService.sltShowPortalBrowserScreen int32:0; }
zaladuj() { wyw "$P" "$I.load" "string:$1" | grep -q 'int32 0'; }

case "$1" in
otworz)
  if ! okno; then
    pokaz; i=0
    while [ $i -lt 20 ]; do sleep 1; okno && break; i=$((i+1)); done
    okno || { echo "BLAD: przegladarka NAC nie dziala. Otworz raz aplikacje polaczone na ekranie i powtorz."; exit 1; }
  fi
  stary=$(wyw "$P" "$I.getUrl" | napis)
  # adres moze zawierac dane auta: zostaje na NAC, nie jest wypisywany
  [ "$stary" = "$U" ] || printf '%s' "$stary" > $K/poprzedni
  zaladuj "$U" || { echo "BLAD: przegladarka odrzucila strone."; exit 1; }
  sleep 1; pokaz; echo "GOTOWE: strona otwarta" ;;
pokaz) pokaz ;;
czytaj)
  okno || { echo "BLAD: przegladarka NAC nie dziala"; exit 1; }
  t=$(wyw "$P" "$I.getTitle" | napis)
  case "$t" in DANE*) echo "$t" ;; *) echo "BLAD: na ekranie jest inna strona" ;; esac ;;
zamknij)
  stary=$(cat $K/poprzedni 2>/dev/null)
  [ -n "$stary" ] || stary=file:///usr/share/brw/local/index.html
  if okno; then
    zaladuj "$stary" || { echo "BLAD: nie wrocila poprzednia strona. Wystarczy wylaczyc i wlaczyc zaplon."; exit 1; }
  fi
  rm -rf /tmp/dane-auta; echo "GOTOWE: strona zamknieta, pliki usuniete" ;;
esac
