**English** | [Polski](README.pl.md)

# LeMaker camera (OV5640) on the Banana Pro

The LeMaker camera module on the current Armbian kernel, no kernel changes needed: photos and a live picture on the LCD. Tested on the Banana Pro with Armbian 26.11.11 (kernel 6.18.71), together with the LeMaker 7" LCD and its touch.

| Resolution | Result |
|---|---|
| 640x480 | ✅ works, 30 fps |
| 1280x720 | ✅ works, 30 fps |
| 1920x1080, 2592x1944 | the picture stops after 1-2 frames |

## Installation

Connect the camera with the board **powered off**. Then on the board:

```bash
wget https://github.com/cyryllo/banana-a20/raw/master/camera/dist/lemaker-camera_1.0.0_all.deb
sudo apt install ./lemaker-camera_1.0.0_all.deb
sudo lemaker-camera on
sudo reboot
```

The LCD overlay (`overlays=lemaker-lcd7`) stays as it is, both work at the same time. `sudo lemaker-camera off` disables the camera, removing the package does it too.

## Use

```bash
sudo lemaker-camera photo photo.jpg             # 640x480
sudo lemaker-camera photo photo.jpg 1280x720
sudo lemaker-camera preview                     # live picture on the screen, Ctrl+C ends
```

The preview works in the text console (the minimal image), not on a desktop. It takes most of one CPU core, at 1280x720 a whole one.

## If something does not work

| Symptom | What to do |
|---|---|
| `no camera found` | run `sudo lemaker-camera on` and reboot |
| `the OV5640 sensor does not answer` | power the board off and check the ribbon cable |
| picture upside down | remove the line `rotation = <180>;` from `/usr/share/lemaker-camera/bananapro-lemaker-camera.dts`, run `sudo lemaker-camera on` and reboot |
| horizontal bluish stripes | interference picked up by the camera, strongest in dark scenes; more light helps |

## Technical details

- Pins from `[csi0_para]` in the old `fex` files: data and clocks PE0-PE11 (CSI0), I2C1 (PB18/PB19, address 0x3c), power PH16, reset PH14, standby PH19. The LCD uses other pins.
- Kernel drivers: `ov5640` and `sun4i-csi`, both in the Armbian kernel. The only output format is planar YUV 4:2:0 (`YM12`).
- `sun4i-csi` does not configure the sensor: before capturing, `media-ctl` has to set `YUYV8_2X8` and the same size on the sensor and on `sun4i-csi-0`. `lemaker-camera` does it.
- `lemaker-camera on` compiles the overlay to `/boot/overlay-user/` and adds it to `user_overlays=` in `/boot/armbianEnv.txt`; the previous file is kept as `armbianEnv.txt.before-camera`.
- The package is built by `zbuduj-deb.sh`.
- The Banana Pi M1+ has the same camera pins in its `fex` file, not tested there.
