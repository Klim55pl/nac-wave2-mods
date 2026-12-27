import QtQuick 2.0
import "KlimaWspolne.js" as W
import "KlimaPliki.js" as P

// Przyciski w gornym pasku. Bez odpowiedzi od ekranu klimatyzacji sa niewidoczne i zostaje pasek fabryczny.
Item {
    id: pasek
    property string temperatura: ""   // tekst z ClimateHMIService: "-1" wyl., "0" Lo, "100" Hi
    property int poziom: 0            // 0 auto, 1..9 = nawiew 0..8
    property bool auto: false
    property bool aktywny: false
    property string ostatniPuls: ""
    property double czasPulsu: 0

    visible: aktywny

    function wyslij() { P.zapisz(P.POLECENIA, [W.id, W.temp, W.nawiew]) }
    function zmienTemp(o) { W.temp += o; wyslij() }
    function zmienNawiew(o) { W.nawiew += o; wyslij() }

    Component.onCompleted: wyslij()

    Timer {
        interval: 500; repeat: true; running: true; triggeredOnStart: true
        onTriggered: {
            P.czytaj(P.STAN, 4, function(p) {
                var teraz = new Date().getTime()
                if (p && p[3] !== pasek.ostatniPuls) {
                    pasek.ostatniPuls = p[3]
                    pasek.czasPulsu = teraz
                }
                var zgodny = p !== null && p[0] === W.id
                pasek.aktywny = zgodny && Math.abs(teraz - pasek.czasPulsu) < 3000
                if (!zgodny || Number(p[1]) !== W.temp || Number(p[2]) !== W.nawiew) pasek.wyslij()
            })
        }
    }

    Row {
        anchors.fill: parent
        Repeater {
            model: ["t-", "t", "t+", "n-", "n", "n+"]
            Item {
                id: pole
                property bool przycisk: modelData.length === 2
                property bool czyTemp: modelData.charAt(0) === "t"
                property int kierunek: modelData.charAt(1) === "+" ? 1 : -1
                height: pasek.height
                width: przycisk ? 50 : 60

                // Znak - albo +
                Rectangle {
                    visible: pole.przycisk
                    anchors.centerIn: parent
                    width: 20; height: 3
                    color: dotyk.pressed ? configuration.prUniverseAmbiance.colorBtnDown : configuration.prUniverseAmbiance.color1
                }
                Rectangle {
                    visible: pole.przycisk && pole.kierunek > 0
                    anchors.centerIn: parent
                    width: 3; height: 20
                    color: dotyk.pressed ? configuration.prUniverseAmbiance.colorBtnDown : configuration.prUniverseAmbiance.color1
                }
                MouseArea {
                    id: dotyk
                    anchors.fill: parent
                    enabled: pole.przycisk   // srodkowe pola przepuszczaja dotyk do fabrycznego przycisku
                    onClicked: pole.czyTemp ? pasek.zmienTemp(pole.kierunek) : pasek.zmienNawiew(pole.kierunek)
                }

                Text {
                    visible: !pole.przycisk
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.verticalCenterOffset: pole.czyTemp ? 0 : -6
                    color: configuration.prUniverseAmbiance.color1
                    font.family: configuration.prUniverseAmbiance.font3
                    font.pixelSize: configuration.prUniverseAmbiance.fontSize22
                    text: {
                        if (pole.czyTemp) return pasek.temperatura === "-1" ? "--" : pasek.temperatura === "0" ? "Lo" : pasek.temperatura === "100" ? "Hi" : pasek.temperatura
                        return pasek.auto || pasek.poziom === 0 ? "AUTO" : "" + (pasek.poziom - 1)
                    }
                }
                // Poziom nawiewu: 8 kresek
                Row {
                    visible: !pole.przycisk && !pole.czyTemp
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 38
                    spacing: 2
                    Repeater {
                        model: 8
                        Rectangle {
                            width: 5; height: 4
                            color: configuration.prUniverseAmbiance.color1
                            opacity: index < pasek.poziom - 1 ? 1 : 0.25
                        }
                    }
                }
            }
        }
    }
}
