# Mods for PSA NAC Wave 2

**English** | [Polski](README.pl.md)

Two independent additions to the stock NAC interface. Install one or both.

| Mod | What it does |
|---|---|
| **`climate-buttons`** | `− temperature +` and `− fan +` buttons in the top bar, without opening the climate screen |
| **`data-screen`** | a custom screen with car data, opened by tapping the outside temperature |

**Climate buttons**

![Climate buttons](docs/climate-buttons.png)

![Climate buttons, full screen](docs/climate-buttons-full.png)

**Data screen**

![Data screen](docs/data-screen.png)

*Screenshots from the parked car, odometer blanked. The data screen labels are in Polish.*

Current version with **oil temperature** (`OLEJ`), PC preview with sample values:

![Data screen with oil temperature](docs/data-screen-oil.png)

My other Wave 2 projects:
[icon themes](https://github.com/Klim55pl/nac-wave2-gt-theme) and
[Polish radio station logos](https://github.com/Klim55pl/nac-wave2-polish-radio-logos).

## What was tested

One car: **Peugeot 308 II (T9) SW GT Line 2019, 1.5 BlueHDi, EAT8, NAC Wave 2, firmware `21.08.90.52`**, Pixel theme.

| | Status |
|---|---|
| Climate buttons | ✅ work in the car |
| Data screen, parked with the engine running | ✅ works in the car |
| Data screen while driving | ✅ works, several drives |
| Speed | about 3 km/h lower than the speedometer (rough estimate); ⚠️ not compared with GPS |
| Data screen over long periods | ⚠️ not measured |
| Engine speed and coolant temperature | ✅ agree with the gauges |
| Oil temperature | ✅ within 1.2 °C of the engine ECU value read over OBD, at 41–44 °C only; ⚠️ hot oil not checked |
| Instant consumption | ✅ scale and unit (l/100 km) confirmed in the car |
| Android Auto and CarPlay | ⚠️ not tested |
| `install.ps1` and `build.py` from this repository | 🖥️ PC simulation of the NAC only; they build files identical to those working in the car |

On other firmware `build.py` and the installer refuse to work, because they check the checksums of the factory files.

## Before you start

- NAC Wave 2 with **root** through [ludwig-v/open-my-nac](https://github.com/ludwig-v/open-my-nac). The script uses its shell on port 31337.
- Windows and Python 3, no extra libraries.
- Car parked, engine running for the whole connection. Wi-Fi drops in eco mode.

> ⚠️ **Never restart the NAC with `reboot`** (risk of a boot loop), only with the ignition.
> Do not operate the data screen while driving. You do this at your own risk.

## Installing

The repository contains no PSA files. You build the package from files copied from your own NAC. Connect the laptop to the
`OPEN-MY-NAC` Wi-Fi. The example uses `climate-buttons`; for the screen use `data-screen`.

**1. Copy the files from the NAC** (changes nothing, the copy goes to `backups/`):

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons -Backup
```

**2. Build the package:**

```powershell
python build.py climate-buttons
```

**3. Install:**

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons
```

Wait for `DONE:`. Then ignition OFF, wait until the NAC and ESP LEDs go out, ignition ON.

The script looks for the NAC at `192.168.4.2`–`.8`. You can also give the address: `-Ip 192.168.4.4`.

## Reverting

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Mod climate-buttons -Revert
```

This needs the built package, so keep the `.tgz` files. The factory files are also kept on the NAC, do not delete them:
`/media/datastore/ui/przyciski-klimy.orig.tgz` and the `.orig` file in `/media/datastore/ui/ekran-auta/`.

## How it works

**Climate buttons.** The top bar and the climate screen are two separate processes. The bar writes the taps to a file in
`/tmp`, and a receiver added to the stock climate screen calls the same functions as its own buttons.
When the receiver does not answer, the stock bar stays.

- The passenger side follows the driver.
- The stock A/C label is not shown in the bar.
- Tapping the middle still opens the full climate screen.

**Data screen.** A plain HTML page in the NAC browser. It shows speed, engine speed, consumption, fuel, range, coolant, oil and
outside temperature, two trips, maximum speed and the odometer. Some values come from the stock `Car` object, the rest
from a small program, [`sygnaly.c`](data-screen/sygnaly.c).

- The program only reads (`getSignals`), once a second. On an error it exits and does not retry.
- `Car.GetFuelLevel` is a percentage of the tank, although the unit says litres. The page converts it using a 53 l tank
  (`BAK` in `strona.html`; change it for another car). The converted value is not checked in the car yet.
- Right after the NAC starts, the page takes about 75 seconds to open, because the NAC browser starts slowly.
- The mod adds three systemd units in `/etc/systemd/system`.

| Signal | Meaning | Conversion | Confidence |
|---|---|---|---|
| 328 | coolant temperature | raw − 40 | agrees with the gauge |
| 330 | outside temperature | raw / 2 − 40 | matches the top bar at two points |
| 295 | engine speed | raw / 8 | divisor fitted, agrees with the gauge |
| 410 | oil temperature | raw − 40, 255 = no value | matches the engine ECU at 41–44 °C |
| 595 | instant consumption | raw / 10, l/100 km | confirmed in the car |
| 646–651 | trips: distance, consumption, speed | various | match the display between the gauges; order of trips 1 and 2 not confirmed |

You can build the program yourself (Zig 0.13.0), in the `data-screen` folder:

```powershell
zig cc -target arm-linux-musleabi -mcpu=cortex_a9 -static -Os -s -Wall -Wextra -o files/sygnaly sygnaly.c
```

Comments and names in the code are in Polish.

## If you see `ERROR`

- **"nothing was changed"**: nothing changed on the NAC. Fix the cause and try again.
- **"run it again"**: repeat the same command.
- **Wi-Fi dropped**: reconnect and repeat the same command.

## Credits and rights

- [ludwig-v/open-my-nac](https://github.com/ludwig-v/open-my-nac): root and shell.
- [Angels-group/nac_wave_reborn](https://github.com/Angels-group/nac_wave_reborn): description of the NAC signal service
  (`getSignals`) and the ids of the coolant, outside temperature and engine speed signals. `sygnaly.c` was written separately,
  without code from that project. I did not install Reborn itself. [My results from the car](https://github.com/Angels-group/nac_wave_reborn/issues/1).
- [morcibacsi/psa-nac-toolbox](https://github.com/morcibacsi/psa-nac-toolbox) and
  [PSAVanCanBridge](https://github.com/morcibacsi/PSAVanCanBridge): meaning and scale of the oil temperature byte in CAN frame `0x161`.
- [ludwig-v/psa-nac-firmware-reverse-engineering](https://github.com/ludwig-v/psa-nac-firmware-reverse-engineering): unpacking the firmware.
- [kevinbioj/psa-nac-wave2-system-tweaks](https://github.com/kevinbioj/psa-nac-wave2-system-tweaks): a model for modding Wave 2 safely.

The tools were prepared with AI assistance. My code is under the [MIT](LICENSE) licence. Do not publish the `backups/`
folder or the built `.tgz` packages, they contain PSA code. Details: [NOTICE](NOTICE).
