**English** | [Polski](README.pl.md)

# netflash: write a new image to a running board over the network

`netflash.sh` runs on your computer and puts a new system image on the SD card (or eMMC) of a **running** ARM board, without taking the card out. The board receives the image over the network, writes it to its own card, checks it and restarts into the new system. The name: to *flash* an image is the usual word for writing it to a card or chip, *net* because it goes over the network.

It was made for testing Armbian images as a board maintainer: before every release there are several images to try (Debian and Ubuntu, minimal and desktop), and moving the card between the board and a card reader each time is slow and wears out the slot.

**Status:** works on the Banana Pro and Banana Pi M1+ (Allwinner A20): a 5 GB desktop image in about 16 minutes, a 2 GB one in about 6. 64-bit boards are supported too, so far tested only on a virtual machine.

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
| `--user NAME` | SSH account on the board, default `root`; another account needs sudo |
| `--key FILE` | SSH key, default `~/.ssh/banana-pro-test` if it exists |
| `--port N` | port of the receiver on the board, default 5555 (and N+1 for the restart confirmation) |
| `--device DEV` | the card on the board, default: the disk the running system is on |
| `--no-verify` | do not read the card back after writing (faster, less safe) |
| `--yes` | do not ask for confirmation |
| `--info` | only show the board, change nothing |
| `--machine` | extra `@netflash KEY=VALUE` lines for other programs |

To log in with a password instead of a key, put it in the environment (it is also used for sudo):

```bash
read -rs NETFLASH_PASSWORD && export NETFLASH_PASSWORD
./netflash.sh --board 192.168.0.182 --user pi --image image.img.xz
```

Fixed settings can go into `~/.config/netflash.conf`:

```bash
BOARD=192.168.0.182
IMAGE=/mnt/nas/images/      # e.g. a share on the NAS mounted on the computer
SSH_KEY=~/.ssh/banana-pro-test
```

**Needed on the computer:** `ssh`, `curl`, `python3`, `xz` (for `.xz`) or `zstd` (for `.zst`). **On the board:** a running Armbian or Debian with systemd, a **network cable** (Wi-Fi would break during the write), SSH as root or a user with sudo, and the system started from the SD card or eMMC.

There is also a window for it: the "Board in the network" target in [PiSafe GUI](https://github.com/cyryllo/pisafe-gui).

## The idea in one picture

![The idea: computer, RAM disk on the board, SD card](diagramy/diagram-przeglad.png)

The trick is in step 1. Writing the image **overwrites the system the board is running from**. So everything that does the writing (a static busybox and a small receiver script) is first copied to a RAM disk (tmpfs). From then on nothing needed for the writing is read from the card that is being replaced.

## Step by step

![Step by step](diagramy/diagram-kroki.png)

## What runs where during the write

![What runs where during the write](diagramy/diagram-zapis.png)

## Safety checks

- The image is checked against its `.sha` file first, when there is one (Armbian publishes them). A download is completed before anything is written to the board.
- The board must be a 32-bit (armv7) or 64-bit ARM, connected with a cable, the system must be on an SD card or eMMC (`/dev/mmcblkN`), and the image must fit on the card.
- You get a warning when the image name does not contain the name of the board.
- Nothing changes on the board before you type `YES`.
- Two checksums: of what arrived over the network and of what is read back from the card (with the page cache dropped, so it really comes from the card). Both must equal the checksum the computer computed while sending.
- If the data read back from the card is wrong, the card is read once more, the different 4 MiB parts are written again and the whole card is checked again (up to 3 times). The numbers of the wrong blocks are printed. If the same blocks keep coming back, the card is worn out.
- The board restarts only after the computer confirms. If anything is wrong (also a broken `.xz` archive found while unpacking), the board does not restart and the old system stays frozen: switch the board off, take the card out and write the image on a computer. Images larger than 4 GB are counted and checked correctly.
- After writing, the old partitions are set read-only and the card is detached from the old system, so its file system driver cannot write anything over the new image before the restart.
- The restart does not wait for anything that could hang, and the hardware watchdog is armed as a fallback. The computer checks that the board really went down and warns you if it did not.

## Limits and risks

- If the writing stops halfway (power, network), the card no longer boots and has to be written in a card reader (below).
- If the new image does not boot at all, the next one also has to be written in a card reader: the script needs a running system on the board.
- A fresh Armbian starts with the first-login wizard (`root` / `1234`), and its IP address may change.
- The SSH host key of the board changes with every new image. The script keeps its own `known_hosts` file (`~/.cache/netflash/known_hosts`) and removes the board's entry after writing. If the key changed anyway (the card was written in a reader, another board got the same address), the script removes the old entry itself before connecting.

### Writing the card in a card reader without sudo

When the board does not boot, the card can be written on the computer through Docker (the user must be in the `docker` group). **Check the device name with `lsblk` first**, the command overwrites the whole disk:

```bash
lsblk -o NAME,SIZE,TRAN,RM,MODEL          # the card: TRAN usb, RM 1, e.g. sda
docker run --rm --privileged -v /dev/sdX:/dev/card -v "$PWD/image.img":/image.img:ro debian:trixie \
  sh -c 'dd if=/image.img of=/dev/card bs=4M conv=fsync status=progress'
```

## Plans

- **Raspberry Pi 3 and 4, Rock Pi 4:** test on real boards.
- **Other boards (later, if needed):** riscv64, and systems started from NVMe, USB or SATA, allowed only with an extra option.
- **Images on the NAS:** the script already takes a folder and uses the newest image in it, so a share on the NAS is enough.
- **An application** (idea): a window where you enter the board's address and login, pick an image from a list and start it. This script would do the work inside.
- **Considered and put aside:** booting from the network (TFTP + NBD) does not test U-Boot and the first boot from the card; FEL over USB needs a special U-Boot build; an SD card switch (SDWire) and a power switch controlled over the network would make even non-booting images testable, worth it when there are many tests.

The diagrams are drawn by `diagramy/generuj-diagramy.py` (needs Inkscape), which also checks that every text fits inside its box. Change the texts there and run it again.
