# Nomad 965 v2 — Unleashed Garmin Forerunner 965 Watch Face

![Nomad 965 v2 Watch Face Preview](docs/preview.png)

A 454×454 AMOLED sensor-fusion watch face built specifically for the **Garmin Forerunner 965 (`fr965`)** for travelers who lift, hike, and swim — combining **100% offline GPS Salah times**, a **Solar-Relative Qibla Radar**, an **Offline Barometric Storm Predictor**, a **12-hour Salah + Hourly Rain Day-Timeline**, **9h/3h Bio & UV Flank Wings**, **Contextual Auto-Morphing**, **Jet-Lag & Gym Readiness**, **14 AMOLED Themes** (including **Pure Monochrome** & **Night Red Mono**), and **Native On-Watch Settings**.

## Dial Anatomy — What Is What

![Nomad 965 v2 Dial Anatomy & Metric Guide](docs/layout-guide.png)

## What Makes Nomad 965 v2 Unique

- **Offline Barometric Storm Predictor (`Nomad965Analytics.mc`)**: Reads 6 hours of `SensorHistory.getPressureHistory()`, plots a live pressure trend curve, and calculates the 3-hour derivative ($\Delta P / 3\text{h}$). A drop $\ge 3.0\text{ hPa}$ triggers an offline **`! STORM`** alert banner — ideal for remote hikes with zero cell signal.
- **Solar-Relative Qibla Finder (`SalahCalculator.mc`)**: Computes instantaneous **Solar Azimuth**, **Solar Elevation**, and **Qibla Azimuth** offline from GPS + time. Point 12 o'clock (`☀`) toward the sun in the sky and the golden Kaaba pointer aims directly at Makkah (`QiblaAz - SunAz`) — immune to compass calibration drift and metal interference.
- **12-Hour Salah + Hourly Rain Day-Timeline**: Fuses `Weather.getHourlyForecast()` precipitation probability bars with golden Salah markers (`F`, `D`, `A`, `M`, `I`) and an instant **`DRY XH`** rain-free window predictor so you immediately spot dry daylight windows for hiking, swimming, or gym sessions.
- **Symmetrical 9h / 3h Flank Wings**: Left 9 o'clock wing tracks **2h Body Battery velocity (`BB/H`)** and hours runway; right 3 o'clock wing tracks offline **Solar UV Index**, **Humidity (`H%`)**, and **Wind Speed (`W km/h`)**.
- **Contextual Auto-Morphing HUD**: Automatically switches banners and bottom lenses based on real-time priority (`STORM > PRE-SALAH (<15m) > WORKOUT HR (>=115 bpm) > HIKE (>=500m) > MANUAL`). Press & hold the lower dial anytime to manually cycle all **6 Smart Deck Lenses** (`12h Rain + Salah` → `Solar Qibla` → `Storm/Climb` → `Readiness/Jet-Lag` → `All 5 Salah` → `4h Stress & Env`) with a 2-minute manual hold.
- **Travel Jet-Lag & Gym Readiness Engine**: Computes Body Battery drain/recharge velocity ($\Delta\text{BB}/\text{hr}$) over 2h, synthesizes an instant **`PUSH` / `MOD` / `REST`** cue, shows live **Stress + Recovery (`STR · REC`)**, **Calories + Respiration (`CAL · BR`)**, and tracks your **Home Circadian Bio-Phase** (`PEAK`, `WAKE`, `WIND-DN`, `SLEEP`) when crossing timezones.
- **Pre-Salah Background Temporal Service + Native On-Watch `Menu2` Settings**:
  - `Nomad965BackgroundService` schedules an offline temporal wake 10 minutes before each Salah to refresh the high-contrast Pre-Salah Alert Banner *(note: Garmin Connect IQ restricts vibration/popup wake prompts to Device Apps/Widgets and ignores them on Watch Faces, so Nomad 965 uses the maximum watch-face-sanctioned visual alert + Auto-Morph Qibla lens)*.
  - Hold **UP → Watch Face → Customize** directly on your FR965 to change Theme (**14 themes**, incl. **Pure Monochrome** & **Night Red Mono**), Smooth/Segmented edge bars, Salah Method (Kemenag RI / MWL / Umm Al-Qura / Egyptian / ISNA), Asr Madhab (Shafi'i / Hanafi), Auto-Morph, Pre-Salah Banner, and Home Timezone — **no phone required** even when USB-sideloaded!
- **4 Smooth Curved-Text Quadrant Edge Loading Bars + AMOLED Burn-In Safe AOD**: Smooth rounded arcs with bright progress tips (`Body Battery`, `Battery % + Days`, `Weekly Active Min`, `Daily Steps`), plus large-font (`148px`) per-minute orbital-shifting AOD (`<10%` lit pixels).

---

## How to Put Nomad 965 on Your Forerunner 965

### Step 1: Install Garmin Connect IQ SDK (5 minutes, Free)
1. Download the **Garmin Connect IQ SDK Manager** from [developer.garmin.com/connect-iq/sdk](https://developer.garmin.com/connect-iq/sdk/) (macOS, Windows, or Linux).
2. Sign in with your Garmin account and download the latest **Connect IQ SDK** + **Forerunner 965** under the **Devices** tab.
3. Install **VS Code** and Garmin's official **Monkey C** extension (`garmin.monkey-c`).

### Step 2: Generate Your Developer Key (One-Time)
In VS Code, run Command Palette (`Cmd+Shift+P` / `Ctrl+Shift+P`) → **`Monkey C: Generate a Developer Key`** (or let `./build.sh` generate one automatically).

### Step 3: Build & Install on Your Watch

#### Option A — Direct USB Sideload (Fastest — Full On-Watch Settings Included!)
1. Open this folder in VS Code → **`Monkey C: Build for Device`** → **Forerunner 965** → **Release** (or run `./build.sh`) to generate `bin/Nomad965.prg`.
2. Connect your Forerunner 965 via USB:
   - **Windows**: Open `Forerunner 965 → Internal Storage → GARMIN → APPS`.
   - **macOS**: Use [OpenMTP](https://openmtp.ganeshrvel.com/) (quit Garmin Express first) and open `GARMIN/APPS`.
3. Copy `bin/Nomad965.prg` into **`GARMIN/APPS/`**, eject, and select **Nomad 965** under Watch Faces.
4. Hold **UP → Watch Face → Customize** right on the watch to configure your Salah method, Home Timezone, Theme, and Auto-Morph!
5. *First GPS fix tip*: Step outside and start any GPS activity for ~5 seconds once so your FR965 persists your exact coordinates for offline Salah & Solar Qibla.

#### Option B — Private Beta on Connect IQ Store (Wireless Install + Phone Settings)
1. Run **`Monkey C: Export Project`** (or `./build.sh iq`) to build `bin/Nomad965.iq`.
2. Upload `Nomad965.iq` at [apps.garmin.com/developer/upload](https://apps.garmin.com/developer/upload) with **"Mark as Beta App"** checked (private to your account, instant install).
3. Install from the **Garmin Connect IQ** phone app under **My Device → Beta Apps**.

---

## Testing

- **Offline Static, Memory-Hygiene & Astronomical Regression Suite** (runs in GitHub Actions CI on every push):
  ```bash
  bash -n build.sh
  python3 -W error -m unittest discover -s tests -p "verify_*.py" -v
  ```
- **Garmin Connect IQ Unit Tests ("Run No Evil")** (in `source/tests/SalahCalculatorTest.mc`, automatically excluded from release builds):
  ```bash
  ./build.sh test
  ```
