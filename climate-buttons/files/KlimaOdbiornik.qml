import QtQuick 2.0
import UiKit 1.0
import ClimateApi 1.0
import "KlimaWspolne.js" as W
import "KlimaPliki.js" as P

// Dziala wewnatrz fabrycznego ekranu klimatyzacji i wola te same funkcje co jego przyciski.
Item {
    id: odb
    visible: false

    property string id0: ""
    property int temp0: 0
    property int nawiew0: 0
    property int doTemp: 0
    property int doNawiew: 0
    property var wcisniety: null      // funkcja, ktora trzeba jeszcze "puscic"
    property bool wyrownaj: false
    property int proby: 0
    property double prawaPrzed: -1
    property int czekaj: 0            // takty po 150 ms
    property int limit: 0
    property int puls: 0
    property double ostatni: 0

    function ogranicz(n) { return Math.max(-5, Math.min(5, n)) }
    function stopnie(t) {             // -1 = brak wartosci
        if (t.temperatureType === ClimateTypes.TemperatureType_Low) return 0
        if (t.temperatureType === ClimateTypes.TemperatureType_High) return 100
        if (t.temperatureType === ClimateTypes.TemperatureType_Off) return -1
        var n = Number(t.temperatureInteger + "." + (t.temperatureDecimal || 0))
        return isNaN(n) ? -1 : n
    }
    function wcisnij(f) { wcisniety = f; f(CommonTypes.PressType_Pressed) }
    function pusc() { if (wcisniety) { var f = wcisniety; wcisniety = null; f(CommonTypes.PressType_UnPressed) } }

    function lewa(gora) {
        wcisnij(gora ? function(s) { ClimateApi.frontLeftTemperature.temperatureUp(s) }
                     : function(s) { ClimateApi.frontLeftTemperature.temperatureDown(s) })
    }
    function prawa(gora) {
        wcisnij(gora ? function(s) { ClimateApi.frontRightTemperature.temperatureUp(s) }
                     : function(s) { ClimateApi.frontRightTemperature.temperatureDown(s) })
    }
    function nawiew(gora) {
        wcisnij(gora ? function(s) { ClimateApi.fanUp(s) } : function(s) { ClimateApi.fanDown(s) })
    }

    function odebrano(p) {
        var t = Number(p[1]), n = Number(p[2])
        if (isNaN(t) || isNaN(n)) return
        // Nowy pasek albo dluga przerwa: przyjmij licznik, ale nie wykonuj zaleglych klikniec.
        if (p[0] === id0) {
            doTemp = ogranicz(doTemp + t - temp0)
            doNawiew = ogranicz(doNawiew + n - nawiew0)
        }
        var nowe = p[0] !== id0 || t !== temp0 || n !== nawiew0
        id0 = p[0]; temp0 = t; nawiew0 = n
        if (nowe) potwierdz()
    }
    function potwierdz() {
        if (id0 === "") return
        puls = (puls + 1) % 1000000
        P.zapisz(P.STAN, [id0, temp0, nawiew0, puls])
    }

    function krok() {
        if (wcisniety) { pusc(); czekaj = 1; return }
        if (czekaj > 0) { czekaj--; return }
        if (doNawiew !== 0) {
            var n = doNawiew > 0
            doNawiew += n ? -1 : 1
            nawiew(n)
        } else if (doTemp !== 0) {
            if (stopnie(ClimateApi.frontLeftTemperature) < 0) { doTemp = 0; return }
            var t = doTemp > 0
            doTemp += t ? -1 : 1
            lewa(t)
            wyrownaj = true; proby = 0; prawaPrzed = -1; limit = 8
        } else if (wyrownaj) {
            wyrownajPrawa()
        }
    }
    // Pasazer dociagany do kierowcy. Czeka na odpowiedz auta i konczy, gdy wcisniecie nic nie zmienia.
    function wyrownajPrawa() {
        var l = stopnie(ClimateApi.frontLeftTemperature), p = stopnie(ClimateApi.frontRightTemperature)
        if (l < 0 || p < 0) { wyrownaj = false; return }
        if (limit > 0 && (p === prawaPrzed || proby === 0)) { limit--; return }
        if (l === p || p === prawaPrzed || proby >= 40) { wyrownaj = false; return }
        proby++
        prawaPrzed = p
        limit = 10
        prawa(l > p)
    }

    Timer {
        interval: 150; repeat: true; running: true
        onTriggered: {
            if (W.wlasciciel && W.wlasciciel !== odb) return
            W.wlasciciel = odb
            var teraz = new Date().getTime()
            if (Math.abs(teraz - odb.ostatni) > 2000) { odb.id0 = ""; odb.doTemp = 0; odb.doNawiew = 0; odb.wyrownaj = false }
            odb.ostatni = teraz
            P.czytaj(P.POLECENIA, 3, function(p) { if (p) odb.odebrano(p) })
            odb.krok()
        }
    }
    Timer { interval: 1000; repeat: true; running: true; onTriggered: if (W.wlasciciel === odb) odb.potwierdz() }

    Component.onDestruction: { pusc(); if (W.wlasciciel === odb) W.wlasciciel = null }
}
