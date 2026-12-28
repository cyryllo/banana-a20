# Armbian 26.11.11 on Banana Pi M1+ (2026-12-28)

Images from `incoming/igorpecovnik/bananapim1plus/archive/`, published 2026-12-27, kernel 6.18.71, build 10fab142c. Board: Banana Pi BPI-M1-Plus (Allwinner A20) with the LeMaker 7" LVDS panel and an HDMI monitor.

The images in that directory were rebuilt on 2026-12-28 under the same version (XFCE is now `xfce-crypt`). The rebuilt files are not covered by this report.

| Image | Minimal test | HDMI | 7" panel | Touch |
|---|---|---|---|---|
| resolute XFCE | 24 pass, 1 fail (1) | pass | pass | pass |
| trixie minimal | 26 pass, 0 fail | pass | pass | pass |
| resolute minimal | 26 pass, 0 fail | pass | pass | pass |

(1) Units that failed during the first boot only: two root login sessions and `blueman-mechanism` (start timeout; this board has no Bluetooth). No failed units after a restart.

- The LeMaker 7" panel and its touch work on the M1+ with the stock overlay (`overlays=lemaker-lcd7`), no changes needed. Panel and HDMI work at the same time.
- Occasional failed I2C transfer to the AXP209 PMIC on all three images: `mv64xxx_i2c_fsm: Ctlr Error -- state: 0x2, status: 0x0, addr: 0x34`. 14 times in about 15 minutes on XFCE, once in a few minutes on the minimal images. The next read works and the board runs normally. The cause is unknown. Not present in the saved Banana Pi Pro logs.
- XFCE shows two network icons: one `nm-applet` process registers in the panel in two ways.
- XFCE starts in 800x600 on HDMI.
- Wi-Fi: scan only, tested without an antenna (2-3 networks found).
- Not tested: SATA (no disk), sound output (cards detected), Wi-Fi connection.
