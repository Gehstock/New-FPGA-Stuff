# Taito Nunchackun HW Core for MiST

FPGA implementation of the Taito / Kaneko Z80 arcade hardware family (*Samurai*, *Mission 660*, *Vs. Gong Fight* and variants) for the **MiST** FPGA board.

## Supported Games

| Game Title | MAME Set | Year | Manufacturer | `core_mod` |
| :--- | :--- | :---: | :--- | :---: |
| **Samurai / Tsamurai** | `tsamurai` | 1985 | Kaneko / Taito | `0` |
| **Nunchackun** | `nunchaku` | 1985 | Taito | `0` |
| **Go Go! Mr. Yamaguchi** | `yamagchi` | 1985 | Kaneko / Taito | `0` |
| **Lady Master of Kung Fu** | `ladymstr` | 1985 | Kaneko / Taito | `0` / `4` |
| **Mission 660** | `m660` | 1986 | Woodplace Inc. / Taito | `1` |
| **The 26th Z** | `the26thz` | 1986 | Woodplace Inc. | `2` |
| **The Alphax Z** | `alphaxz` | 1986 | Woodplace Inc. | `2` |
| **Vs. Gong Fight** | `vsgongf` | 1984 | Kaneko | `3` |
| **Ring Fighter** | `ringfgt` | 1984 | Kaneko / Taito | `5` |   not working

## Hardware Architecture

* **Main CPU:** Z80 @ 3.00 MHz
* **Sound System:**
  * Up to 3× Z80 Audio Sub-CPUs @ 3.00 MHz (sample players & sound drivers)
  * 2× AY-3-8910 / YM2149 PSG sound generators
* **Video System:**
  * Native resolution: `256 × 224` (rotated 90° vertical / Tate orientation)
  * Background tilemap (`8 × 8` tiles, 3 bpp, X/Y hardware scroll)
  * Foreground text/tilemap (`8 × 8` tiles, 3 bpp, per-column vertical scroll, dual bank support)
  * 32 hardware sprites (`32 × 32`, 3 bpp, X/Y flip, scanline buffer)
  * 3× 256-byte RGB444 color PROMs
* **Memory Architecture:**
  * SDRAM Bank 0/1: Main CPU and Audio CPU ROMs
  * SDRAM Bank 2/3: Interleaved 3-plane Background and Sprite graphics ROMs
  * FPGA M9K Block RAM: Foreground graphics ROMs, VRAM, Palette RAM, Color PROMs, and Sprite Linebuffer

## Installation & Usage

1. Copy the compiled core (`Tsamurai.rbf`) and the corresponding `.mra` files to the root directory (or Arcade folder) of your MiST SD card.
2. Place the required MAME ROM `.zip` archives into your `games/mame` (or root) directory on the SD card.
3. Launch the core from the MiST OSD menu and select the desired game via its `.mra` file.

## OSD Menu Options

* **Rotate Controls:** Rotates joystick directions for horizontal/vertical play (`Off` / `On`)
* **Scanlines:** CRT scanline intensity (`Off`, `25%`, `50%`, `75%`)
* **Blend:** Horizontal pixel blending (`Off` / `On`)
* **Swap Buttons:** Swaps Button 1 and Button 2 (`Off` / `On`)
* **Cabinet:** `Upright` / `Cocktail`
* **Lives:** Starting lives (`3`, `4`, `5`, `6`)
* **Bonus Life:** Bonus life threshold (`Normal`, `Hard`, `Easy`, `Very Hard`)
* **Difficulty:** Game difficulty (`Normal`, `Easy`, `Hard`, `Very Hard`)
* **Demo Sounds:** Attract mode sound (`On` / `Off`)
* **Flip Screen:** Flips screen orientation 180° (`Off` / `On`)
* **Reset:** Soft-resets the arcade hardware

## ROM Memory Map (`ioctl_addr`)

| Address Range | Size | Description |
| :--- | :---: | :--- |
| `0x00000 – 0x0BFFF` | 48 KB | Main CPU ROM |
| `0x0C000 – 0x0FFFF` | 16 KB | Audio CPU 1 ROM |
| `0x10000 – 0x13FFF` | 16 KB | Audio CPU 2 ROM |
| `0x14000 – 0x1BFFF` | 32 KB | Audio CPU 3 ROM |
| `0x1C000 – 0x27FFF` | 48 KB | Background Tiles (`gfx1` / `gfx2`, 3× 16 KB bitplanes) |
| `0x28000 – 0x2DFFF` | 24 KB | Foreground Tiles (`gfx2` / `gfx1`, 3× 8 KB bitplanes) |
| `0x2E000 – 0x39FFF` | 48 KB | Sprites (`gfx3`, 3× 16 KB bitplanes) |
| `0x3A000 – 0x3A2FF` | 768 B | Color PROMs (Red, Green, Blue, 256 bytes each) |



ToDo: Graphics, OSD, DIPS
