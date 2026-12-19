**English** | [Polski](README.pl.md)

# Ekranis Solo for A20

A ready **kiosk image** for the LeMaker Banana Pro (Banana Pi Pro, Allwinner A20) with a LeMaker LCD panel. Write it to an SD card, connect the board to the network and it shows your videos, pictures or a web page full screen. You set everything up in a web panel on the board: `http://ekranis-solo.local`.

The image is the official **Armbian minimal (Debian 13 trixie)** for the Banana Pi Pro with **Ekranis Solo** installed as a package, updated from Armbian's repository (v1.1: Armbian 26.11.9, kernel 6.18.68). Kernel, U-Boot and system packages are Armbian's own, so `apt upgrade` keeps working.

> **Ekranis Solo** is the single-screen version of **Ekranis**, a system that manages many screens from one server. Ekranis Solo is open source (AGPL-3.0): [github.com/cyryllo/Ekranis-solo](https://github.com/cyryllo/Ekranis-solo). The code of the full Ekranis is going through its final tests and will soon be published on the author's GitHub too.

<table>
<tr>
<td width="50%"><img src="zrzuty/panel-en.png" alt="Ekranis Solo panel"><br><sub>The panel: screen status, what to show, files in playlist order</sub></td>
<td width="50%"><img src="zrzuty/logowanie-en.png" alt="Login"><br><sub>Login, with the default data shown until you change them</sub></td>
</tr>
</table>

## What you get

- a playlist of videos (MP4, MKV, MOV, WEBM) and pictures (JPG, PNG, GIF, WEBP) in a loop, or one web page full screen
- **touchscreen**: on a screen with touch (the LeMaker 5" and 7" panels) web pages react to taps like on a phone, so you can build your own interface in HTML (buttons, menus, an information kiosk); in the playlist mode touch does nothing
- **your own web page as a ZIP** uploaded in the panel, and an example touch interface (tiles, detail screens, return to the home screen): how to write one is in [Your own web page and touch interface](https://github.com/cyryllo/Ekranis-solo/blob/main/docs/strony-www.md)
- a web panel: upload, preview, reorder and delete files, picture time, rotation, sound, web page address, restart the screen, change the password (English and Polish)
- no desktop: the player (mpv) and the browser (cog, WPE WebKit) draw directly on the screen; cog uses the A20 graphics (OpenGL ES 2.0)
- the 7" panel enabled from the first boot; when there is nothing to show, the screen shows the panel address and the IP address
- a demo page with light animations: `http://ekranis-solo.local/static/demo/index.html`

## First boot

1. Download the newest `Ekranis-Solo-A20_...img.xz` from [Releases](https://github.com/cyryllo/banana-a20/releases?q=ekranis-solo-a20) and write it to an SD card (USBImager, balenaEtcher or `xz -dc <image>.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync`).
2. Connect the 7" panel and a **network cable**, insert the card, power on. After about a minute the screen shows "Ekranis Solo", the panel address and the IP address.
3. Open **http://ekranis-solo.local** (or `http://<IP address>`) in a browser on a computer or phone in the same network.
4. Log in with the default data below and set a new password.
5. Upload videos and pictures, or choose **A web page** and enter its address. The screen changes within a few seconds.

**Default logins** (both ask for a new password at the first login):

| Where | User | Password |
|---|---|---|
| web panel `http://ekranis-solo.local` | `admin` | `ekranis` |
| SSH `ssh admin@ekranis-solo.local` | `admin` | `ekranis` |

There is no root password login; use `sudo`.

## Wi-Fi

Log in over SSH (with the network cable) and run `sudo nmtui` → **Activate a connection**, choose your network, enter the password. The board remembers it; the cable can then be removed.

## Choosing the screen

Over SSH edit `/boot/armbianEnv.txt` (`sudo nano /boot/armbianEnv.txt`) and reboot:

| Line | Screen |
|---|---|
| `overlays=lemaker-lcd7` | LeMaker 7" (default) |
| `overlays=lemaker-lcd5` | LeMaker 5" |
| `overlays=lemaker-lcd7-hdmi` | 7" together with an HDMI monitor; also add `extraargs=video=HDMI-A-1:1920x1080@60` |
| no `lemaker-lcd...` on the `overlays=` line | HDMI only (not tested yet) |

Or install [lemaker-screen](../lemaker-screen/README.md) and use `sudo lemaker-screen set 5`.

## Tips

- Prepare videos at the resolution of the screen (1024x600 for the 7" panel, 800x480 for the 5"). The A20 decodes video in software: 1024x576 at 30 fps plays smoothly, 1280x720 drops some frames.
- On your own web pages animate only `transform` and `opacity`; heavy pages with many effects stutter on the A20.
- Log of the player, mpv and the browser: `journalctl -t ekranis-solo`. When a web page crashes over and over, the screen shows the panel address and retries a minute later.
- The panel works over plain HTTP inside your network. Do not expose it to the internet.

## Updating Ekranis Solo

A new package from a later release: `sudo apt install ./ekranis-solo_<version>_all.deb`. Files and settings stay.

## Status and known issues

- **Tested on the board** with the 7" panel: playlist, demo web page with cog, panel, package update. Results: a 1024x576 video plays without dropped frames (about 66% CPU), a 1280x720 video drops about 6% of frames, the demo page runs at 55 to 61 frames per second with about 18% CPU, touch works on web pages.
- **Kernel**: from v1.1 the image has the updated Armbian 26.11.9 system with kernel 6.18.68, which includes the HDMI fix ([armbian/build#11557](https://github.com/armbian/build/pull/11557)). Web page with touch and video checked on the board with this kernel.
- **HDMI only** (without a panel): not tested yet.

## How it is built

`armbian-build/przerob-obraz.sh --obraz <official Armbian trixie minimal> --ekranis-solo <Ekranis Solo folder> --ekran 7 --xz`: the script builds the Ekranis Solo package and runs [customize-ekranis-solo.sh](customize-ekranis-solo.sh) in the image: package with `cog`, `admin` account, NetworkManager, name `ekranis-solo`. Details in [armbian-build/README.md](../armbian-build/README.md#systems-on-top-of-an-official-armbian-image).

## License

Ekranis Solo: AGPL-3.0-only. Armbian and the Debian packages keep their own licenses.
