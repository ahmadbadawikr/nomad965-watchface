# Nomad 965 — Garmin Forerunner 965 Watch Face

![Nomad 965 Watch Face Preview](docs/preview.png)

A 454×454 AMOLED Split HUD watch face built specifically for the **Garmin Forerunner 965 (`fr965`)** for travelers who lift, hike, and swim — featuring **100% offline astronomical GPS Salah times & Qibla bearing**.

## Features

- **4 Curved-Text Quadrant Edge Loading Bars** (`NW`: Body Battery, `NE`: Battery % + Days, `SW`: Weekly Active Min, `SE`: Steps — all reassignable, Segmented or Smooth).
- **Offline GPS Salah & Qibla Engine** (`source/SalahCalculator.mc`): Computes Fajr, Shuruq, Dhuhr, Asr, Maghrib, Isha, live countdown, interval progress bar, and Qibla azimuth directly on the watch from your last GPS / Weather fix — zero internet needed. Supports **Kemenag RI**, **MWL**, **Umm Al-Qura**, **Egyptian**, and **ISNA** with **Shafi'i / Hanafi** Asr.
- **Local Travel Conditions**: GPS city/UTC header, Home/UTC dual clock, local Temp + Hi/Lo, Rain %, Wind, Humidity, Daylight sun-position bar, plus always-visible Altitude, Barometer (hPa), and Sunrise/Sunset.
- **Gym / Hike / Swim Fitness**: Live HR + Resting HR + 4-hour HR sparkline, Recovery Time, SpO2, Stress, Calories, Floors, and Weekly Active Minutes.
- **Press-and-Hold Smart Deck**: Press & hold the lower dial to cycle between **Gym / Body** (`Stress · Kcal · Floors`), **All 5 Salah Timetable** (`FJR · DHR · ASR · MGB · ISH`), and **Hike / Env** (`Altitude · Baro · Resp`). Press & hold Weather or HR on the right to jump straight into the native Garmin widget.
- **AMOLED Burn-In Safe AOD**: Dim stacked numerals with per-minute orbital shifting (<10% lit pixels).

---

## How to Put Nomad 965 on Your Forerunner 965

### Step 1: Install Garmin Connect IQ SDK (5 minutes, Free)
1. Download the **Garmin Connect IQ SDK Manager** from [developer.garmin.com/connect-iq/sdk](https://developer.garmin.com/connect-iq/sdk/) (macOS, Windows, or Linux).
2. Open SDK Manager, sign in with your Garmin account, and download:
   - The latest **Connect IQ SDK** (7.x or 8.x)
   - Under the **Devices** tab → **Forerunner 965**
3. Install **VS Code** and the official **Monkey C** extension by Garmin (`garmin.monkey-c`).

### Step 2: Generate Your Free Developer Key (One-Time)
In VS Code, open the Command Palette (`Cmd+Shift+P` / `Ctrl+Shift+P`) and run:
- **`Monkey C: Generate a Developer Key`** (save it anywhere safe, e.g., `~/.garmin/developer_key.der`).

### Step 3: Build & Install on Your Watch

#### Option A — Direct USB Sideload (Fastest, 1 Minute)
1. Open this `nomad965-watchface` folder in VS Code.
2. Run Command Palette → **`Monkey C: Build for Device`** → pick **`Forerunner 965`** → choose **Release** (or run `./build.sh` in terminal). This creates `bin/Nomad965.prg`.
3. Connect your Forerunner 965 to your computer with its Garmin USB cable:
   - **Windows**: The watch appears in File Explorer under `Forerunner 965` → `Internal Storage` → `GARMIN` → `APPS`.
   - **macOS**: Since Forerunner 965 uses MTP, open the free app **[OpenMTP](https://openmtp.ganeshrvel.com/)** (quit Garmin Express first if it's running) and browse to `GARMIN/APPS`.
4. Copy `bin/Nomad965.prg` into **`GARMIN/APPS/`**.
5. Safely eject/unplug your watch → hold **UP** → **Watch Face** → select **Nomad 965**!
6. *First GPS fix tip*: Step outside or open any GPS activity (e.g. Hike) for 5 seconds once so the watch caches your exact GPS coordinates for Salah times & Qibla.

#### Option B — Private Beta on Connect IQ Store (Unlocks Phone App Settings!)
USB sideloading uses the defaults in `resources/settings/properties.xml` (Emerald Mint, Kemenag RI, Shafi'i, Jakarta Home TZ). If you want to **change colors, Salah method, Home TZ, and edge bars wirelessly from the Garmin Connect IQ phone app**:
1. In VS Code, run **`Monkey C: Export Project`** (or `./build.sh iq`) to create `bin/Nomad965.iq`.
2. Go to [apps.garmin.com/developer/upload](https://apps.garmin.com/developer/upload), upload `Nomad965.iq`, and check **"Mark as Beta App"** (private to your Garmin account only — no public approval wait!).
3. Open the **Garmin Connect IQ** app on your phone → **My Device** → **Beta Apps** → install **Nomad 965** and customize all settings anytime!

---

## Testing

- **Offline Validation & Astronomical Regression Suite** (runs anywhere, also wired into GitHub Actions CI):
  ```bash
  python3 -m unittest discover -s tests -p "verify_*.py" -v
  ```
- **Garmin Connect IQ Unit Tests ("Run No Evil")** (in `source/tests/SalahCalculatorTest.mc`, automatically stripped from release builds):
  ```bash
  ./build.sh test
  ```

