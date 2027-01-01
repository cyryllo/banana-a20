# Armbian 26.11.11, kernel 7.3.11: Banana Pi M1+ test report

Date: 2027-01-01. Board: Banana Pi BPI-M1-Plus. Images from
`incoming/igorpecovnik/bananapim1plus/archive` (2026-12-30), checksums OK.

| Image | Boot, HDMI output | Release test | Details |
|---|---|---|---|
| resolute xfce | OK | 25 OK, 0 failed, 2 warnings | [report](m1plus-resolute-xfce.md) |
| resolute minimal | OK | 27 OK, 0 failed | [report](m1plus-resolute-minimal.md) |
| trixie minimal | OK | 26 OK, 0 failed, 1 warning | [report](m1plus-trixie-minimal.md), [first run](m1plus-trixie-minimal-run1.md) |

Also checked on the XFCE image:

- desktop on HDMI, keyboard, mouse
- LeMaker 7" LCD (`overlays=lemaker-lcd7`) together with HDMI, touch in 4 corners and the centre

Notes:

- Wi-Fi was tested WITHOUT an antenna. The first trixie run found no networks,
  the image was written again and then 7 of 7 scans found 2 to 4 networks
  (resolute minimal: 3 to 5). To be repeated with an antenna.
- Occasional I2C message for the AXP209 power chip (`mv64xxx_i2c_fsm: Ctlr
  Error`, addr 0x34) on all three images, the same as with kernel 6.18.
  Most frequent on XFCE, every 1 to 2 minutes. No visible effect.
- XFCE: one brcmfmac message at boot, `brcmf_p2p_create_p2pdev: timeout occurred`.
- Minimal images: HDMI checked by the script (monitor detected, mode set).
- Not tested: Wi-Fi connection, sound output, SATA disk.
