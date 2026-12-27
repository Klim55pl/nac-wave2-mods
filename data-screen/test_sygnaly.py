"""Symulacja uslugi sygnalow NAC na PC. Sprawdza sygnaly.c zbudowany dla Windows.
   python test_sygnaly.py <sygnaly.exe>"""
import re, socket, struct, subprocess, sys, tempfile, threading
from pathlib import Path

rowno = lambda b, a: b + b"\0" * (-len(b) % a)

def tresc(sygnaly):
    """a(iiay) tak jak w odpowiedzi getSignals"""
    d = b""
    for i, czas, bajty in sygnaly:
        d = rowno(d, 8) + struct.pack("<iiI", i, czas, len(bajty)) + bajty
    return struct.pack("<I", len(d)) + b"\0" * 4 + d

def wiadomosc(typ, nr_odp, body, podpis=b"a(iiay)"):
    p = struct.pack("<BBBBI", 5, 1, ord("u"), 0, nr_odp)
    p = rowno(p, 8) + struct.pack("<BBBBB", 8, 1, ord("g"), 0, len(podpis)) + podpis + b"\0"
    return rowno(struct.pack("<BBBBIII", ord("l"), typ, 1, 1, len(body), 77, len(p)) + p, 8) + body

def wez(s, n):
    d = b""
    while len(d) < n:
        k = s.recv(n - len(d))
        if not k: raise EOFError
        d += k
    return d

def przebieg(exe, odpowiedzi, sekundy=2, ident=(328, 295, 330), auth=b"OK 1234\r\n"):
    srv = socket.create_server(("127.0.0.1", 0)); pytania = []; polaczenia = []
    def obsluga():
        s, _ = srv.accept(); polaczenia.append(1)
        try:
            assert wez(s, 19) == b"\0AUTH EXTERNAL 30\r\n"
            s.sendall(auth); assert wez(s, 7) == b"BEGIN\r\n"
            for o in odpowiedzi:
                g = wez(s, 16); body, nr, pol = struct.unpack("<III", g[4:16])
                r = wez(s, len(rowno(b"x" * (16 + pol), 8)) - 16 + body)
                pytania.append((g + r, body));
                for kawalek in o(nr): s.sendall(kawalek)
            s.recv(1)
        except (EOFError, OSError): pass
        s.close()
    threading.Thread(target=obsluga, daemon=True).start()
    with tempfile.TemporaryDirectory() as t:
        plik = Path(t) / "dane.js"
        w = subprocess.run([exe, str(srv.getsockname()[1]), str(plik), str(sekundy), *map(str, ident)],
                           capture_output=True, text=True, timeout=20)
        return w.returncode, w.stderr.strip(), plik.read_text() if plik.exists() else None, pytania, len(polaczenia)

def main(exe):
    ok = True
    def sprawdz(nazwa, warunek, info=""):
        nonlocal ok; ok &= bool(warunek); print("OK  " if warunek else "ZLE ", nazwa, "" if warunek else info)

    # prawdziwe bajty z auta 2026-12-27
    auto = tresc([(328, 2099191, b"\x5e"), (295, 2258997, b"\x19\xb0"), (330, 1693682, b"\x53")])
    dobra = lambda nr: [wiadomosc(2, nr, auto)]
    r = przebieg(exe, [dobra, dobra])
    sprawdz("wartosci z auta", r[2] == "silnik({nr:2,s328:94,s295:6576,s330:83});\n", r)
    sprawdz("normalny koniec, jedno polaczenie, dwa pytania", r[0] == 0 and r[4] == 1 and len(r[3]) == 2, r)
    m, body = r[3][0]
    sprawdz("pytanie to wylacznie getSignals z trzema numerami",
            re.findall(rb"(?:get|set|register)[A-Za-z]+", m) == [b"getSignals"]
            and m[-body:] == struct.pack("<Iiii", 12, 328, 295, 330), m)
    # pola naglowka rozebrane niezaleznie
    pol = struct.unpack("<I", m[12:16])[0]; i, nazwy = 16, {}
    while i < 16 + pol:
        kod, typ = m[i], chr(m[i + 2])
        if typ == "g": n = m[i + 4]; nazwy[kod] = m[i + 5:i + 5 + n]; i += 6 + n
        else: n = struct.unpack("<I", m[i + 4:i + 8])[0]; nazwy[kod] = m[i + 8:i + 8 + n]; i += 9 + n
        i += -i % 8
    sprawdz("naglowek D-Bus", nazwy == {1: b"/com/contiautomotive/sensorserver", 2: b"com.contiautomotive.sensor.ISensorServer",
            3: b"getSignals", 6: b"com.contiautomotive.sensor", 8: b"ai"}, nazwy)

    bez = tresc([(595, 0, b"\xff\xff"), (650, 0, b"\x27\x0f"), (999, 5, b"")])
    sprawdz("dane podrozy z auta (drugie pole 0), pusty sygnal pominiety", przebieg(exe, [lambda nr: [wiadomosc(2, nr, bez)]], 1)[2] == "silnik({nr:1,s595:65535,s650:9999});\n")
    sprawdz("pusta lista", przebieg(exe, [lambda nr: [wiadomosc(2, nr, struct.pack("<II", 0, 0))]], 1)[2] == "silnik({nr:1});\n")
    r = przebieg(exe, [lambda nr: [wiadomosc(4, 0, auto), wiadomosc(2, nr, auto)]], 1)
    sprawdz("obce powiadomienie pominiete", r[0] == 0 and r[2], r)
    b = wiadomosc(2, 1, auto)
    sprawdz("odpowiedz w kawalkach", przebieg(exe, [lambda nr: [b[:5], b[5:30], b[30:]]], 1)[0] == 0)
    for nazwa, o in {"blad uslugi": lambda nr: [wiadomosc(3, nr, b"")], "urwana odpowiedz": lambda nr: [b[:40]],
                     "smieci": lambda nr: [b"x" * 64], "za dlugi bajt": lambda nr: [wiadomosc(2, nr, struct.pack("<II", 12, 0) + struct.pack("<iiI", 1, 1, 9999))]}.items():
        r = przebieg(exe, [o], 5)
        sprawdz(f"{nazwa}: konczy bez ponawiania", r[0] == 1 and r[4] == 1 and len(r[3]) == 1, r)
    r = przebieg(exe, [], 1, auth=b"REJECTED EXTERNAL\r\n")
    sprawdz("odmowa polaczenia", r[0] == 1 and "odmowa" in r[1], r)
    print("WYNIK:", "wszystko OK" if ok else "SA BLEDY"); return 0 if ok else 1

if __name__ == "__main__": sys.exit(main(sys.argv[1]))
