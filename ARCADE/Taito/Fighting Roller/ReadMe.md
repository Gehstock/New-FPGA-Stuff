# Fighting Roller / Roller Aces (FPGA Arcade Core)

FPGA implementation of the 1983 arcade classic **Fighting Roller** (Kaneko) / **Roller Aces** (Williams) for MiST and compatible FPGA platforms.

---

The Analog Sound Section (`0xEC00`–`0xEC0F`)
IS not right, there are 3 LM556 or similiar(dip14) and 5 Unidentifid Chips (dip8)
---

## Supported ROM Sets
* **`fightrol`** – *Fighting Roller* (Kaneko, Japan)
* **`rollace`** – *Roller Aces* (Williams, Set 1)
* **`rollace2`** – *Roller Aces* (Williams, Set 2)

---

## Controls & OSD Options

### Controls
* **D-Pad / Joystick:** Steer & accelerate skater
* **Button 1 (`Fire A`):** Jump
* **Button 2 (`Fire B`):** Punch
* **Coin / Start:** Coin insert & 1P / 2P Start

### MiST OSD Menu (`CONF_STR`)

| **Option** | **Values** | **Description** |
|---|---|---|
| **Lives** | `3`, `2`, `5`, `7` | Starting lives per credit |
| **Bonus Life** | `None`, `20k`, `50k`, `100k` | Score threshold for extra life |
| **Difficulty** | `A`, `B`, `C`, `D` | Game difficulty setting |
| **Cabinet** | `Upright`, `Cocktail` | Cabinet type (screen flip for 2P) |
| **Invulnerability** | `Off`, `On` | Invulnerability / test cheat DIP |
| **Freeze** | `Off`, `On` | Pause video output (hardware freeze DIP) |
| **Service** | `Off`, `On` | Service / test mode |
| **Reset** | – | Reset the core |
