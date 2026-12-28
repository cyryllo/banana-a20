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
sudo apt install --no-install-recommends git v4l-utils gstreamer1.0-tools \
    gstreamer1.0-plugins-base gstreamer1.0-plugins-good gstreamer1.0-plugins-bad
git clone --depth 1 https://github.com/cyryllo/banana-a20.git
cd banana-a20/camera
sudo armbian-add-overlay bananapro-lemaker-camera.dts
sudo install -m 755 lemaker-camera /usr/local/bin/
sudo reboot
```

Nakładka ekranu (`overlays=lemaker-lcd7`) zostaje bez zmian, obie działają jednocześnie.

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
| `no camera found` | sprawdź, czy w `/boot/armbianEnv.txt` jest `user_overlays=bananapro-lemaker-camera` |
| `the OV5640 sensor does not answer` | wyłącz płytkę i sprawdź taśmę |
| obraz do góry nogami | usuń linię `rotation = <180>;` z pliku `.dts`, uruchom ponownie `armbian-add-overlay` i zrestartuj płytkę |
| poziome niebieskawe paski | zakłócenia zbierane przez kamerę, najsilniejsze w ciemnych miejscach; pomaga więcej światła |

## Szczegóły techniczne

- Piny z sekcji `[csi0_para]` starych plików `fex`: dane i zegary PE0-PE11 (CSI0), I2C1 (PB18/PB19, adres 0x3c), zasilanie PH16, reset PH14, uśpienie PH19. Ekran LCD używa innych pinów.
- Sterowniki jądra: `ov5640` i `sun4i-csi`, oba są w jądrze Armbiana. Jedyny format na wyjściu to YUV 4:2:0 w osobnych płaszczyznach (`YM12`).
- `sun4i-csi` nie ustawia czujnika: przed nagrywaniem trzeba przez `media-ctl` ustawić `YUYV8_2X8` i ten sam rozmiar na czujniku i na `sun4i-csi-0`. Robi to `lemaker-camera`.
- Banana Pi M1+ ma w pliku `fex` te same piny kamery, tam nie sprawdzone.
