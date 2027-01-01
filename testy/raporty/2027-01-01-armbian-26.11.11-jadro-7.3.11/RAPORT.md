# Armbian 26.11.11, kernel 7.3.11: Banana Pi Pro test report

Date: 2027-01-01. Board: LeMaker Banana Pro. Images from
`incoming/igorpecovnik/bananapipro/archive` (2026-12-30), checksums OK.

| Image | Boot, HDMI | Release test | Details |
|---|---|---|---|
| resolute xfce | OK | 25 OK, 1 false failure (see below) | [report](pro-resolute-xfce.md) |
| resolute minimal | OK | 27 OK, 0 failed | [report](pro-resolute-minimal.md) |
| trixie minimal | OK | 27 OK, 0 failed | [report](pro-trixie-minimal.md) |

Also checked on the XFCE image:

- desktop on HDMI only, keyboard, mouse, USB stick
- LeMaker 7" LCD (`overlays=lemaker-lcd7`) together with HDMI, touch in 4 corners and the centre
- LeMaker OV5640 camera: photo and live preview on the LCD

Notes:

- XFCE, "dpkg/apt state": the test ran while the first-login setup was still
  removing unused language packages. Repeated after it finished: OK.
- XFCE: one brcmfmac message at boot, `brcmf_p2p_create_p2pdev: timeout occurred`.
  The Wi-Fi scan works.
- Minimal images: HDMI picture confirmed on the monitor.
- Not tested: Wi-Fi connection, sound output, SATA disk.
