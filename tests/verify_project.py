#!/usr/bin/env python3
"""
Best-practice static validation & sensor-fusion regression test suite for Nomad 965 v2.
Runs anywhere with Python 3 (zero external packages or proprietary SDK required).
"""

import glob
import math
import os
import re
import struct
import unittest
import xml.etree.ElementTree as ET

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

D2R = 0.017453292519943295
R2D = 57.29577951308232
KAABA_LAT = 21.4225
KAABA_LON = 39.8262


def fix_angle(a: float) -> float:
    r = a - 360.0 * math.floor(a / 360.0)
    return r + 360.0 if r < 0.0 else r


def fix_hour(h: float) -> float:
    r = h - 24.0 * math.floor(h / 24.0)
    return r + 24.0 if r < 0.0 else r


def clamp_unit(x: float) -> float:
    return max(-1.0, min(1.0, x))


def d_sin(d: float) -> float: return math.sin(d * D2R)
def d_cos(d: float) -> float: return math.cos(d * D2R)
def d_tan(d: float) -> float: return math.tan(d * D2R)
def d_asin(x: float) -> float: return math.asin(clamp_unit(x)) * R2D
def d_acos(x: float) -> float: return math.acos(clamp_unit(x)) * R2D
def d_atan(x: float) -> float: return math.atan(x) * R2D
def d_atan2(y: float, x: float) -> float: return math.atan2(y, x) * R2D


def julian_date(year: int, month: int, day: int) -> float:
    y, m = year, month
    if m <= 2:
        y -= 1
        m += 12
    a = math.floor(y / 100.0)
    b = 2.0 - a + math.floor(a / 4.0)
    return math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + day + b - 1524.5


def sun_position(jd: float):
    d = jd - 2451545.0
    g = fix_angle(357.529 + 0.98560028 * d)
    q = fix_angle(280.459 + 0.98564736 * d)
    l = fix_angle(q + 1.915 * d_sin(g) + 0.020 * d_sin(2.0 * g))
    e = 23.439 - 0.00000036 * d
    ra = d_atan2(d_cos(e) * d_sin(l), d_cos(l)) / 15.0
    decl = d_asin(d_sin(e) * d_sin(l))
    eqt = q / 15.0 - fix_hour(ra)
    if eqt > 12.0:
        eqt -= 24.0
    if eqt < -12.0:
        eqt += 24.0
    return decl, eqt


def compute_qibla(lat: float, lon: float):
    d_lon = KAABA_LON - lon
    deg = int(round(fix_angle(d_atan2(d_sin(d_lon), d_cos(lat) * d_tan(KAABA_LAT) - d_sin(lat) * d_cos(d_lon))))) % 360
    dirs = [
        "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
        "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW",
    ]
    return deg, dirs[((deg * 10 + 112) // 225) % 16]


def compute_salah(year, month, day, now_hours, lat, lon, tz, method, asr_factor=1):
    fajr_a, isha_a, isha_min, dhuhr_m = 20.0, 18.0, 0.0, 2.0 / 60.0
    if method == 1:
        fajr_a, isha_a, dhuhr_m = 18.0, 17.0, 1.0 / 60.0
    elif method == 2:
        fajr_a, isha_min, dhuhr_m = 18.5, 90.0, 1.0 / 60.0
    elif method == 3:
        fajr_a, isha_a, dhuhr_m = 19.5, 17.5, 1.0 / 60.0
    elif method == 4:
        fajr_a, isha_a, dhuhr_m = 15.0, 15.0, 1.0 / 60.0

    jd_base = julian_date(year, month, day) - lon / 360.0
    offset = tz - lon / 15.0

    def sun_angle_time(angle, day_frac, morning):
        decl, eqt = sun_position(jd_base + day_frac)
        noon = fix_hour(12.0 - eqt)
        den = d_cos(lat) * d_cos(decl)
        if abs(den) < 1e-5:
            return noon
        t = d_acos((-d_sin(angle) - d_sin(lat) * d_sin(decl)) / den) / 15.0
        return noon - t if morning else noon + t

    def asr_time(factor, day_frac):
        decl, eqt = sun_position(jd_base + day_frac)
        noon = fix_hour(12.0 - eqt)
        alt = d_atan(1.0 / (factor + d_tan(abs(lat - decl))))
        den = d_cos(lat) * d_cos(decl)
        if abs(den) < 1e-5:
            return noon + 3.0
        return noon + d_acos((d_sin(alt) - d_sin(lat) * d_sin(decl)) / den) / 15.0

    _, eqt_noon = sun_position(jd_base + 0.5)
    midday = fix_hour(12.0 - eqt_noon)

    fajr = fix_hour(sun_angle_time(fajr_a, 5.0 / 24.0, True) + offset)
    shuruq = fix_hour(sun_angle_time(0.833, 6.0 / 24.0, True) + offset)
    dhuhr = fix_hour(midday + offset + dhuhr_m)
    asr = fix_hour(asr_time(2 if asr_factor == 2 else 1, 15.0 / 24.0) + offset)
    maghrib = fix_hour(sun_angle_time(0.833, 18.0 / 24.0, False) + offset)
    isha = (
        fix_hour(maghrib + isha_min / 60.0)
        if isha_min > 0.0
        else fix_hour(sun_angle_time(isha_a, 19.0 / 24.0, False) + offset)
    )

    decl_now, eqt_now = sun_position(jd_base + now_hours / 24.0)
    solar_time = fix_hour(now_hours - offset + eqt_now)
    hour_angle = (solar_time - 12.0) * 15.0
    sun_elev = d_asin(d_sin(lat) * d_sin(decl_now) + d_cos(lat) * d_cos(decl_now) * d_cos(hour_angle))
    sun_az = int(round(fix_angle(d_atan2(
        -d_sin(hour_angle) * d_cos(decl_now),
        d_sin(decl_now) * d_cos(lat) - d_cos(decl_now) * d_sin(lat) * d_cos(hour_angle),
    )))) % 360

    q_deg, q_dir = compute_qibla(lat, lon)
    rel_qibla = (q_deg - sun_az + 360) % 360

    isha_ord = isha + 24.0 if isha < maghrib else isha
    times_ord = [fajr, dhuhr, asr, maghrib, isha_ord]
    names = ["FAJR", "DHUHR", "ASR", "MAGHRIB", "ISHA"]

    next_idx = next((i for i, t in enumerate(times_ord) if t > now_hours), -1)
    if next_idx == -1:
        next_idx = 0
        prev_h, next_h = times_ord[4], times_ord[0] + 24.0
    else:
        next_h = times_ord[next_idx]
        prev_h = times_ord[4] - 24.0 if next_idx == 0 else times_ord[next_idx - 1]

    progress = max(0.0, min(1.0, (now_hours - prev_h) / max(0.01, next_h - prev_h)))
    return {
        "fajr": fajr, "shuruq": shuruq, "dhuhr": dhuhr, "asr": asr,
        "maghrib": maghrib, "isha": isha,
        "next_name": names[next_idx], "progress": progress,
        "qibla_deg": q_deg, "qibla_dir": q_dir,
        "sun_az": sun_az, "sun_elev": sun_elev, "rel_qibla": rel_qibla,
        "is_daylight": shuruq <= now_hours <= maghrib,
    }


def format_time(h_float: float, is24h: bool) -> str:
    total_min = int(round(fix_hour(h_float) * 60.0)) % 1440
    h, m = divmod(total_min, 60)
    if not is24h:
        h = h % 12 or 12
        return f"{h}:{m:02d}"
    return f"{h:02d}:{m:02d}"


def _read_text(path: str) -> str:
    with open(path, encoding="utf-8") as f:
        return f.read()


class TestConnectIQProjectIntegrity(unittest.TestCase):
    def test_all_xml_files_well_formed(self):
        xml_files = glob.glob(os.path.join(ROOT, "**", "*.xml"), recursive=True)
        self.assertGreaterEqual(len(xml_files), 5)
        for path in xml_files:
            with self.subTest(xml=os.path.relpath(path, ROOT)):
                ET.parse(path)

    def test_manifest_targets_fr965_and_v2_permissions(self):
        tree = ET.parse(os.path.join(ROOT, "manifest.xml"))
        ns = {"iq": "http://www.garmin.com/xml/connectiq"}
        app = tree.find("iq:application", ns)
        self.assertIsNotNone(app)
        self.assertEqual(app.attrib["type"], "watchface")
        self.assertEqual(app.attrib["entry"], "Nomad965App")
        self.assertEqual(app.attrib["minApiLevel"], "5.0.0")
        self.assertRegex(
            app.attrib["id"],
            r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
        )
        products = [p.attrib["id"] for p in app.findall("iq:products/iq:product", ns)]
        self.assertIn("fr965", products)

        perms = {p.attrib["id"] for p in app.findall("iq:permissions/iq:uses-permission", ns)}
        for req in ("Background", "ComplicationSubscriber", "Positioning", "SensorHistory", "UserProfile"):
            self.assertIn(req, perms)

    def test_resource_cross_references_resolve(self):
        strings = {
            el.attrib["id"]
            for el in ET.parse(os.path.join(ROOT, "resources/strings/strings.xml")).findall("string")
        }
        props = {
            el.attrib["id"]: el.text
            for el in ET.parse(os.path.join(ROOT, "resources/settings/properties.xml")).findall("property")
        }
        drawables = {
            el.attrib["id"]: el.attrib["filename"]
            for el in ET.parse(os.path.join(ROOT, "resources/drawables/drawables.xml")).findall("bitmap")
        }

        self.assertEqual(props.get("BarStyle"), "1", "BarStyle default must be Smooth (1)")
        self.assertEqual(props.get("AutoMorph"), "true")
        self.assertEqual(props.get("SalahAlert"), "true")

        manifest_text = _read_text(os.path.join(ROOT, "manifest.xml"))
        for ref in re.findall(r"@Strings\.([A-Za-z0-9_]+)", manifest_text):
            self.assertIn(ref, strings)
        for ref in re.findall(r"@Drawables\.([A-Za-z0-9_]+)", manifest_text):
            self.assertIn(ref, drawables)

        settings_text = _read_text(os.path.join(ROOT, "resources/settings/settings.xml"))
        for ref in re.findall(r"@Strings\.([A-Za-z0-9_]+)", settings_text):
            self.assertIn(ref, strings, f"Missing string ID: {ref}")
        for ref in re.findall(r"@Properties\.([A-Za-z0-9_]+)", settings_text):
            self.assertIn(ref, props, f"Missing property ID: {ref}")

        prop_call_re = re.compile(
            r'(?:Properties\.(?:getValue|setValue)|readPropNum|readPropBool|readNum|readBool|readNumericProperty|readDoubleProperty|readStringProperty|readBoolProperty)\(\s*"([^"]+)"'
        )
        for mc_path in glob.glob(os.path.join(ROOT, "source", "**", "*.mc"), recursive=True):
            code = _read_text(mc_path)
            for key in prop_call_re.findall(code):
                self.assertIn(key, props, f"Unknown property '{key}' referenced in {mc_path}")

    def test_launcher_icon_valid_png_60x60(self):
        icon_path = os.path.join(ROOT, "resources/drawables/launcher_icon.png")
        self.assertTrue(os.path.isfile(icon_path))
        with open(icon_path, "rb") as f:
            header = f.read(24)
        self.assertEqual(header[:8], b"\x89PNG\r\n\x1a\n")
        w, h = struct.unpack(">II", header[16:24])
        self.assertEqual((w, h), (60, 60))

    def test_all_fourteen_themes_synced(self):
        settings_tree = ET.parse(os.path.join(ROOT, "resources/settings/settings.xml"))
        theme_setting = settings_tree.find("setting[@propertyKey='@Properties.ThemeId']")
        self.assertIsNotNone(theme_setting)
        entries = theme_setting.findall("settingConfig/listEntry")
        self.assertEqual([int(e.attrib["value"]) for e in entries], list(range(14)))

        view_code = _read_text(os.path.join(ROOT, "source/Nomad965View.mc"))
        for tid in range(1, 14):
            self.assertIn(f"themeId == {tid}", view_code)
        self.assertIn("private function setFg(", view_code)

        menu_code = _read_text(os.path.join(ROOT, "source/Nomad965SettingsMenu.mc"))
        for name in (
            "Crimson Tactical", "Ultraviolet Pulse", "Ocean Cobalt", "Sakura Rose",
            "Forest Olive", "Sunset Coral", "Pure Monochrome", "Night Red Mono",
        ):
            self.assertIn(name, menu_code)


class TestMonkeyCStaticBestPractices(unittest.TestCase):
    def _all_mc_files(self):
        return sorted(glob.glob(os.path.join(ROOT, "source", "**", "*.mc"), recursive=True))

    def test_no_common_monkey_c_pitfalls(self):
        for path in self._all_mc_files():
            rel = os.path.relpath(path, ROOT)
            code = _read_text(path)
            with self.subTest(file=rel):
                self.assertNotIn("Math.abs(", code, "Math.abs() does not exist in Monkey C")
                self.assertIsNone(
                    re.search(r"\bconst\b[^;\n]*Math\.", code),
                    "Monkey C const must be a compile-time literal, not a Math.* expression",
                )
                self.assertIsNone(
                    re.search(r"%\s*\d+\.\d+", code),
                    "Modulo (%) is integer-only in Monkey C; never apply % to floats/doubles",
                )
                self.assertNotIn("System.println", code, "Remove debug println from production code")
                self.assertNotIn(
                    "requestApplicationWake",
                    code,
                    "Background.requestApplicationWake() is ignored on watch faces per Garmin API docs",
                )

    def test_no_sdk9_local_var_type_annotations(self):
        # Connect IQ SDK 9.x forbids explicit `var x as Type` on local variables inside functions.
        local_typed_var = re.compile(r"^\s*var\s+[A-Za-z_][A-Za-z0-9_]*\s+as\s+")
        for path in self._all_mc_files():
            rel = os.path.relpath(path, ROOT)
            in_fn = False
            fn_depth = 0
            for lineno, raw_line in enumerate(_read_text(path).splitlines(), start=1):
                line = re.sub(r"//.*", "", raw_line)
                line = re.sub(r'"(?:\\.|[^"\\])*"', '""', line)
                if not in_fn and re.search(r"\bfunction\s+[A-Za-z_][A-Za-z0-9_]*\s*\(", line):
                    in_fn = True
                    fn_depth = 0
                if in_fn:
                    if fn_depth >= 1:
                        with self.subTest(file=rel, line=lineno):
                            self.assertIsNone(
                                local_typed_var.match(line),
                                f"SDK 9.x rejects local variable type annotation at {rel}:{lineno}: {raw_line.strip()}",
                            )
                    fn_depth += line.count("{") - line.count("}")
                    if fn_depth <= 0 and "{" in line or (fn_depth <= 0 and "}" in line):
                        if fn_depth <= 0:
                            in_fn = False

    def test_background_service_memory_hygiene(self):
        bg_code = _read_text(os.path.join(ROOT, "source/Nomad965Background.mc"))
        self.assertIn("(:background)", bg_code)
        self.assertIn("Background.exit(", bg_code)
        self.assertNotIn("Toybox.Graphics", bg_code, "Keep Graphics out of 32KB background process")
        self.assertNotIn("Toybox.WatchUi", bg_code, "Keep WatchUi out of 32KB background process")

        salah_code = _read_text(os.path.join(ROOT, "source/SalahCalculator.mc"))
        self.assertGreaterEqual(salah_code.count("(:background)"), 2)

        app_code = _read_text(os.path.join(ROOT, "source/Nomad965App.mc"))
        self.assertIn("(:background)", app_code)
        self.assertIn("getServiceDelegate()", app_code)
        self.assertIn("getSettingsView()", app_code)

    def test_balanced_delimiters_in_mc_sources(self):
        for path in self._all_mc_files():
            rel = os.path.relpath(path, ROOT)
            code = _read_text(path)
            cleaned = re.sub(r"//.*", "", code)
            cleaned = re.sub(r'"(?:\\.|[^"\\])*"', '""', cleaned)
            with self.subTest(file=rel):
                self.assertEqual(cleaned.count("{"), cleaned.count("}"), "Unbalanced braces")
                self.assertEqual(cleaned.count("("), cleaned.count(")"), "Unbalanced parens")
                self.assertEqual(cleaned.count("["), cleaned.count("]"), "Unbalanced brackets")

    def test_amoled_burn_in_protection_and_v2_lenses(self):
        view_code = _read_text(os.path.join(ROOT, "source/Nomad965View.mc"))
        for sym in (
            "onEnterSleep()", "onExitSleep()", "drawAod(", "Graphics.COLOR_BLACK",
            "drawLeftWing(", "drawRightWing(",
            "drawTimelineLens(", "drawSolarQiblaLens(", "drawStormHikeLens(",
            "drawReadinessJetLagLens(", "drawFiveSalahLens(", "drawStressClimbLens(",
        ):
            self.assertIn(sym, view_code)

        analytics_code = _read_text(os.path.join(ROOT, "source/Nomad965Analytics.mc"))
        for sym in (
            "computeFeelsLikeC(", "computeDryWindowLabel(",
            "computeBbRunwayLabel(", "computeEstimatedUvIndex(",
        ):
            self.assertIn(sym, analytics_code)

        data_code = _read_text(os.path.join(ROOT, "source/Nomad965Data.mc"))
        for sym in ("collectStressHistory(", "collectElevationGain("):
            self.assertIn(sym, data_code)

    def test_run_no_evil_tests_annotated(self):
        test_code = _read_text(os.path.join(ROOT, "source/tests/SalahCalculatorTest.mc"))
        fns = re.findall(r"function\s+(test[A-Za-z0-9_]+)\s*\(", test_code)
        self.assertGreaterEqual(len(fns), 8)
        self.assertEqual(test_code.count("(:test)"), len(fns))


class TestAstronomicalSalahAndSolarQibla(unittest.TestCase):
    def test_global_travel_cities_chronological_and_qibla(self):
        cases = [
            ("Jakarta", -6.2088, 106.8456, 7.0, 0, 295, "WNW"),
            ("Bali", -8.6705, 115.2126, 8.0, 0, 294, "WNW"),
            ("Singapore", 1.3521, 103.8198, 8.0, 0, 293, "WNW"),
            ("Tokyo", 35.6762, 139.6503, 9.0, 1, 293, "WNW"),
            ("Istanbul", 41.0082, 28.9784, 3.0, 1, 152, "SSE"),
            ("London", 51.5074, -0.1278, 0.0, 4, 119, "ESE"),
            ("New York", 40.7128, -74.0060, -5.0, 4, 58, "ENE"),
        ]
        for name, lat, lon, tz, method, exp_q, exp_dir in cases:
            with self.subTest(city=name):
                res = compute_salah(2026, 12, 30, 12.5, lat, lon, tz, method, 1)
                self.assertLess(res["fajr"], res["shuruq"])
                self.assertLess(res["shuruq"], res["dhuhr"])
                self.assertLess(res["dhuhr"], res["asr"])
                self.assertLess(res["asr"], res["maghrib"])
                self.assertLess(res["maghrib"], res["isha"])
                self.assertAlmostEqual(res["qibla_deg"], exp_q, delta=1)
                self.assertEqual(res["qibla_dir"], exp_dir)
                self.assertTrue(0 <= res["rel_qibla"] < 360)

    def test_solar_azimuth_direction_sanity(self):
        # Dec 30 Jakarta: noon sun is due South (~180), morning Easterly, afternoon Westerly
        noon = compute_salah(2026, 12, 30, 11.92, -6.2088, 106.8456, 7.0, 0, 1)
        am = compute_salah(2026, 12, 30, 8.5, -6.2088, 106.8456, 7.0, 0, 1)
        pm = compute_salah(2026, 12, 30, 15.5, -6.2088, 106.8456, 7.0, 0, 1)
        self.assertTrue(170 <= noon["sun_az"] <= 190)
        self.assertGreater(noon["sun_elev"], 60.0)
        self.assertTrue(60 < am["sun_az"] < 160)
        self.assertTrue(200 < pm["sun_az"] < 300)

    def test_umm_al_qura_fixed_90_min_isha(self):
        res = compute_salah(2026, 12, 30, 12.0, 21.4225, 39.8262, 3.0, 2, 1)
        self.assertAlmostEqual(res["isha"] - res["maghrib"], 1.5, places=5)

    def test_hanafi_asr_later_than_shafii(self):
        shafii = compute_salah(2026, 6, 21, 12.0, -6.2088, 106.8456, 7.0, 0, 1)
        hanafi = compute_salah(2026, 6, 21, 12.0, -6.2088, 106.8456, 7.0, 0, 2)
        self.assertGreater(hanafi["asr"], shafii["asr"] + 0.5)

    def test_post_midnight_summer_isha_and_high_latitude_safety(self):
        res_lon = compute_salah(2026, 6, 21, 22.0, 51.5074, -0.1278, 1.0, 4, 1)
        self.assertEqual(res_lon["next_name"], "ISHA")
        res_arctic = compute_salah(2026, 6, 21, 22.0, 68.0, 18.0, 2.0, 1, 1)
        self.assertFalse(math.isnan(res_arctic["fajr"]))
        self.assertFalse(math.isnan(res_arctic["isha"]))

    def test_format_time_edge_cases(self):
        self.assertEqual(format_time(0.0, True), "00:00")
        self.assertEqual(format_time(0.0, False), "12:00")
        self.assertEqual(format_time(12.5, False), "12:30")
        self.assertEqual(format_time(15.3667, True), "15:22")
        self.assertEqual(format_time(23.9999, True), "00:00")


if __name__ == "__main__":
    unittest.main(verbosity=2)
