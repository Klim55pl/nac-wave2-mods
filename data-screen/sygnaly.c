/* sygnaly: dane auta z SensorFramework do pliku dla strony na ekranie NAC.
 *   sygnaly <gniazdo> <plik.js> <sekundy> <numer>...
 * TYLKO CZYTA: jedyne wolane polecenie to getSignals. Jedno polaczenie, jedno pytanie na sekunde.
 * Przy kazdym bledzie konczy prace i nie laczy sie ponownie. Konczy tez, gdy zniknie katalog pliku (test.ps1 -Zamknij).
 * Bez bibliotek D-Bus, budowany statycznie, zeby nie zalezal od starego glibc. */
#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef _WIN32                      /* tylko symulacja na PC: gniazdo to numer portu TCP */
#include <winsock2.h>
#include <windows.h>
#define SPIJ(s) Sleep((s) * 100)   /* 10x szybciej */
#define PODMIEN(a, b) (MoveFileExA(a, b, MOVEFILE_REPLACE_EXISTING) ? 0 : -1)
#else
#include <signal.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <unistd.h>
#define SPIJ(s) sleep(s)
#define PODMIEN(a, b) rename(a, b)
#endif

#define MAKS_ID 16
#define MAKS_WIAD 65536

static int gn;
static uint8_t we[MAKS_WIAD];

static int koniec(const char *co) { fprintf(stderr, "KONIEC: %s\n", co); return 1; }

static int wyslij(const void *d, int n) {
    const char *p = d;
    while (n > 0) { int k = send(gn, p, n, 0); if (k <= 0) return -1; p += k; n -= k; }
    return 0;
}
static int odbierz(void *d, int n) {
    char *p = d;
    while (n > 0) { int k = recv(gn, p, n, 0); if (k <= 0) return -1; p += k; n -= k; }
    return 0;
}
static uint32_t u32(const uint8_t *p) { return p[0] | p[1] << 8 | p[2] << 16 | (uint32_t)p[3] << 24; }
static void w32(uint8_t *p, uint32_t v) { p[0] = v; p[1] = v >> 8; p[2] = v >> 16; p[3] = v >> 24; }
static uint32_t rowno(uint32_t n, uint32_t a) { return (n + a - 1) & ~(a - 1); }

static int polacz(const char *adres) {
#ifdef _WIN32
    WSADATA w; WSAStartup(MAKEWORD(2, 2), &w);
    struct sockaddr_in a = {0};
    a.sin_family = AF_INET; a.sin_addr.s_addr = htonl(INADDR_LOOPBACK); a.sin_port = htons((u_short)atoi(adres));
    int czas = 3000;
    gn = (int)socket(AF_INET, SOCK_STREAM, 0);
#else
    struct sockaddr_un a = {0};
    struct timeval czas = {3, 0};
    a.sun_family = AF_UNIX;
    if (strlen(adres) >= sizeof a.sun_path) return -1;
    strcpy(a.sun_path, adres);
    signal(SIGPIPE, SIG_IGN);
    gn = socket(AF_UNIX, SOCK_STREAM, 0);
#endif
    if (gn < 0) return -1;
    setsockopt(gn, SOL_SOCKET, SO_RCVTIMEO, (void *)&czas, sizeof czas);
    setsockopt(gn, SOL_SOCKET, SO_SNDTIMEO, (void *)&czas, sizeof czas);
    return connect(gn, (struct sockaddr *)&a, sizeof a);
}

/* Bajt zerowy z danymi procesu, tak jak klienci GDBus (usluga dziala na GDBus). */
static int przedstaw_sie(void) {
#ifdef _WIN32
    return wyslij("", 1);
#else
    struct ucred kto = {getpid(), getuid(), getgid()};
    union { struct cmsghdr h; char b[CMSG_SPACE(sizeof kto)]; } c;
    char zero = 0;
    struct iovec v = {&zero, 1};
    struct msghdr m;
    memset(&m, 0, sizeof m); memset(&c, 0, sizeof c);
    m.msg_iov = &v; m.msg_iovlen = 1; m.msg_control = c.b; m.msg_controllen = sizeof c.b;
    c.h.cmsg_level = SOL_SOCKET; c.h.cmsg_type = SCM_CREDENTIALS; c.h.cmsg_len = CMSG_LEN(sizeof kto);
    memcpy(CMSG_DATA(&c.h), &kto, sizeof kto);
    return sendmsg(gn, &m, 0) == 1 ? 0 : -1;
#endif
}

static int uwierzytelnij(void) {
    char l[256]; int n = 0;
    if (przedstaw_sie()) { fprintf(stderr, "powitanie: nie wyslano\n"); return -1; }
    if (wyslij("AUTH EXTERNAL 30\r\n", 18)) return -1;      /* 30 = "0", czyli root */
    while (n < (int)sizeof l - 1) {
        if (odbierz(l + n, 1)) { fprintf(stderr, "powitanie: cisza lub zamkniecie po %d znakach\n", n); return -1; }
        if (l[n++] == '\n') break;
    }
    l[n] = 0;
    if (strncmp(l, "OK", 2)) { fprintf(stderr, "powitanie: %s", l); return -1; }
    return wyslij("BEGIN\r\n", 7);
}

/* pole naglowka D-Bus: kod, podpis typu, napis */
static uint32_t pole(uint8_t *b, uint32_t n, uint8_t kod, char typ, const char *s) {
    uint32_t d = (uint32_t)strlen(s);
    while (n % 8) b[n++] = 0;
    b[n++] = kod; b[n++] = 1; b[n++] = (uint8_t)typ; b[n++] = 0;
    if (typ == 'g') b[n++] = (uint8_t)d; else { w32(b + n, d); n += 4; }
    memcpy(b + n, s, d + 1);
    return n + d + 1;
}
static int zapytaj(uint32_t nr, const int32_t *id, int ile) {
    static uint8_t b[1024];
    uint32_t n = 16, i;
    b[0] = 'l'; b[1] = 1; b[2] = 2; b[3] = 1;                  /* wywolanie, bez uruchamiania uslug */
    w32(b + 4, 4 + 4 * ile); w32(b + 8, nr);
    n = pole(b, n, 1, 'o', "/com/contiautomotive/sensorserver");
    n = pole(b, n, 2, 's', "com.contiautomotive.sensor.ISensorServer");
    n = pole(b, n, 3, 's', "getSignals");
    n = pole(b, n, 6, 's', "com.contiautomotive.sensor");
    n = pole(b, n, 8, 'g', "ai");
    w32(b + 12, n - 16);
    while (n % 8) b[n++] = 0;
    w32(b + n, 4 * ile); n += 4;
    for (i = 0; i < (uint32_t)ile; i++) { w32(b + n, (uint32_t)id[i]); n += 4; }
    return wyslij(b, (int)n);
}

/* Czeka na odpowiedz o numerze nr; inne wiadomosci pomija. Zwraca dlugosc tresci albo -1. */
static int odpowiedz(uint32_t nr, uint8_t **tresc) {
    int proby;
    for (proby = 0; proby < 50; proby++) {
        uint32_t pol, tr, n, nasz = 0;
        if (odbierz(we, 16) || we[0] != 'l') return -1;
        tr = u32(we + 4); pol = u32(we + 12);
        if (pol > MAKS_WIAD / 2 || tr > MAKS_WIAD / 2 - 32) return -1;
        n = rowno(16 + pol, 8);
        if (odbierz(we + 16, (int)(n - 16 + tr))) return -1;
        for (uint32_t i = 16; i + 8 <= 16 + pol;) {            /* szukamy pola 5: numer odpowiedzi */
            uint8_t kod = we[i]; char typ = (char)we[i + 2];
            if (kod == 5) { nasz = u32(we + i + 4); break; }
            if (typ == 'u') i += 8;
            else if (typ == 'g') i += 4 + 1 + we[i + 4] + 1;
            else if (typ == 's' || typ == 'o') { uint32_t d = u32(we + i + 4); if (d > pol) return -1; i += 8 + d + 1; }
            else return -1;
            i = rowno(i, 8);
        }
        if (nasz != nr) continue;
        if (we[1] != 2) return -1;                             /* blad zamiast wyniku */
        *tresc = we + n;
        return (int)tr;
    }
    return -1;
}

static int zapisz(const char *plik, uint32_t nr, const uint8_t *t, int dl) {
    char tmp[300]; FILE *f; uint32_t i, kon;
    if (dl < 4) return -1;
    kon = u32(t);
    if (kon > (uint32_t)dl) return -1;
    i = 8; kon += 8;                                           /* tablica struktur zaczyna sie od 8 */
    if (kon > (uint32_t)dl && u32(t) != 0) return -1;
    snprintf(tmp, sizeof tmp, "%s.tmp", plik);
    if (!(f = fopen(tmp, "w"))) return -1;                     /* katalog zniknal: koniec pracy */
    fprintf(f, "silnik({nr:%u", nr);
    while (u32(t) && i + 12 <= kon) {
        int32_t id = (int32_t)u32(t + i); uint32_t n = u32(t + i + 8), v = 0, k;
        i += 12;
        if (n > kon - i) { fclose(f); return -1; }
        for (k = 0; k < n && k < 4; k++) v = v << 8 | t[i + k]; /* starszy bajt pierwszy */
        if (n) fprintf(f, ",s%d:%u", id, v);                   /* drugie pole bywa 0 przy dobrych danych podrozy */
        i = rowno(i + n, 8);
    }
    fprintf(f, "});\n");
    if (fclose(f)) return -1;
    return PODMIEN(tmp, plik);
}

int main(int argc, char **argv) {
    int32_t id[MAKS_ID]; int ile = 0, i; uint32_t nr, maks;
    if (argc < 5 || argc - 4 > MAKS_ID) return koniec("uzycie: sygnaly <gniazdo> <plik.js> <sekundy> <numer>...");
    maks = (uint32_t)atoi(argv[3]);
    for (i = 4; i < argc; i++) id[ile++] = atoi(argv[i]);
    if (polacz(argv[1])) return koniec("brak polaczenia");
    if (uwierzytelnij()) return koniec("odmowa polaczenia");
    for (nr = 1; nr <= maks; nr++) {
        uint8_t *t; int dl;
        if (zapytaj(nr, id, ile)) return koniec("wysylanie");
        if ((dl = odpowiedz(nr, &t)) < 0) return koniec("brak poprawnej odpowiedzi");
        if (zapisz(argv[2], nr, t, dl)) return koniec("zapis pliku");
        SPIJ(1);
    }
    fprintf(stderr, "KONIEC: uplynal czas\n");
    return 0;
}
