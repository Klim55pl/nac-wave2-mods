// Celowo bez ".pragma library": XMLHttpRequest w Qt 5.2 potrzebuje kontekstu komponentu.
var POLECENIA = "file:///tmp/klima-pasek.polecenia"
var STAN = "file:///tmp/klima-pasek.stan"

function zapisz(url, pola) {
    var x = new XMLHttpRequest()
    x.open("PUT", url)
    x.send(pola.join(" ") + " #")
}

// Wola gotowe(tablica) albo gotowe(null). Znak # na koncu odrzuca plik zapisany do polowy.
function czytaj(url, ile, gotowe) {
    var x = new XMLHttpRequest()
    x.onreadystatechange = function() {
        if (x.readyState !== XMLHttpRequest.DONE) return
        var p = (x.responseText || "").split(" ")
        gotowe(p.length === ile + 1 && p[ile] === "#" ? p : null)
    }
    x.open("GET", url)
    x.send()
}
