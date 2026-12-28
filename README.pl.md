[English](README.md) | **Polski**

# banana-a20: LeMaker Banana Pro na współczesnym Linuksie

Projekty, które przywracają do życia **LeMaker Banana Pro** (i zwykłe Banana Pi, oba z procesorem Allwinner A20) na współczesnym systemie: Armbian z Debianem 13 i jądrem mainline.

**Strona ze zrzutami wszystkich projektów: https://cyryllo.github.io/banana-a20/pl/**

LeMaker produkował Banana Pro, ekrany LCD i płytki rozszerzeń w latach 2014-2015. Firmy już nie ma, a jej oprogramowanie (pliki `script.bin`, sterownik dotyku, biblioteki GPIO) działało tylko ze starym jądrem sunxi 3.4. To repozytorium zbiera wszystko, czego potrzeba, żeby dziś używać tych płytek i ekranów.

| Projekt | Co to jest | Stan |
|---|---|---|
| [Ekrany LCD LeMaker](#ekrany-lcd-lemaker) | ekrany dotykowe 5" i 7" na jądrze mainline, gotowe obrazy | gotowe, przyjęte do oficjalnego Armbiana |
| [Arkada20](arkada20/README.pl.md) | konsola do gier retro: płytka od razu uruchamia RetroArch, jak Lakka | v1.4, sprawdzona z ekranem 7" |
| [Bosman20](bosman20/README.pl.md) | host drukarki 3D: Klipper, Moonraker, Mainsail i KlipperScreen na ekranie dotykowym, instalowane przez KIAUH | v1.2, sprawdzony z ekranem 7" |
| [Ekranis Solo for A20](ekranis-solo-a20/README.pl.md) | kiosk na jeden ekran: filmy, zdjęcia albo strona WWW na pełnym ekranie, ustawiane w panelu WWW na płytce; na oficjalnym Armbianie minimal (Debian 13), interfejsy dotykowe w HTML | v1.1, sprawdzone z ekranem 7" |
| [Kamera LeMaker](camera/README.pl.md) | moduł kamery OV5640 na obecnym jądrze: zdjęcia i podgląd na żywo na ekranie LCD | v1.0.0, `.deb`, działa na Banana Pro do 1280x720 |
| [GPIO](gpio/README.pl.md) | grafika pinów, WiringBP (C, `gpio readall`) i LMK.GPIO (Python, API RPi.GPIO) poprawione pod obecne jądro, lg (lgpio/rgpio) zamiast pigpio, przykłady | gotowe, sprawdzone na płytce |
| [netflash](netflash/README.pl.md) | wgrywa nowy obraz systemu na kartę SD działającej płytki przez sieć, bez przekładania karty | działa na Banana Pro |
| [Armbian Watch](armbian-watch/README.pl.md) | ikona w zasobniku dla opiekunów płytek w Armbianie: obrazy do testu przed wydaniem, Twoje PR-y i zgłoszenia, zmiany w plikach płytki, wersja jądra w apt | v1.3.2, `.deb` |

Gotowe obrazy są na stronie [Releases](https://github.com/cyryllo/banana-a20/releases): `v0.x-...` to obrazy z ekranami LCD, `arkada20-...` to konsola do gier, `bosman20-...` to host drukarki 3D, `ekranis-solo-a20-...` to kiosk.

## Ekrany LCD LeMaker

LeMaker zrobił trzy ekrany dotykowe dla Banana Pi/Pro: 3,5" (320x240), 5" (800x480) i 7" (1024x600), podłączane taśmą, z dotykiem w zestawie.

| Ekran | Obraz | Dotyk |
|---|---|---|
| 7" LVDS 1024x600 | ✅ działa, także razem z HDMI | ✅ działa |
| 5" RGB 800x480 | ✅ działa, także razem z HDMI | sterownik sprawdzony, pełny test czeka (testowy ekran ma pękniętą szybę dotyku) |
| 3,5" RGB 320x240 | nie sprawdzony (brak sprzętu) | ten sam układ co w 7" |

Wszystko działa też na zwykłym Banana Pi (bez „Pro”).

### Co zostało zrobione

Na jądrze mainline ekrany były czarne: jądro nie czyta pliku `script.bin`. Ustawienia ekranów ze starych plików `fex` LeMakera zostały przepisane na nakładki Device Tree (overlay), a po drodze trzeba było rozwiązać trzy problemy:

- **dotyk nie startował:** pierwsza transmisja I2C do układu dotyku po włączeniu zasilania zawsze kończy się błędem; mała poprawka jądra sprawia, że sterownik próbuje jeszcze raz i dotyk działa od razu po starcie,
- **LCD migał przy podłączonym monitorze HDMI:** LCD i HDMI korzystają z jednego zegara; częstotliwości ekranów dobrano tak, żeby oba mogły z niego działać jednocześnie,
- **ekran 7" wymaga trybu LVDS,** który jądro włącza tylko dla ekranu opisanego jako `panel-lvds`.

Ta praca jest teraz częścią **oficjalnego Armbiana** (wszystkie zmiany przyjęte w listopadzie 2026):

- [armbian/build#11293](https://github.com/armbian/build/pull/11293): sterownik dotyku `edt-ft5x06` włączony w jądrze,
- [armbian/build#11294](https://github.com/armbian/build/pull/11294): poprawka ponawiająca rozpoznanie dotyku,
- [armbian/build#11296](https://github.com/armbian/build/pull/11296): nakładki `lemaker-lcd5`, `lemaker-lcd7` i `lemaker-lcd7-hdmi`,
- [armbian/build#11337](https://github.com/armbian/build/pull/11337): dotyk budzi wygaszony ekran (układ dotyku nie traci zasilania).

Szczegóły techniczne (jak to działa, timingi, ręczna instalacja, zmiany w nakładce): [overlays/README.pl.md](overlays/README.pl.md).

### Szybki start

1. Pobierz obraz:
   - **z pulpitem:** `LeMaker-LCD_..._xfce_desktop_lcd7.img.xz` ze strony [Releases](https://github.com/cyryllo/banana-a20/releases) (najnowsze wydanie z ekranami: `v0.7`): oficjalny obraz Armbiana z XFCE (Ubuntu 26.04), zaktualizowany, z włączonym ekranem 7" i narzędziem [`lemaker-screen`](lemaker-screen/README.pl.md),
   - **bez pulpitu:** oficjalny obraz Armbian minimal z [dl.armbian.com](https://dl.armbian.com/bananapipro/archive/); po pierwszym starcie dopisz `overlays=lemaker-lcd7` (albo `lcd5`) w `/boot/armbianEnv.txt` i wykonaj `sudo apt update && sudo apt full-upgrade`.
2. Nagraj go na kartę SD programem [USBImager](https://gitlab.com/bztsrc/usbimager) albo balenaEtcher.
3. Podłącz ekran, włóż kartę, włącz zasilanie. Obraz na LCD pojawia się, gdy wystartuje jądro (pierwsze komunikaty startowe są tylko na HDMI).

Aktualizacje jądra z Armbiana (`sudo apt update && sudo apt full-upgrade`) są bezpieczne: oficjalne pakiety jądra mają sterownik dotyku i nakładki ekranów.

### Wybór ekranu

Ekran wybiera linia `overlays=` w pliku `/boot/armbianEnv.txt` (`sudo nano /boot/armbianEnv.txt`, potem `sudo reboot`):

```
overlays=lemaker-lcd7
```

| Wartość | Ekran |
|---|---|
| `lemaker-lcd5` | 5" RGB, także razem z HDMI |
| `lemaker-lcd7` | 7" LVDS (64 Hz), z jądrem Armbiana 6.18.68 lub nowszym także razem z HDMI |
| `lemaker-lcd7-hdmi` | 7" LVDS do pracy z HDMI, gdy z `lemaker-lcd7` LCD miga (ok. 50 Hz) |

Używaj tylko jednej wartości `lemaker-lcd...` naraz. Inne nakładki mogą zostać w tej samej linii, oddzielone spacjami. Żeby wyłączyć LCD, usuń wartość `lemaker-lcd...`. Nakładki można też przełączać w `sudo armbian-config`.

**Prościej:** narzędzie [`lemaker-screen`](lemaker-screen/README.pl.md) robi to za Ciebie, w okienku (menu → Ustawienia → LeMaker screen) albo poleceniem (`sudo lemaker-screen set 7`). Ustawia też jasność i tryb HDMI przy LCD + HDMI oraz resetuje dotyk.

`/boot` jest na partycji linuksowej (ext4), więc nie da się go edytować z Windowsa: uruchom płytkę raz z monitorem HDMI albo zaloguj się przez SSH, żeby zmienić ekran.

### LCD i HDMI jednocześnie

- **7":** z jądrem Armbiana 6.18.68 lub nowszym zwykłe `lemaker-lcd7` działa razem z HDMI: HDMI ma teraz własny zegar. Jeśli LCD mimo to miga przy podłączonym HDMI (starsze jądro albo monitor, który przy starcie zmienia zegar LCD), przełącz na `lemaker-lcd7-hdmi`.
- **Z `lemaker-lcd7-hdmi` i z ekranem 5"** (`lemaker-lcd5`) trzymaj HDMI w trybie **1920x1080 albo 1280x720**: dopisz `extraargs=video=HDMI-A-1:1920x1080@60` w `/boot/armbianEnv.txt`, a na pulpicie też wybierz dla HDMI jeden z tych dwóch trybów. Zegary tych ekranów są dobrane pod HDMI.
- Oba ekrany mogą pokazywać to samo albo jeden rozszerzony pulpit (ustawienia ekranu na pulpicie albo `xrandr`).
- Kabel HDMI odłączaj przy płytce, nie przy monitorze: płytka nie zauważa kabla wyjętego po stronie monitora i zostawia rozszerzony pulpit.
- Dotyk musi zostać tylko na LCD. Z [`lemaker-screen`](lemaker-screen/README.pl.md) 1.1 (w obrazie `v0.7`) dzieje się to samo po zalogowaniu; bez niego uruchom `xinput map-to-output "generic ft5x06 (79)" LVDS-1` (5": `DPI-1`, sprawdź przez `xrandr`).

### Ustawienia ekranu

**Jasność** (0 = wyłączone, 255 = maksimum, 200 po pierwszym starcie):

```bash
cat /sys/class/backlight/*/brightness                 # obecna wartość
echo 120 | sudo tee /sys/class/backlight/*/brightness  # ustawienie
```

Ostatnia wartość wraca przy kolejnym starcie. Na pulpicie XFCE działa też suwak jasności w menedżerze zasilania.

**Wyłączenie HDMI** (tylko LCD): `sudo armbian-add-overlay overlays/bananapro-disable-hdmi.dts` z kopii tego repozytorium, potem restart. Polecenie dopisuje `user_overlays=bananapro-disable-hdmi`, usuń tę linię, żeby z powrotem włączyć HDMI.

### Problemy

| Objaw | Co zrobić |
|---|---|
| LCD miga tylko przy podłączonym HDMI | zobacz [LCD i HDMI jednocześnie](#lcd-i-hdmi-jednocześnie) |
| podświetlenie działa odwrotnie, kolorowy szum, odwrócony dotyk | drobne zmiany w nakładce, zobacz [Zmiany w nakładce](overlays/README.pl.md#zmiany-w-nakładce) |

Zgłoszenia mile widziane jako issue na GitHubie albo w [wątku na forum Armbiana](https://forum.armbian.com/topic/7233-bananapi-pro-7-touchlcd-with-debian-buster-and-mainline-kernel-5xxxx/). Dołącz wynik:

```bash
dmesg | grep -iE "sun4i|lvds|panel|edt|pwm|i2c-2"
grep -A1 -i edt /proc/bus/input/devices
```

## Arkada20

System konsoli do gier retro dla Banana Pro z ekranem LeMakera: przenośna konsolka z ekranem 5" albo automat do gier z ekranem 7". Płytka od razu uruchamia RetroArch (NES, SNES, Game Boy, GBA, Mega Drive, PlayStation, automaty z MAME 2003-Plus i FBNeo...), Wi-Fi ustawia się w menu, gry kopiuje się przez sieć. Gier nie ma w zestawie.

Więcej: [arkada20/README.pl.md](arkada20/README.pl.md).

## GPIO

Złącze 40 pinów Banana Pro i dwie biblioteki LeMakera znowu działające na obecnym jądrze: **WiringBP** (WiringPi dla C, z `gpio readall`) i **LMK.GPIO** (RPi.GPIO dla Pythona). pigpio nie ruszy na A20, zamiast niego działa jego następca **lg** (lgpio, rgpio): programowy PWM i serwa na dowolnym pinie, powiadomienia o zmianach stanu, sterowanie przez sieć. Do tego standardowe narzędzia Linuksa (libgpiod), kolorowa grafika pinów i sprawdzone przykłady.

Gotowe pakiety dla Debiana 13 armhf: [gpio/README.pl.md#pakiety-deb](gpio/README.pl.md#pakiety-deb). Więcej: [gpio/README.pl.md](gpio/README.pl.md).

## netflash

Skrypt do testowania obrazów: wysyła nowy obraz systemu z komputera na działającą płytkę Banana Pro, płytka zapisuje go na swoją kartę SD, dwa razy sprawdza i uruchamia się z nowego systemu. Bez przekładania karty między testami.

Więcej, z diagramami działania: [netflash/README.pl.md](netflash/README.pl.md).

## Zawartość repozytorium

| Katalog | Zawartość |
|---|---|
| [`overlays/`](overlays/README.pl.md) | nakładki Device Tree dla ekranów LCD i ich opis techniczny |
| [`armbian-build/`](armbian-build/README.pl.md) | skrypty do samodzielnego budowania obrazów |
| [`arkada20/`](arkada20/README.pl.md) | konsola do gier Arkada20 |
| [`bosman20/`](bosman20/README.pl.md) | host drukarki 3D Bosman20 |
| [`ekranis-solo-a20/`](ekranis-solo-a20/README.pl.md) | obraz kiosku Ekranis Solo for A20 |
| [`testy/`](testy/README.pl.md) | lista kontrolna, skrypt i okno do testów obrazów Armbiana (Debian, Ubuntu) na Banana Pi Pro przed wydaniem |
| [`lemaker-screen/`](lemaker-screen/README.pl.md) | narzędzie (okienko i polecenia, `.deb`) do wyboru ekranu LeMaker, jasności i resetu dotyku |
| [`camera/`](camera/README.pl.md) | pakiet, nakładka i polecenie do kamery LeMaker |
| [`gpio/`](gpio/README.pl.md) | biblioteki GPIO, grafika pinów, przykłady |
| [`netflash/`](netflash/README.pl.md) | skrypt wgrywający nowy obraz na działającą płytkę przez sieć |
| [`armbian-watch/`](armbian-watch/README.pl.md) | Armbian Watch, monitor w zasobniku dla opiekunów płytek (`.deb`) |
| `stare jądro sunxi 3.4/` | oryginalne pliki `fex`/`bin` LeMakera dla starego jądra 3.4, zostawione jako źródło parametrów ekranów |

To repozytorium zaczęło się jako fork [LeMaker/fex_configuration](https://github.com/LeMaker/fex_configuration).

Historia projektu: [Banana Pro po latach: ekrany LeMaker w Armbianie, konsola Arkada20 i GPIO](https://cyryllo.pl/blog/banana-pro-po-latach-ekrany-lemaker-arkada20-gpio/).
