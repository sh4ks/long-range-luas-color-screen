<p align="center">
  <img src="img/header_banner.png" alt="Long Range LUAs for Color Screens — Fork of Platy's Long Range LUAs for EdgeTX Color Touch Radios (480x272, 480x320, 800x480)">
</p>

<p align="center">
  <strong>🇬🇧 English</strong> &nbsp;|&nbsp; <a href="README_FR.md"><strong>🇫🇷 Lire en Français</strong></a>
</p>

<p align="center">
  <em>A universal color-screen, touchscreen fork of <a href="https://github.com/platy4/platys-long-range-luas">Platy's Long Range LUAs</a>, rebuilt and extended for <strong>EdgeTX 2.11+ / 3.0 color landscape radios</strong> (<strong>480×272</strong>, <strong>480×320</strong>, and <strong>800×480</strong>) and ExpressLRS 2.4 GHz (developed &amp; flight-tested on a RadioMaster TX15 Max at 150 Hz with RP4TD &amp; XR4 true-diversity receivers).</em>
</p>

## Live Demo — All Menus & Features

<p align="center">
  <img src="img/demo_tour.gif" alt="Interactive tour of LRLite: PREFLT, Horizon, 3D Speed toggle, 7 AG02 colors, RTH Pop-Up, 30s GPS buffer, Crash QR, and 100% French build">
</p>

---

## Universal Color-Screen Compatibility (`480×272` • `480×320` • `800×480`)

One single **`LRLite`** widget automatically detects your radio's screen resolution (`LCD_W × LCD_H`) at startup and adapts its layout, font hierarchy, horizon scale, and QR code size with **zero extra CPU cost (≤ 39% peak load on all 3 resolutions)**:

<p align="center">
  <img src="img/screen_resolutions.png" alt="LRLite auto-adapting to 480x272 (TX16S MKII / HelloRadioSky V15-V16), 480x320 (TX15 / GX15 / Jumper T15), and 800x480 (TX16S MK3)">
</p>

| Resolution | EdgeTX Pack | Compatible Radios *(EdgeTX 2.11+ / 3.0, Lua 5.3)* | Native Layout |
| :--- | :--- | :--- | :--- |
| **`480×320`** | `c480x320` | **RadioMaster** TX15, TX15 Max, GX15, GX15 Max • **Jumper** T15, T15 Pro, T15 H7, T22 • **Flysky** PL18, PL18EV, PL18U, ST16 | Mid-size IPS layout + `225×225` QR |
| **`480×272`** | `c480x272` | **RadioMaster** TX16S, TX16S MKII • **HelloRadioSky** V15, V16 • **Jumper** T16, T18, T18 H7 • **FrSky** Horus X10, X10 Express, X12S • **iFlight** Commando 14 • **Fatfish** F16 • **Senduwing** H17 | Compact vertical spacing + `190×190` QR |
| **`800×480`** | `c800x480` | **RadioMaster** TX16S MK3 | Native HD cockpit: XL fonts (`XXLSIZE`/`DBLSIZE`/`MIDSIZE`) + giant `345×345` QR |
| **`128×64`** *(B&W)* | `bw128x64` | Boxer, Pocket, Zorro, TX12, GX12, Jumper T12/T14/T20/T-Pro | Use [Platy's original scripts](https://github.com/platy4/platys-long-range-luas) |

---

## Included in this release: `LRLite` (`EN/` & `FR/`)

Just like Platy's original philosophy, **`LRLite`** stays ultra-light (only 2 files: `main.lua` + `lib_qr.lua`), readable at a glance, and well within EdgeTX's Lua CPU budget on both **STM32F4** and **STM32H7** radios. Two full native language builds are included:

- **`EN/LRLite/`** — **100% English** (`1 PREFLT`, `2 HORIZON`, `3 QR / 30s`)
- **`FR/LRLite/`** — **100% French** (`1 PREVOL`, `2 HORIZON`, `3 QR / 30s`)

> **🚧 Coming Soon — Extended Version (In-Flight 2D GPS Track):**
> A more advanced version featuring a **live 2D GPS flight path display during flight** (plus GPX track export and optional compass) is already in development, but is not yet fully optimized for release. It will be published in a future update once its CPU & SD performance meet the same standards as `LRLite`.

---

## What was adapted from Platy's scripts for Color Touch Radios

Platy's original scripts (`preflt`, `QFlght`/`WFlght`, `recovr`) were engineered for 128×64 B&W radios. Adapting them to **EdgeTX color touchscreen radios (`480×272`, `480×320`, `800×480`, EdgeTX 2.11+ / 3.0 / Lua 5.3)** required:

- **Single unified touchscreen widget**: All 3 screens combined into one full-screen widget with **left/right swipe**, bottom tab bar, scroll wheel, and `PAGE>`/`PAGE<` support.
- **Auto-scaling RGB vector PFD**: Full-height horizon (no cluttering compass), 3-triangle Sutherland-Hodgman ground clipping, curved roll arc with precomputed sin/cos tables, and scrolling speed/altitude tapes — automatically scaled for `480×272`, `480×320`, and `800×480`.
- **EdgeTX Lua 5.3 fixes & anti-`CPU limit` engine**:
  - Uses EdgeTX's real `FONT_MASK` enum constants (never combining `+ BOLD` with `SMLSIZE`/`MIDSIZE`/`DBLSIZE`).
  - Replaces `bit32` / fallback XOR with Lua 5.3's **native `~` bitwise XOR** opcode and **6-phase non-blocking QR encoding** + pre-scaled draw cache (cutting QR peak CPU load by **11×**, completely eliminating `CPU limit` crashes even on STM32F429 radios).
  - Zero per-frame table/closure allocations, 2-level text-width cache, and single-write SD flush.
- **Betaflight CRSF Pitch & Roll sign fix**: Horizon pitch and roll are calibrated directly on real Betaflight + ELRS + EdgeTX hardware (`PitchInv` and `RollInv` options kept in widget settings if another FC like INAV needs inversion).

---

## Personal additions & custom choices

On top of Platy's core telemetry logic and QR encoder, this fork adds features tailored for long-range FPV flights:

1. **Calculated 3D Speed (`3D km/h`)**: Computes true 3D airpath speed `√(GSpd² + (VSpd × 3.6)²)` directly from GPS ground speed and vertical speed, stacked cleanly under `GS km/h`. **Tap the speed block to swap** `GS km/h` ↔ `3D km/h` as the primary readout.
2. **Power & Link visibility**: Added **consumed battery capacity (`mAh`)**, **TX RF power (`mW`)**, and **VTX power (`mW`/`W`)** (auto-detected via `VtxP`/`VTXP`/`VTX` sensor, or tappable manual preset `25mW → 2.5W`).
3. **Automatic RTH Pop-Up (`RETURN TO HOME`)**: When you flip your RTH / GPS Rescue switch (detected via `FM` telemetry), a 4-second high-contrast pop-up alerts you with live Home Distance, Altitude, Battery, and a tap-to-dismiss button, plus a pulsing `RTH ACTIVE` top badge.
4. **Eco-CPU 30-Second Rolling GPS Buffer (SD write ONLY on link loss)**:
   - While flying, the last **30 seconds of GPS positions** (`1 fix/s`, newest overwrites the 30s-old slot) live **100% in RAM** — **zero SD card writes and zero QR calculations during flight**.
   - The exact moment **radio link is lost** (crash, failsafe, or LiPo unplug), all 30 seconds are flushed to the SD card in a single write (`/LOGS/LR_30S/last30s.csv`, fallback `/LOGS/lr_last30s.csv`), and the Google Maps QR code builds automatically.
   - Survives radio reboots and lets you step back through the last 30 seconds (`-5s`, `-1s`, `+1s`, `LAST`, or tap the timeline bar) in case the final packet was lost behind terrain.
5. **7 RadioMaster AG02 CNC Gimbal Color Themes**: Match your radio's anodized gimbals in one tap (`GOLD`, `RED`, `BLACK` stealth B&W, `BLUE`, `GREEN`, `PURPLE`, `ORANGE`), saved automatically across reboots.
6. **Toggleable Compass / Magnetometer (`COMPASS ON` / `OFF`)**: **OFF by default** to keep the Horizon full-height and lightweight — toggle it in **one tap directly on Page 1 (`PREFLT`)** (saved across reboots, or via `HasMag` in widget settings) to display a live scrolling heading tape (`N / E / S / W`) with a Home bearing arrow (`▲`) above the Horizon.

---

## Screen walkthrough

### 7 RadioMaster AG02 Color Themes

<p align="center">
  <img src="img/ag02_themes.png" alt="7 RadioMaster AG02 CNC Gimbal Color Themes: Gold, Red, Black, Blue, Green, Purple, Orange">
</p>

### Page 1 — Pre-Flight (`1 PREFLT` / `1 PREVOL`)

Check your ELRS link (`TX mW`, true-diversity `ANT 1` & `ANT 2`, `VTX PWR`, `LQ`, `SNR`), batteries (`Pack V`, `A`, `mAh`, `TX BATT`), and GPS (`Sats`, `LAT/LON`, `HOME LOCKED`, `30s` buffer) on one clean dashboard.

<p align="center">
  <img src="img/screen_preflt.png" alt="Page 1 Pre-Flight dashboard in English and French">
</p>

### Page 2 — Artificial Horizon (`2 HORIZON`) & RTH Pop-Up

Full-height RGB horizon with large `P` / `R` axis badges, curved roll bank arc, `-30°` quad cruise line (toggleable to `0°` wing), `GS` + `3D km/h`, `ALT m`, `TX`/`VTX mW`, `A`/`mAh`, `VSPD` chevrons, Home distance + cardinal bearing, and automatic RTH pop-up.

<p align="center">
  <img src="img/screen_horizon.png" alt="Page 2 High-Resolution Artificial Horizon and Return To Home pop-up">
</p>

### Page 3 — 30-Second Rolling GPS & Crash Recovery QR (`3 QR / 30s`)

- **In flight (Eco-CPU)**: Quietly records the last 30 seconds in RAM with zero SD writes and zero QR CPU load (`BUILD QR` button available on demand).
- **On radio link loss / reboot**: Saves all 30 seconds to SD immediately and automatically generates a high-contrast Google Maps QR code (`190px` on 480×272, `225px` on 480×320, `345px` on 800×480). Step through `-5s`, `-1s`, `+1s`, `LAST`, or tap directly on the 30-slot scrubber.

<p align="center">
  <img src="img/screen_qr_30s.png" alt="Page 3 Live Eco-CPU 30s ring buffer and Link-Lost Crash Recovery QR Code">
</p>

---

## Installation (EdgeTX 2.11+ / 3.0 Color Radios)

### Requirements
- Any landscape color touchscreen EdgeTX radio (**`480×272`**, **`480×320`**, or **`800×480`**) running **EdgeTX 2.11+ / 3.0** (Lua 5.3).
- **ExpressLRS / CRSF** link with telemetry enabled in Betaflight or INAV (tested at **150 Hz 2.4 GHz** with RadioMaster **RP4TD** & **XR4**).

### Step-by-step
1. **Pick your language folder** (`EN/` for 100% English, or `FR/` for 100% French).
2. **Copy the `LRLite` folder** onto your radio's SD card inside `/WIDGETS/`:
   - `/WIDGETS/LRLite/main.lua`
   - `/WIDGETS/LRLite/lib_qr.lua`
3. **Discover telemetry sensors**: Power your quad with GPS active → on your radio go to **Model (`MDL`) → Telemetry → Discover new sensors**. Once discovered, sensors are picked up automatically (missing sensors simply show `--`).
4. **Assign the widget to a Main View**:
   - Press **TELE** (or long-press the screen → **Configure Screens**).
   - Pick a **1-zone full layout** (recommended), tap the zone → **Select Widget** → choose **`LRLite`**.
5. **Enter Full-Screen Touch Mode** *(important for touchscreen controls in EdgeTX)*:
   - On the normal Main View (when the blue `EdgeTX` top icon is visible), EdgeTX intercepts touch taps.
   - **Double-tap the widget** (or press **ENTER → Full screen**) to activate full touchscreen mode (swipes, tabs, buttons, color picker, and 30s scrubber all become active).

---

## How to switch & control everything

| Action | Touch (Full-Screen Mode) | Physical Buttons |
| :--- | :--- | :--- |
| **Switch pages** | **Swipe Left / Right** anywhere, or tap bottom tabs | `PAGE>` / `PAGE<` or Scroll Wheel |
| **Change AG02 Color Theme** | Tap the **color badge** in the top bar (any page) or **`AG02: ...`** on Page 1 | — |
| **Swap `GS km/h` ↔ `3D km/h`** | Tap the Speed box on Page 2 (`HORIZON`) | — |
| **Switch `QUAD (-30°)` ↔ `WING (0°)`** | Tap **`QUAD`/`WING`** pill on Page 1 or Page 2 | `ENTER` on Page 2 |
| **Toggle Compass / Magnetometer** | Tap **`COMPASS OFF` / `COMPASS ON`** on Page 1 *(saved across reboots)* | — |
| **Cycle manual VTX power preset** | Tap `VTX PWR` (Page 1) or `TX/VTX` card (Page 2) *(when no VTX sensor)* | — |
| **Browse last 30s GPS fixes** | Tap `-5s`, `-1s`, `+1s`, `LAST`, or tap directly on the 30-bar timeline | Scroll Wheel on Page 3 (`ENTER` → `LAST`) |
| **Build QR while still connected** | Tap **`BUILD QR`** on Page 3 *(auto-builds immediately on link loss)* | — |
| **Dismiss RTH Pop-Up** | Tap **`OK (HIDE)`** *(auto-hides after 4s; tap top `RTH ACTIVE` to re-open)* | — |
| **Switch Language (`EN` ↔ `FR`)** | Replace `/WIDGETS/LRLite` with the `EN/LRLite` or `FR/LRLite` folder *(or edit `LANG_CODE` on line 23 of `main.lua`)* | — |

---

## Performance & CPU budget

EdgeTX enforces a strict **20,000 Lua VM instruction** limit per `refresh()` cycle (`MAX_INSTRUCTIONS`). Every screen of `LRLite` was profiled across **`480×272`**, **`480×320`**, and **`800×480`** in a strict EdgeTX Lua 5.3 sandbox (`bit32 = nil`, `load = nil`) — peaking at **≤ 39.0%** on all 3 resolutions:

<p align="center">
  <img src="img/cpu_benchmark.png" alt="EdgeTX Lua 5.3 CPU Load Benchmark for LRLite">
</p>

- **Zero SD card writes during flight** — SD flush only triggers on radio link loss.
- **Zero QR encoding during live flight** — 6-phase non-blocking QR encoder runs only on link loss, history browsing, or on-demand tap.
- **Safety**: EdgeTX runs Lua widgets in a lower-priority task than the RC mixer, so sticks and RF link are never delayed.

---

## Credits

- **Original project & algorithms**: [Platy's Long Range LUAs](https://github.com/platy4/platys-long-range-luas) (`preflt`, `QFlght`/`WFlght`, `recovr` — CRSF telemetry conventions, Quad `-30°` horizon concept, and V3 ECC-M QR tables).
- **Upstream inspirations**: [INAV LuaTelemetry](https://github.com/iNavFlight/LuaTelemetry) & [alufers' EdgeTX GPS QR code](https://github.com/alufers/edgetx-gps-qrcode).
