#!/bin/sh
# Jedno pytanie o adres, jedno polaczenie, bez ponawiania. sygnaly tylko czyta i konczy po 12 h albo przy bledzie.
K=/tmp/dane-auta
a=$(dbus-send --system --print-reply=literal --reply-timeout=3000 --dest=com.contiautomotive.sensor /com/contiautomotive/sensor com.contiautomotive.sensor.ISensorConnection.getSockAddress 2>&1 | sed 's/^ *//')
case "$a" in
  unix:path=*) a=${a#unix:path=}; a=${a%%,*} ;;
  *) echo "brak adresu: $a" > $K/sygnaly.log; exit 0 ;;
esac
exec $K/sygnaly "$a" $K/dane.js 43200 328 295 330 410 595 646 647 648 649 650 651 2> $K/sygnaly.log
