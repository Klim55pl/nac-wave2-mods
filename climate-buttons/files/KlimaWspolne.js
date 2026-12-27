.pragma library
// Wspolne dla paska (HMIInternalApplication) i ekranu klimatyzacji (ClimateApplication).
// To dwa osobne procesy, kazdy ma wlasna kopie zmiennych. Lacza je tylko dwa pliki w /tmp (RAM).
// Pasek: licznik klikniec od startu, wspolny dla wszystkich kopii paska.
var id = "" + (new Date().getTime() % 1000000000) + Math.floor(Math.random() * 1000)
var temp = 0
var nawiew = 0

// Ekran klimatyzacji: tylko jedna kopia odbiornika moze dzialac.
var wlasciciel = null
