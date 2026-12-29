# Mody do PSA NAC Wave 2

[English](README.md) | **Polski**

Dwa niezależne dodatki do fabrycznego ekranu NAC. Możesz wgrać jeden albo oba.

| Mod | Co robi |
|---|---|
| **`climate-buttons`** | przyciski `− temperatura +` i `− nawiew +` w górnym pasku, bez otwierania ekranu klimatyzacji |
| **`data-screen`** | własny ekran z danymi auta, otwierany tapnięciem w temperaturę zewnętrzną |

**Przyciski klimatyzacji**

![Przyciski klimatyzacji](docs/climate-buttons.png)

![Przyciski klimatyzacji, pełny ekran](docs/climate-buttons-full.png)

**Ekran z danymi**

![Ekran z danymi](docs/data-screen.png)

*Zrzuty z auta na postoju, przebieg zamazany.*

Obecna wersja z **temperaturą oleju**, podgląd z PC z przykładowymi liczbami:

![Ekran z temperaturą oleju](docs/data-screen-oil.png)

Moje pozostałe projekty do Wave 2:
[motywy ikon](https://github.com/Klim55pl/nac-wave2-gt-theme) i
[logotypy polskich stacji radiowych](https://github.com/Klim55pl/nac-wave2-polish-radio-logos).

## Co sprawdzono

Jedno auto: **Peugeot 308 II (T9) SW GT Line 2019, 1.5 BlueHDi, EAT8, NAC Wave 2, firmware `21.08.90.52`**, motyw Pixel.

| | Stan |
|---|---|
| Przyciski klimatyzacji | ✅ działają w aucie |
| Ekran z danymi, postój z pracującym silnikiem | ✅ działa w aucie |
| Ekran z danymi podczas jazdy | ✅ działa, kilka jazd |
| Prędkość | ok. 3 km/h niższa niż na zegarach (na oko); ⚠️ nieporównana z GPS |
| Ekran z danymi przy długiej pracy | ⚠️ niezmierzone |
| Obroty i temperatura płynu | ✅ zgodne z zegarami |
| Temperatura oleju | ✅ różnica do 1,2 °C od sterownika silnika przez OBD, tylko w zakresie 41–44 °C; ⚠️ gorący olej niesprawdzony |
| Spalanie chwilowe | ✅ przelicznik i jednostka (l/100 km) potwierdzone w aucie |
| Android Auto i CarPlay | ⚠️ niesprawdzone |
| `install.ps1` i `build.py` z tego repozytorium | 🖥️ tylko symulacja NAC na PC; budują pliki identyczne z działającymi w aucie |

Na innym firmware `build.py` i instalator odmówią pracy, bo sprawdzają sumy fabrycznych plików.

## Zanim zaczniesz

- NAC Wave 2 z **rootem** przez [ludwig-v/open-my-nac](https://github.com/ludwig-v/open-my-nac). Skrypt korzysta z powłoki na porcie 31337.
- Windows i Python 3, bez dodatkowych bibliotek.
- Auto na postoju, silnik pracuje przez cały czas połączenia. W trybie eco Wi-Fi się zrywa.

> ⚠️ **Nigdy nie restartuj NAC-a komendą `reboot`** (ryzyko pętli restartów), tylko zapłonem.
> Ekranu z danymi nie obsługuj podczas jazdy. Robisz to na własną odpowiedzialność.

## Wgranie

Repozytorium nie zawiera plików PSA. Paczkę budujesz z plików skopiowanych z własnego NAC. Połącz laptop z Wi-Fi
`OPEN-MY-NAC`. Przykład dla `climate-buttons`; dla ekranu wpisz `data-screen`.

**1. Skopiuj pliki z NAC** (niczego nie zmienia, kopia trafia do `backups/`):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons -Backup
```

**2. Zbuduj paczkę:**

```powershell
python build.py climate-buttons
```

**3. Wgraj:**

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons
```

Poczekaj na `DONE:`. Potem zapłon OFF, odczekaj, aż zgasną diody NAC i ESP, zapłon ON.

Skrypt sam szuka NAC pod adresami `192.168.4.2`–`.8`. Możesz też podać adres: `-Ip 192.168.4.4`.

## Cofnięcie

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons -Revert
```

Potrzebna jest zbudowana paczka, więc nie usuwaj plików `.tgz`. Fabryczne pliki leżą też na NAC, nie usuwaj ich:
`/media/datastore/ui/przyciski-klimy.orig.tgz` oraz plik `.orig` w `/media/datastore/ui/ekran-auta/`.

## Jak to działa

**Przyciski klimatyzacji.** Pasek i ekran klimatyzacji to dwa osobne procesy. Pasek zapisuje kliknięcia do pliku
w `/tmp`, a odbiornik dodany do fabrycznego ekranu klimatyzacji wywołuje te same funkcje, co jego własne przyciski.
Gdy odbiornik nie odpowiada, zostaje fabryczny pasek.

- Strona pasażera podąża za kierowcą.
- W pasku nie ma fabrycznego napisu A/C.
- Tapnięcie w środek nadal otwiera pełny ekran klimatyzacji.

**Ekran z danymi.** Zwykła strona HTML w przeglądarce NAC. Pokazuje prędkość, obroty, spalanie, paliwo, zasięg,
temperaturę płynu, oleju i zewnętrzną, dwie trasy, prędkość maksymalną i przebieg. Część wartości podaje fabryczny obiekt
`Car`, resztę mały program [`sygnaly.c`](data-screen/sygnaly.c).

- Program tylko czyta (`getSignals`), raz na sekundę. Przy błędzie kończy pracę i nie próbuje ponownie.
- `Car.GetFuelLevel` to procent zbiornika, choć jednostka mówi o litrach. Strona przelicza go dla zbiornika 53 l
  (`BAK` w `strona.html`; w innym aucie zmień). Przeliczona wartość nie jest jeszcze sprawdzona w aucie.
- Zaraz po starcie NAC strona otwiera się po około 75 sekundach, bo przeglądarka NAC wolno wstaje.
- Mod dodaje trzy jednostki systemd w `/etc/systemd/system`.

| Sygnał | Znaczenie | Przelicznik | Pewność |
|---|---|---|---|
| 328 | temperatura płynu | surowa − 40 | zgodna z zegarem |
| 330 | temperatura zewnętrzna | surowa / 2 − 40 | zgodna z paskiem w dwóch punktach |
| 295 | obroty | surowa / 8 | dzielnik dobrany, zgodne z zegarem |
| 410 | temperatura oleju | surowa − 40, 255 = brak | zgodna ze sterownikiem silnika przy 41–44 °C |
| 595 | spalanie chwilowe | surowa / 10, l/100 km | potwierdzone w aucie |
| 646–651 | trasy: dystans, spalanie, prędkość | różne | zgodne z wyświetlaczem między zegarami; kolejność tras 1 i 2 niepotwierdzona |

Program możesz zbudować sam (Zig 0.13.0), w folderze `data-screen`:

```powershell
zig cc -target arm-linux-musleabi -mcpu=cortex_a9 -static -Os -s -Wall -Wextra -o files/sygnaly sygnaly.c
```

Komentarze i nazwy w kodzie są po polsku.

## Gdy pojawi się `ERROR`

- **„nothing was changed”**: na NAC nic się nie zmieniło. Popraw przyczynę i spróbuj ponownie.
- **„run it again”**: powtórz to samo polecenie.
- **Zerwane Wi-Fi**: połącz się ponownie i powtórz to samo polecenie.

## Źródła i prawa

- [ludwig-v/open-my-nac](https://github.com/ludwig-v/open-my-nac): root i powłoka.
- [Angels-group/nac_wave_reborn](https://github.com/Angels-group/nac_wave_reborn): opis usługi sygnałów NAC (`getSignals`)
  oraz numery sygnałów temperatury płynu, temperatury zewnętrznej i obrotów. `sygnaly.c` napisałem osobno, bez kodu z tamtego projektu.
  Samego Reborn nie instalowałem. [Moje wyniki z auta](https://github.com/Angels-group/nac_wave_reborn/issues/1).
- [morcibacsi/psa-nac-toolbox](https://github.com/morcibacsi/psa-nac-toolbox) i
  [PSAVanCanBridge](https://github.com/morcibacsi/PSAVanCanBridge): znaczenie i przelicznik temperatury oleju w ramce CAN `0x161`.
- [ludwig-v/psa-nac-firmware-reverse-engineering](https://github.com/ludwig-v/psa-nac-firmware-reverse-engineering): rozpakowanie firmware.
- [kevinbioj/psa-nac-wave2-system-tweaks](https://github.com/kevinbioj/psa-nac-wave2-system-tweaks): wzór bezpiecznego postępowania przy modach Wave 2.

Narzędzia powstały z pomocą AI. Mój kod jest na licencji [MIT](LICENSE). Nie publikuj folderu `backups/` ani zbudowanych
paczek `.tgz`, bo zawierają kod PSA. Szczegóły: [NOTICE](NOTICE).
