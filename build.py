"""Builds <mod>.tgz from the factory files copied from your own NAC.
  python build.py climate-buttons | data-screen
Run install.ps1 -Mod <mod> -Backup first. Works only with firmware 21.08.90.52."""
import gzip, hashlib, io, sys, tarfile
from pathlib import Path
HERE = Path(__file__).resolve().parent
sha = lambda b: hashlib.sha256(b).hexdigest()

# checksums of the factory files, firmware 21.08.90.52
FACTORY = {
    "climate-buttons": {
        "COMMON_0002SkinLogic.qml": "396630c5fc7e636f532c8d18624fcbae8602a372854e7f8287d5bc74fe374f32",
        "CLIMATE_0061SkinLogic.qml": "183db7e1e3345630ec1be00b88dedb0ff612e3691c581f4b9976875d40ee549c",
        "CLIMATE_0062SkinLogic.qml": "772c5c53d72981ff5c9c1e610c3e1ed1160405f0b6d8557d09f96d22db68b383"},
    "data-screen": {
        "SETTINGS_0002_Group_OutsideTemperatureLogic.qml": "74a3955c55763b4faa5527fc487bca3d6af200700865b2cf71ba4379909f21de"}}
BAR = '''    // --- przyciski klimy: poczatek ---
    Loader {
        id: idPrzyciskiKlimy
        width: 320; height: 56; z: 10
        source: "KlimaPasek.qml"
        onLoaded: {
            item.temperatura = Qt.binding(function() { return idLocalObject.__prClimTempvalueFrontleft })
            item.poziom = Qt.binding(function() { return idLocalObject.__prClimAirFlowlevel })
            item.auto = Qt.binding(function() { return idLocalObject.__prClimAuto === idLocalObject.__prActivate })
        }
    }
    Binding {
        target: climate_1003_Label_Z5TempAVG.parent
        property: "opacity"
        value: idPrzyciskiKlimy.item && idPrzyciskiKlimy.item.aktywny ? 0 : 1
    }
    // --- przyciski klimy: koniec ---

'''
RECEIVER = '        Loader { source: "KlimaOdbiornik.qml" }   // przyciski klimy w pasku\n'

def factory_files(mod):
    """Newest copy from backups/ that still holds the factory files (later copies may already be modified)."""
    want, copies = FACTORY[mod], sorted((HERE / "backups").glob(mod + "-*.tgz"), reverse=True)
    for c in copies:
        with tarfile.open(c) as t:
            got = {Path(m.name).name: t.extractfile(m).read() for m in t if m.isfile() and Path(m.name).name in want}
        if all(n in got and sha(got[n]) == s for n, s in want.items()):
            print("factory files from:", c.name); return got
    sys.exit(f"No copy with the factory files of 21.08.90.52 in backups/ ({len(copies)} checked). Other firmware or an already modified NAC.")

def insert(b, mark, code, after=False):
    crlf = b"\r\n" in b
    mark, code = (x.replace("\n", "\r\n").encode() if crlf else x.encode() for x in (mark, code))
    assert b.count(mark) == 1, "place for the new code not found"
    return b.replace(mark, mark + code if after else code + mark)

def patch(mod, name, b):
    if mod == "data-screen":
        code = (HERE / mod / "button.qml.txt").read_text("ascii").rstrip("\n") + "\n\n"
        return insert(b, "    Component.onCompleted: {", code)
    if name.startswith("COMMON"):
        return insert(b, '    Component.onCompleted: {\n        console.log("CLIMATE_StatusLineSkinLogic_0002', BAR)
    return insert(b, "    contentArea: Item {\n        anchors.fill: parent\n", RECEIVER, after=True)

def build(mod):
    new = {n: patch(mod, n, b) for n, b in factory_files(mod).items()}
    for p in (HERE / mod / "files").iterdir():
        b = p.read_bytes()
        new[p.name] = b if p.name in ("sygnaly", "strona.html") else b.replace(b"\r\n", b"\n")
    pack = {"nowe/" + n: b for n, b in new.items()}
    pack["nowe.sumy"] = "".join(f"{sha(b)}  {n}\n" for n, b in sorted(new.items())).encode()
    if mod == "data-screen": pack["oryginal.suma"] = (*FACTORY[mod].values(),)[0].encode() + b"\n"
    else: pack["oryginaly.sumy"] = "".join(f"{s}  {n}\n" for n, s in FACTORY[mod].items()).encode()
    for n in ("install.sh", "revert.sh"): pack[n] = (HERE / mod / n).read_bytes().replace(b"\r\n", b"\n")
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w") as t:
        for n, b in sorted(pack.items()):
            i = tarfile.TarInfo("mod/" + n); i.size = len(b); i.mode = 0o644; t.addfile(i, io.BytesIO(b))
    (HERE / f"{mod}.tgz").write_bytes(gzip.compress(buf.getvalue(), mtime=0))
    print(f"DONE: {mod}.tgz. Do not publish it, it contains PSA code.")

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in FACTORY: sys.exit(__doc__)
    build(sys.argv[1])
