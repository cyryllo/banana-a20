**English** | [Polski](README.pl.md)

# netflash: write a new image to a running board over the network

`netflash.sh` runs on your computer and puts a new system image on the SD card of a **running** Banana Pro, without taking the card out. The board receives the image over the network, writes it to its own card, checks it and restarts into the new system. The name: to *flash* an image is the usual word for writing it to a card or chip, *net* because it goes over the network.

It was made for testing Armbian images as a board maintainer: before every release there are several images to try (Debian and Ubuntu, minimal and desktop), and moving the card between the board and a card reader each time is slow and wears out the slot.

**Status:** works on the Banana Pro (Allwinner A20), tested with Armbian 26.11.3: a 2 GB image in about 6 minutes, the board was back on the network 50 seconds later. Other A20 boards (Banana Pi M1+, Olimex) should work the same way, not tested yet.

## Quick start

```bash
cd netflash
./netflash.sh --board 192.168.0.182 --image ~/Downloads/Armbian_26.11.3_Bananapipro_trixie_current_6.18.65_minimal.img.xz
```

The script shows a summary (board model, card, image, size) and asks you to type `YES` before it changes anything.

| Option | Meaning |
|---|---|
| `--board ADDRESS` | IP address or name of the board (SSH) |
| `--image WHAT` | an image file (`.img`, `.img.xz`, `.img.zst`, `.img.gz`), a folder (the newest image in it is used) or an `http(s)` address |
| `--user NAME` | SSH account on the board, default `root`; another account needs sudo without a password |
| `--key FILE` | SSH key, default `~/.ssh/banana-pro-test` if it exists |
| `--port N` | port of the receiver on the board, default 5555 (and N+1 for the restart confirmation) |
| `--device DEV` | the card on the board, default: the disk the running system is on |
| `--no-verify` | do not read the card back after writing (faster, less safe) |
| `--yes` | do not ask for confirmation |

Fixed settings can go into `~/.config/netflash.conf`:

```bash
BOARD=192.168.0.182
IMAGE=/mnt/nas/images/      # e.g. a share on the NAS mounted on the computer
SSH_KEY=~/.ssh/banana-pro-test
```

**Needed on the computer:** `ssh`, `curl`, `python3`, `xz` (for `.xz`) or `zstd` (for `.zst`). **On the board:** a running Armbian or Debian with systemd, a network connection, SSH as root (or a user with sudo without a password), and the system started from the SD card.

## The idea in one picture

![The idea: computer, RAM disk on the board, SD card](diagramy/diagram-przeglad.png)

The trick is in step 1. Writing the image **overwrites the system the board is running from**. So everything that does the writing (a static busybox and a small receiver script) is first copied to a RAM disk (tmpfs). From then on nothing needed for the writing is read from the card that is being replaced.

## Step by step

![Step by step](diagramy/diagram-kroki.png)

## What runs where during the write

![What runs where during the write](diagramy/diagram-zapis.png)

## Safety checks

- The image is checked against its `.sha` file first, when there is one (Armbian publishes them). A download is completed before anything is written to the board.
- The board must be a 32-bit ARM (A20), the system must be on an SD card (`/dev/mmcblkN`), and the image must fit on the card.
- Nothing changes on the board before you type `YES`.
- Two checksums: of what arrived over the network and of what is read back from the card (with the page cache dropped, so it really comes from the card). Both must equal the checksum the computer computed while sending.
- The board restarts only after the computer confirms. If anything is wrong (also a broken `.xz` archive found while unpacking), the board does not restart and the old system is unfrozen.
- The restart does not wait for anything that could hang, and the hardware watchdog is armed as a fallback. The computer checks that the board really went down and warns you if it did not.

## Limits and risks

- If the writing stops halfway (power, network), the card no longer boots and has to be written in a card reader (below).
- If the new image does not boot at all, the next one also has to be written in a card reader: the script needs a running system on the board.
- A fresh Armbian starts with the first-login wizard (`root` / `1234`), and its IP address may change.
- The SSH host key of the board changes with every new image. The script keeps its own `known_hosts` file (`~/.cache/netflash/known_hosts`) and removes the board's entry after writing. If the first boot creates new keys once more, remove the entry with `ssh-keygen -R ADDRESS -f ~/.cache/netflash/known_hosts`.

### Writing the card in a card reader without sudo

When the board does not boot, the card can be written on the computer through Docker (the user must be in the `docker` group). **Check the device name with `lsblk` first**, the command overwrites the whole disk:

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL          # the card: TRAN usb, RM 1, e.g. sda
docker run --rm --privileged -v /dev/sdX:/dev/card -v "$PWD/image.img":/image.img:ro debian:trixie \
  sh -c 'dd if=/image.img of=/dev/card bs=4M conv=fsync status=progress'
```

## What went wrong in the first test

Worth knowing, because it explains two parts of the script:

1. **The board did not restart.** Most likely `sync` before the restart hung. Now the restart goes without `sync` (the data is already on the card thanks to `dd conv=fsync`), and the hardware watchdog resets the board if the restart does not happen.
2. **The old system damaged the new image.** Programs of the old system kept reading files during the write and found data of the new image. The ext4 driver took that as an error and wrote its old superblock to the card, on top of the new image, even though the file system was read-only. U-Boot then could not find the boot files: black screen. Now all programs of the old system are frozen (cgroup freezer) for the whole write.

The card from that test was checked in a card reader: only 2 of 124 blocks of 16 MiB differed from the image, the first one at the superblock.

## Plans

- **Banana Pi M1+ and Olimex A20 boards:** test as soon as the boards are at hand. Then also a warning when the image is meant for another board (the board name is in the image file name and in `/etc/armbian-release` on the board).
- **Other boards (later, if needed):** the busybox for the board's CPU (`uname -m`: arm64, riscv64), and systems started from NVMe, USB or SATA, allowed only with an extra option.
- **Images on the NAS:** the script already takes a folder and uses the newest image in it, so a share on the NAS is enough.
- **An application** (idea): a window where you enter the board's address and login, pick an image from a list and start it. This script would do the work inside.
- **Considered and put aside:** booting from the network (TFTP + NBD) does not test U-Boot and the first boot from the card; FEL over USB needs a special U-Boot build; an SD card switch (SDWire) and a power switch controlled over the network would make even non-booting images testable, worth it when there are many tests.

The diagrams are drawn by `diagramy/generuj-diagramy.py` (needs Inkscape), which also checks that every text fits inside its box. Change the texts there and run it again.
