#!/bin/sh
# Uruchamiane przez ekran-auta.service po tapnieciu w temperature na pasku. Pisze tylko do /tmp.
S=/media/datastore/ui/ekran-auta
K=/tmp/dane-auta
rm -f /tmp/ekran-auta.start
# "text file busy" przy dzialajacym programie nie szkodzi: plik jest ten sam
mkdir -p $K && cp $S/strona.html $S/nac.sh $K/ || exit 1
[ -x $K/sygnaly ] || { cp $S/sygnaly $K/ && chmod 755 $K/sygnaly; }
systemctl --no-block start ekran-dane.service      # gdy juz dziala, nic nie robi
case "$(sh $K/nac.sh czytaj)" in
  DANE*) sh $K/nac.sh pokaz ;;                     # strona jest wczytana: tylko ja pokaz
  *) # zaraz po starcie NAC przegladarka wstaje ponad 40 s, dlatego do 4 prob po ok. 20 s
     for i in 1 2 3 4; do sh $K/nac.sh otworz && break; done ;;
esac
