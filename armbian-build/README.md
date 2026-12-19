**English** | [Polski](README.pl.md)

# Building an Armbian image for Banana Pro with LeMaker LCD support

This directory lets you build your own Armbian image (Debian 13 trixie, XFCE desktop) for the LeMaker Banana Pro in which the LeMaker panels work right after the first boot. One image supports all panels, you choose the panel on the board. Nothing has to be installed afterwards.

Compared to the ready-made image from armbian.com:

- the `edt-ft5x06` touch driver is enabled in the kernel (Armbian does not build it by default),
- compiled overlays for all panels (3.5", 5", 7") are already in `/boot/overlay-user/`,
- the 7" panel is enabled by default, other panels are switched with `sudo lemaker-lcd 5` (or `35`, `7`, `7-hdmi`, `off`) or by uncommenting one line in `/boot/armbianEnv.txt`,
- the kernel includes a small `edt-ft5x06` patch that retries the touch controller identification once (the first I2C transfer after boot always fails), so touch works right after boot,
- `evtest` and `i2c-tools` are installed for checking touch,
- the `.dts` overlay sources are in `/usr/local/share/lemaker-lcd/` (for adjustments on the board).

The build is based on the official [Armbian build framework](https://docs.armbian.com/build-framework/getting-started/) and on the same command Armbian uses for its ready-made images:

```bash
./compile.sh BOARD=bananapipro RELEASE=trixie BUILD_DESKTOP=no BUILD_MINIMAL=yes KERNEL_CONFIGURE=no
```

## Contents

| File | Purpose |
|---|---|
| `zbuduj-obraz-pr.sh` | Builds the images since v0.6 from the official Armbian build framework, which includes the LeMaker support since November 2026 ([#11293](https://github.com/armbian/build/pull/11293), [#11294](https://github.com/armbian/build/pull/11294), [#11296](https://github.com/armbian/build/pull/11296), all merged). The panel is enabled with `overlays=lemaker-lcd7` (`lcd5`, `lcd7-hdmi`), as in official Armbian. Also builds the [Arkada20](../arkada20/README.md) game console image (`--konsola`). |
| `przerob-obraz.sh` | Turns an official Armbian image (downloaded, not built) into Arkada20, Bosman20 or an image with a LeMaker panel enabled, see [below](#systems-on-top-of-an-official-armbian-image). |
| `zbuduj-obraz.sh` | Script that does everything ("build image"): downloads Armbian build, copies the files, starts the build. |
| `lemaker-lcd` | Panel switch script installed on the board as `/usr/local/sbin/lemaker-lcd`. |
| `userpatches/kernel/archive/sunxi-6.18/edt-ft5x06-retry-identify-after-bus-recovery.patch` | Kernel patch: the touch driver retries the identification once after the I2C bus recovery at boot. |
| `lemaker-touch-retry`, `lemaker-touch-retry.service` | Not used in the images. Only for kernels without the patch above (e.g. a module built by hand), see [overlays/README.md](../overlays/README.md#manual-installation-on-an-existing-armbian). |
| `userpatches/config-bananapro-lcd.conf` | Build settings (board, Debian 13, kernel) and enabling the touch driver. |
| `userpatches/customize-image.sh` | Run by Armbian inside the image: compiles the overlays, installs `lemaker-lcd` and enables the default panel. |

## Images with the official overlays (since v0.6)

```bash
git clone https://github.com/cyryllo/banana-a20.git
cd banana-a20/armbian-build
./zbuduj-obraz-pr.sh --ekran 7          # XFCE, overlays=lemaker-lcd7
./zbuduj-obraz-pr.sh --pulpit brak      # minimal, LCD disabled
```

The script fetches the official [armbian/build](https://github.com/armbian/build) (branch `main` by default) into a local `zbuduj-obraz-pr` branch in `~/armbian-build`, checks that this version already has the LeMaker support (touch driver and `lemaker-lcd` overlays, merged on 2026-11-10) and builds with a separate `userpatches-lemaker-pr` directory, so the files of `zbuduj-obraz.sh` in `userpatches/` are not used. At the end it checks out the previous commit again. The name ends in `-pr` because it first built from the PR branches, before they were merged.

| Option | Meaning |
|---|---|
| `--ekran N` | panel enabled at first boot: `brak` (default, LCD disabled), `7`, `7-hdmi` or `5`; for `5` and `7-hdmi` it also adds `extraargs=video=HDMI-A-1:1920x1080@60` |
| `--pulpit NAME` | `xfce` (default) or `brak` (minimal image without a desktop) |
| `--konsola` | the [Arkada20](../arkada20/README.md) game console (only with `--pulpit brak`) |
| `--armbian REF` | branch, tag or commit of armbian/build (default `main`); a fixed commit gives the same image again, e.g. for a release |
| `--repo URL` | another armbian/build repository, e.g. a fork with a change that is not merged yet (default `https://github.com/armbian/build.git`) |
| `--katalog DIR` | armbian/build folder (default `~/armbian-build`) |

The requirements are the same as below. The weekly official Armbian images for the Banana Pro (minimal, `current` kernel) contain the same LCD support once they are built from a version after 2026-11-10; this script is for the XFCE image, a panel enabled from the first boot, Arkada20 or a fixed Armbian version.

## Systems on top of an official Armbian image

`przerob-obraz.sh` starts from an official image that Armbian built and released (from [dl.armbian.com](https://dl.armbian.com/bananapipro/archive/) or the test images in `incoming`), not from the sources. The base is then exactly the kernel, U-Boot and packages that were tested for the release, and the release notes can name the base image and its checksum.

```bash
cd banana-a20/armbian-build
B=https://dl.armbian.com/bananapipro/archive/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz
./przerob-obraz.sh --obraz "$B" --konsola --ekran 7 --xz     # Arkada20
./przerob-obraz.sh --obraz "$B" --klipper --ekran 7 --xz     # Bosman20
./przerob-obraz.sh --obraz "$B" --ekranis-solo ~/Projekty/ekranis-solo --ekran 7 --xz   # Ekranis Solo for A20
X=https://dl.armbian.com/bananapipro/archive/Armbian_26.11.3_Bananapipro_resolute_current_6.18.65_xfce_desktop.img.xz
./przerob-obraz.sh --obraz "$X" --ekran 7 --deb ../lemaker-screen/dist/lemaker-screen_1.1.0_all.deb --xz   # desktop with the panel
```

What it does:

1. Downloads the image (or takes a local file) and checks it against Armbian's `.sha` file.
2. Unpacks it, adds free space (`--miejsce`, 5 GB by default) and grows the partition.
3. Enables the panel in `/boot/armbianEnv.txt` (`--ekran`, same values as above).
4. Updates the system from the Armbian and Debian repositories (`apt full-upgrade`), so the image gets the current kernel and fixes, as after `apt upgrade` on the board. U-Boot stays the one from the official image. The script stops if the new kernel still has `simpledrm` (black screen with HDMI only). `--bez-aktualizacji` skips this step.
5. For Arkada20, Bosman20 or Ekranis Solo for A20: enters the system with `chroot` (ARM programs run through QEMU) and runs `arkada20/customize-konsola.sh`, `bosman20/customize-bosman20.sh` or `ekranis-solo-a20/customize-ekranis-solo.sh` (the last one installs the Ekranis Solo package built from the folder given with `--ekranis-solo`). Services are not started during the installation, `machine-id` and `resolv.conf` are put back afterwards.
6. Writes `/etc/armbian-baza-przerobki.txt` into the system (base image name and checksum, Armbian and kernel version before and after the update).
7. Shrinks the file system and the image again. On the first boot Armbian grows it to the whole card, as with every official image.

`--deb FILE` (can be given more than once) installs extra packages with their recommended packages, e.g. `lemaker-screen`.

The result goes to `~/armbian-przerobki/` (`--wyjscie`): `Arkada20_<date>_bananapipro_trixie_<kernel>.img[.xz]` (without a system: `LeMaker-LCD_<date>_bananapipro_<release>_<kernel>_<kind>_lcd<N>.img[.xz]`), plus `.sha` and `.baza.txt` with the base image. Arkada20 and Bosman20 need a Debian trixie minimal image, because RetroArch, the cores and the Python packages are built for Debian 13.

Requirements: `docker` (your account in the `docker` group; mounting the image happens in a container, as in Armbian's `compile.sh`) or running the script as root, and `qemu-user` with `qemu-user-binfmt` (the update and the systems run ARM programs). Before Arkada20 run `../arkada20/zbuduj-rdzenie.sh` and `../arkada20/zbuduj-retroarch.sh`, before Bosman20 `../bosman20/zbuduj-pakiety-python.sh`.

The rest of this page describes `zbuduj-obraz.sh` (images up to v0.5, panel switching with `lemaker-lcd`).

## Requirements (the computer you build on)

- Linux x86_64 or arm64 (preferably Debian 13),
- at least 8 GB RAM and about 50 GB of free disk space,
- Docker, git and the ARM emulator (QEMU), without which Armbian cannot prepare an armhf image on an x86 computer:

```bash
sudo apt install -y git docker.io docker-buildx qemu-user-binfmt
sudo usermod -aG docker $USER    # then log out and log back in
```

The path to the build directory must not contain spaces (an Armbian requirement). By default the script uses `~/armbian-build`.

## Quick way: the script

```bash
git clone https://github.com/cyryllo/banana-a20.git
cd banana-a20/armbian-build
./zbuduj-obraz.sh
```

This builds an image with the XFCE desktop and the 7" panel enabled. Options:

| Option | Meaning |
|---|---|
| `--ekran 5` | Panel enabled by default ("ekran" = screen): `7` (default), `7-hdmi` (7" for use with HDMI), `5`, `35` or `brak` ("none", HDMI only). All overlays are in the image anyway. |
| `--pulpit brak` | Image without a desktop (Armbian minimal) instead of XFCE ("pulpit" = desktop). |
| `--jadro edge` | Newer kernel (7.3) instead of `current` (6.18). The overlays were checked on `current`. |
| `--katalog /path` | A different directory for Armbian build (no spaces). |
| `--aktualizuj` | Fetches the latest Armbian build (`git pull`) before building. |
| `-- OPTIONS` | Everything after `--` is passed to `compile.sh`, e.g. `-- KERNEL_CONFIGURE=yes`. |

The finished image is in `~/armbian-build/output/images/`, with a name like `Armbian-unofficial_..._Bananapipro_trixie_current_6.18.x_xfce_desktop.img` (or `..._minimal.img` without a desktop).

The XFCE variant uses the `minimal` desktop tier (desktop and login screen, about 500 MB), because the A20 only has 1 GB of RAM. More applications can be installed later with `armbian-config`.

**Time:** the first build takes a while (from about 20 minutes to a few hours, depending on the computer), because the kernel is compiled from scratch. The prebuilt kernel from the Armbian servers cannot be used, because we changed its configuration (touch). Later builds use the cache and are much faster (a couple of minutes).

## Manual way (without the script)

The same steps the script performs:

```bash
# 1. Armbian build framework
git clone --depth 1 https://github.com/armbian/build.git ~/armbian-build

# 2. Our files into userpatches
cd ~/banana-a20          # wherever you cloned this repository
mkdir -p ~/armbian-build/userpatches/overlay/lemaker-lcd
cp armbian-build/userpatches/config-bananapro-lcd.conf ~/armbian-build/userpatches/
cp armbian-build/userpatches/customize-image.sh        ~/armbian-build/userpatches/
cp overlays/bananapro-lemaker-lcd*.dts armbian-build/lemaker-lcd ~/armbian-build/userpatches/overlay/lemaker-lcd/
cp -r armbian-build/userpatches/kernel ~/armbian-build/userpatches/
echo 7 > ~/armbian-build/userpatches/overlay/lemaker-lcd/ekran     # default panel: 7, 5, 35 or brak

# 3. Build
cd ~/armbian-build
./compile.sh bananapro-lcd BUILD_DESKTOP=yes BUILD_MINIMAL=no DESKTOP_ENVIRONMENT=xfce DESKTOP_TIER=minimal
```

`./compile.sh bananapro-lcd` loads `userpatches/config-bananapro-lcd.conf`. It sets `BRANCH=current` (otherwise compile.sh asks for the kernel) and enables the touch module. Without the desktop options you get the minimal image, like the armbian.com command.

## How it works

1. **Touch.** `config-bananapro-lcd.conf` contains the function `custom_kernel_config__lemaker_lcd_touch`, which adds `CONFIG_TOUCHSCREEN_EDT_FT5X06=m` to the kernel configuration. This is the official Armbian mechanism (the `custom_kernel_config` hook). The module loads automatically when the panel overlay describes the touch controller. Armbian applies every `.patch` file from `userpatches/kernel/archive/sunxi-6.18/` to the kernel, here the `edt-ft5x06` retry patch: at boot the first I2C transfer to the controller fails with a bus error (`mv64xxx ... Ctlr Error ... status: 0x0`), the I2C adapter recovers the bus and returns `-EAGAIN`, and the patched driver tries once more (`identification failed, retrying` in `dmesg`).
2. **Overlays.** Armbian mounts `userpatches/overlay/` inside the image as `/tmp/overlay` and runs `customize-image.sh` there. The script compiles every `.dts` file with `dtc -@` (the same as `armbian-add-overlay` does) and stores the result in `/boot/overlay-user/`.
3. **Panel selection.** The script installs `lemaker-lcd` and runs it with the default panel. It writes a block at the end of `/boot/armbianEnv.txt` with one active `user_overlays=` line and commented lines for the other panels. U-Boot ignores lines starting with `#` when it reads this file.

## Writing the image to an SD card

The easiest way is [USBImager](https://gitlab.com/bztsrc/usbimager) or balenaEtcher. From the command line (check the card name in `lsblk` twice, `dd` overwrites the given disk without asking):

```bash
lsblk
sudo dd if=~/armbian-build/output/images/IMAGE_NAME.img of=/dev/sdX bs=4M status=progress conv=fsync
```

For a compressed image from Releases:

```bash
xz -dc IMAGE_NAME.img.xz | sudo dd of=/dev/sdX bs=4M status=progress conv=fsync
```

Put the card into the Banana Pro and connect the panel before powering on. Bootloader (U-Boot) messages only appear on HDMI, the picture on the LCD only appears once the kernel starts. This is normal.

## First boot and checks

After the first login (the Armbian wizard asks for a root password and a new user):

```bash
cat /boot/armbianEnv.txt | grep user_overlays    # the selected overlay should be there
lsmod | grep edt                                  # touch module loaded
ls /sys/class/backlight/                          # backlight
dmesg | grep -iE "sun4i|lvds|panel|edt"
```

More diagnostic commands and a troubleshooting table are in the [main README](../README.md#problems).

## Choosing the panel

All overlays are already in the image. The 7" panel is enabled by default. For a different panel, use the script:

```bash
sudo lemaker-lcd          # shows which panel is enabled
sudo lemaker-lcd 5        # enables the 5" panel (or 35, 7, 7-hdmi)
sudo lemaker-lcd off      # disables the LCD, HDMI only
sudo reboot
```

Or edit the file by hand and uncomment exactly one line:

```bash
sudo nano /boot/armbianEnv.txt
```

```
# >>> lemaker-lcd
# LeMaker LCD: uncomment ONE line below (or run: sudo lemaker-lcd 35|5|7|7-hdmi|off)
#user_overlays=bananapro-lemaker-lcd35
user_overlays=bananapro-lemaker-lcd5
#user_overlays=bananapro-lemaker-lcd7
# <<< lemaker-lcd
```

If two lines are uncommented, only the last one is used. The script keeps other (non-LeMaker) overlays on the `user_overlays=` line untouched.

**With an HDMI monitor connected** use `7-hdmi` instead of `7` (the 5" works as is), otherwise the LCD flickers. `lemaker-lcd 5` and `lemaker-lcd 7-hdmi` also add `extraargs=video=HDMI-A-1:1920x1080@60`, because only 1080p and 720p use the same clock as the LCD. Without HDMI you can instead add `bananapro-disable-hdmi` to the `user_overlays=` line. Details in the [main README](../README.md#lcd-and-hdmi-at-the-same-time).

Note: Armbian keeps `/boot` on the same ext4 partition as the system, so the file cannot be edited from Windows before the first boot. If your panel is not the 7", boot once with HDMI (or over SSH), switch the panel and reboot. On Linux you can mount the card and edit `boot/armbianEnv.txt` directly.

## Checking touch

On the XFCE desktop simply touch the screen, the pointer should follow your finger. Without a desktop (or for details) use `evtest`:

```bash
sudo evtest      # choose the EDT-FT5x06 device and touch the screen, X/Y values should appear
```

If the axes are mirrored or swapped, see [Changing an overlay](../overlays/README.md#changing-an-overlay).

## Adjusting an overlay on the board

The sources are in `/usr/local/share/lemaker-lcd/`. After a change (e.g. backlight polarity, touch axes) install the file again:

```bash
sudo nano /usr/local/share/lemaker-lcd/bananapro-lemaker-lcd7.dts
sudo armbian-add-overlay /usr/local/share/lemaker-lcd/bananapro-lemaker-lcd7.dts
sudo reboot
```

Once a fix is confirmed, please bring it back to the repository so it ends up in future images.

## Kernel updates

The image uses the Armbian repository, so `apt upgrade` may install the official kernel **without** the touch module. The display and backlight will keep working, touch will stop. There are two options:

- hold kernel updates: `sudo apt-mark hold linux-image-current-sunxi linux-dtb-current-sunxi`
- or build the module on the board after the update (see [Manual installation](../overlays/README.md#manual-installation-on-an-existing-armbian), touch driver).

You can get a newer kernel with touch by building the image again with `--aktualizuj`. The kernel packages alone (`.deb`, to install with `dpkg -i`) are in `~/armbian-build/output/debs/` after the build.

## Build problems

| Symptom | What to do |
|---|---|
| `permission denied` from Docker | Add yourself to the `docker` group (see Requirements) and log in again. |
| `armhf: not supported on this machine/kernel` or `Failed to update binfmts` | The ARM emulator is missing on the computer: `sudo apt install qemu-user-binfmt`, then `ls /proc/sys/fs/binfmt_misc/` should show `qemu-arm`. |
| Not enough disk space | Armbian needs about 50 GB. The cache is in `~/armbian-build/cache/`. |
| `customize-image.sh exited with error` | Details are in `~/armbian-build/output/logs/`. Most often a syntax error in one of the `.dts` files. |
| The script moved my `customize-image.sh` to `.bak` | It does so when `userpatches/` already contained a different script. Add your own commands at the end of ours. |
| The build asks questions in a menu | Make sure you run `./compile.sh bananapro-lcd` (with the config name). |

## Sources

- Armbian build framework, getting started: <https://docs.armbian.com/build-framework/getting-started/>
- User files (userpatches, customize-image.sh): <https://docs.armbian.com/build-framework/user-configurations/>
- Hooks, including `custom_kernel_config`: <https://docs.armbian.com/build-framework/extensions/hooks/>
- Armbian build repository: <https://github.com/armbian/build>
