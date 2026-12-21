# Screenshots from the board

Two small tools used for the screenshots on the website (`docs/`). Copy them to the board and run them as root.

- `zrzut-drm.py FILE.ppm`: takes the picture that is on the screen right now, straight from the display driver (KMS/DRM). Works without X too (RetroArch, KlipperScreen, kiosk). Convert on the computer: `magick FILE.ppm FILE.png`.
- `klawisz.py CODE [CODE:SECONDS ...]`: presses keys on a virtual keyboard (uinput), e.g. `28` Enter, `105`/`106` left/right, `45` X; `106:3` holds right for 3 s. Useful to move through menus or start a game without a gamepad.

```
python3 zrzut-drm.py /root/screen.ppm
python3 klawisz.py 106 106 28
```
