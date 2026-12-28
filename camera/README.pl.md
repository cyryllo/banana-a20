[English](README.md) | **Polski**

# Kamera LeMaker (OV5640) na Banana Pro

Moduł kamery LeMaker na obecnym jądrze Armbiana, bez zmian w jądrze: zdjęcia i podgląd na żywo na ekranie LCD. Sprawdzone na Banana Pro z Armbianem 26.11.11 (jądro 6.18.71), razem z ekranem 7" LeMaker i jego dotykiem.

| Rozdzielczość | Wynik |
|---|---|
| 640x480 | ✅ działa, 30 klatek/s |
| 1280x720 | ✅ działa, 30 klatek/s |
| 1920x1080, 2592x1944 | obraz staje po 1-2 klatkach |

## Instalacja

Kamerę podłączaj przy **wyłączonej** płytce. Potem na płytce:

```bash
wget https://github.com/cyryllo/banana-a20/raw/master/camera/dist/lemaker-camera_1.0.0_all.deb
sudo apt install ./lemaker-camera_1.0.0_all.deb
sudo lemaker-camera on
sudo reboot
```

Nakładka ekranu (`overlays=lemaker-lcd7`) zostaje bez zmian, obie działają jednocześnie. `sudo lemaker-camera off` wyłącza kamerę, usunięcie pakietu też.

## Użycie

```bash
sudo lemaker-camera photo zdjecie.jpg             # 640x480
sudo lemaker-camera photo zdjecie.jpg 1280x720
sudo lemaker-camera preview                       # podgląd na ekranie, Ctrl+C kończy
```

Podgląd działa w konsoli tekstowej (obraz minimal), nie na pulpicie. Zajmuje większość jednego rdzenia procesora, a przy 1280x720 cały.

## Gdy coś nie działa

| Objaw | Co zrobić |
|---|---|
| `no camera found` | uruchom `sudo lemaker-camera on` i zrestartuj płytkę |
| `the OV5640 sensor does not answer` | wyłącz płytkę i sprawdź taśmę |
| obraz do góry nogami | usuń linię `rotation = <180>;` z pliku `/usr/share/lemaker-camera/bananapro-lemaker-camera.dts`, uruchom `sudo lemaker-camera on` i zrestartuj płytkę |
| poziome niebieskawe paski | zakłócenia zbierane przez kamerę, najsilniejsze w ciemnych miejscach; pomaga więcej światła |

## Szczegóły techniczne

- Piny z sekcji `[csi0_para]` starych plików `fex`: dane i zegary PE0-PE11 (CSI0), I2C1 (PB18/PB19, adres 0x3c), zasilanie PH16, reset PH14, uśpienie PH19. Ekran LCD używa innych pinów.
- Sterowniki jądra: `ov5640` i `sun4i-csi`, oba są w jądrze Armbiana. Jedyny format na wyjściu to YUV 4:2:0 w osobnych płaszczyznach (`YM12`).
- `sun4i-csi` nie ustawia czujnika: przed nagrywaniem trzeba przez `media-ctl` ustawić `YUYV8_2X8` i ten sam rozmiar na czujniku i na `sun4i-csi-0`. Robi to `lemaker-camera`.
- `lemaker-camera on` kompiluje nakładkę do `/boot/overlay-user/` i dopisuje ją do `user_overlays=` w `/boot/armbianEnv.txt`; poprzedni plik zostaje jako `armbianEnv.txt.before-camera`.
- Pakiet buduje `zbuduj-deb.sh`.
- Banana Pi M1+ ma w pliku `fex` te same piny kamery, tam nie sprawdzone.
