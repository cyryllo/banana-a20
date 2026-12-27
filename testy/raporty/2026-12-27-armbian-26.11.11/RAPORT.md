# Armbian 26.11.11 on Banana Pi Pro (2026-12-27)

Images from `incoming/igorpecovnik/bananapipro/archive/`, kernel 6.18.71, build 10fab142c. Board: LeMaker Banana Pro (Allwinner A20) with the LeMaker 7" LVDS panel and an HDMI monitor.

| Image | Minimal test | HDMI | 7" panel | Touch |
|---|---|---|---|---|
| resolute XFCE | pass (1) | pass | pass | pass |
| trixie minimal | 26 pass, 0 fail | pass | pass | pass |
| resolute minimal | 26 pass, 0 fail | pass | pass | pass |

(1) The first run reported a failed USB read and SD card errors. Both were false alarms of the test script (`dd` from uutils with `iflag=direct`, Wi-Fi firmware messages counted as SD errors). After fixing the script both checks pass, see `pro-resolute-xfce-sd-usb.md`.

- The black screen with HDMI only ([armbian/build#11555](https://github.com/armbian/build/issues/11555)) is fixed: the XFCE desktop shows up.
- LCD and HDMI work as two separate screens (XFCE). Touch is then stretched over both screens, `lemaker-screen` maps it to the panel.
- With a 3440x1440 monitor XFCE starts in 800x600; 1920x1080 works after choosing it by hand.
- Not tested: SATA (no disk), sound output (cards detected), Wi-Fi connection (scan only).
