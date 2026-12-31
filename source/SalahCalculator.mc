import Toybox.Lang;
import Toybox.Math;

//! 100% offline astronomical Salah, Solar Azimuth & Relative-Qibla calculator.
//! Annotated (:background) so the Pre-Salah background temporal service can share it.
(:background)
class SalahSchedule {
    public var fajr as Double = 4.5d;
    public var shuruq as Double = 5.8d;
    public var dhuhr as Double = 12.0d;
    public var asr as Double = 15.3d;
    public var maghrib as Double = 18.0d;
    public var isha as Double = 19.2d;

    public var qiblaDeg as Number = 295;
    public var qiblaDir as String = "WNW";
    public var sunAzimuthDeg as Number = 240;
    public var sunElevationDeg as Float = 30.0f;
    //! Clockwise angle from Sun (12 o'clock) to Kaaba: point 12 o'clock at sun -> pointer aims at Makkah
    public var relQiblaFromSunDeg as Number = 55;

    public var nextName as String = "ASR";
    public var nextShort as String = "ASR";
    public var nextTime as Double = 15.3d;
    public var nextIndex as Number = 2; // 0=Fajr, 1=Dhuhr, 2=Asr, 3=Maghrib, 4=Isha
    public var minutesToNext as Number = 60;
    public var countdownStr as String = "--";
    public var intervalProgress as Float = 0.5f;
    public var isDaylight as Boolean = true;
    public var daylightPct as Float = 0.5f;
    public var daylightLeftMin as Number = 0;
}

(:background)
module SalahCalculator {
    // Literal constants (compatible across all Connect IQ Monkey C SDK versions)
    const D2R as Double = 0.017453292519943295d;
    const R2D as Double = 57.29577951308232d;
    const KAABA_LAT as Double = 21.4225d;
    const KAABA_LON as Double = 39.8262d;

    function fixAngle(a as Double) as Double {
        var r = a - 360.0d * Math.floor(a / 360.0d);
        return (r < 0.0d) ? (r + 360.0d) : r;
    }

    function fixHour(h as Double) as Double {
        var r = h - 24.0d * Math.floor(h / 24.0d);
        return (r < 0.0d) ? (r + 24.0d) : r;
    }

    function clampUnit(x as Double) as Double {
        if (x > 1.0d) { return 1.0d; }
        if (x < -1.0d) { return -1.0d; }
        return x;
    }

    function absD(x as Double) as Double {
        return (x < 0.0d) ? -x : x;
    }

    function dSin(d as Double) as Double { return Math.sin(d * D2R); }
    function dCos(d as Double) as Double { return Math.cos(d * D2R); }
    function dTan(d as Double) as Double { return Math.tan(d * D2R); }
    function dAsin(x as Double) as Double { return Math.asin(clampUnit(x)) * R2D; }
    function dAcos(x as Double) as Double { return Math.acos(clampUnit(x)) * R2D; }
    function dAtan(x as Double) as Double { return Math.atan(x) * R2D; }
    function dAtan2(y as Double, x as Double) as Double { return Math.atan2(y, x) * R2D; }

    function julianDate(year as Number, month as Number, day as Number) as Double {
        var y = year;
        var m = month;
        if (m <= 2) {
            y -= 1;
            m += 12;
        }
        var a = Math.floor(y.toDouble() / 100.0d);
        var b = 2.0d - a + Math.floor(a / 4.0d);
        return Math.floor(365.25d * (y + 4716).toDouble())
            + Math.floor(30.6001d * (m + 1).toDouble())
            + day.toDouble() + b - 1524.5d;
    }

    //! Returns [declinationDeg, equationOfTimeHours]
    function sunPosition(jd as Double) as Array<Double> {
        var d = jd - 2451545.0d;
        var g = fixAngle(357.529d + 0.98560028d * d);
        var q = fixAngle(280.459d + 0.98564736d * d);
        var l = fixAngle(q + 1.915d * dSin(g) + 0.020d * dSin(2.0d * g));
        var e = 23.439d - 0.00000036d * d;
        var ra = dAtan2(dCos(e) * dSin(l), dCos(l)) / 15.0d;
        var decl = dAsin(dSin(e) * dSin(l));
        var eqt = q / 15.0d - fixHour(ra);
        if (eqt > 12.0d) { eqt -= 24.0d; }
        if (eqt < -12.0d) { eqt += 24.0d; }
        return [decl, eqt] as Array<Double>;
    }

    function sunAngleTime(jdBase as Double, lat as Double, angle as Double, dayFrac as Double, isMorning as Boolean) as Double {
        var sp = sunPosition(jdBase + dayFrac);
        var decl = sp[0];
        var noon = fixHour(12.0d - sp[1]);
        var num = -dSin(angle) - dSin(lat) * dSin(decl);
        var den = dCos(lat) * dCos(decl);
        if (absD(den) < 0.00001d) {
            return noon;
        }
        var t = dAcos(num / den) / 15.0d;
        return isMorning ? (noon - t) : (noon + t);
    }

    function asrTime(jdBase as Double, lat as Double, factor as Number, dayFrac as Double) as Double {
        var sp = sunPosition(jdBase + dayFrac);
        var decl = sp[0];
        var noon = fixHour(12.0d - sp[1]);
        var alt = dAtan(1.0d / (factor.toDouble() + dTan(absD(lat - decl))));
        var num = dSin(alt) - dSin(lat) * dSin(decl);
        var den = dCos(lat) * dCos(decl);
        if (absD(den) < 0.00001d) {
            return noon + 3.0d;
        }
        return noon + dAcos(num / den) / 15.0d;
    }

    function computeQiblaDeg(lat as Double, lon as Double) as Number {
        var dLon = KAABA_LON - lon;
        var y = dSin(dLon);
        var x = dCos(lat) * dTan(KAABA_LAT) - dSin(lat) * dCos(dLon);
        return Math.round(fixAngle(dAtan2(y, x))).toNumber() % 360;
    }

    //! 16-point compass label (e.g., WNW for 295 deg)
    function compassLabel(deg as Number) as String {
        var dirs = [
            "N", "NNE", "NE", "ENE",
            "E", "ESE", "SE", "SSE",
            "S", "SSW", "SW", "WSW",
            "W", "WNW", "NW", "NNW"
        ] as Array<String>;
        var idx = (((deg * 10 + 112) / 225) % 16);
        return dirs[idx];
    }

    function formatTime(hoursFloat as Double, is24h as Boolean) as String {
        var totalMin = Math.round(fixHour(hoursFloat) * 60.0d).toNumber() % 1440;
        var h = totalMin / 60;
        var m = totalMin % 60;
        if (!is24h) {
            h = h % 12;
            if (h == 0) { h = 12; }
            return h.format("%d") + ":" + m.format("%02d");
        }
        return h.format("%02d") + ":" + m.format("%02d");
    }

    function formatDurationMin(mins as Number) as String {
        var mClamped = (mins < 0) ? 0 : mins;
        var h = mClamped / 60;
        var m = mClamped % 60;
        return (h > 0)
            ? (h.format("%d") + "h " + m.format("%02d") + "m")
            : (m.format("%d") + "m");
    }

    //! Compute full daily Salah schedule, solar azimuth, relative Qibla angle, and live countdown.
    //! method: 0=Kemenag RI, 1=MWL, 2=Umm Al-Qura, 3=Egyptian, 4=ISNA
    function compute(
        year as Number,
        month as Number,
        day as Number,
        nowHours as Double,
        lat as Double,
        lon as Double,
        tzHours as Double,
        method as Number,
        asrFactor as Number
    ) as SalahSchedule {
        var fajrAngle = 20.0d;
        var ishaAngle = 18.0d;
        var ishaFixedMin = 0.0d;
        var dhuhrMargin = 2.0d / 60.0d;

        if (method == 1) {
            fajrAngle = 18.0d;
            ishaAngle = 17.0d;
            dhuhrMargin = 1.0d / 60.0d;
        } else if (method == 2) {
            fajrAngle = 18.5d;
            ishaFixedMin = 90.0d;
            dhuhrMargin = 1.0d / 60.0d;
        } else if (method == 3) {
            fajrAngle = 19.5d;
            ishaAngle = 17.5d;
            dhuhrMargin = 1.0d / 60.0d;
        } else if (method == 4) {
            fajrAngle = 15.0d;
            ishaAngle = 15.0d;
            dhuhrMargin = 1.0d / 60.0d;
        }

        var jdBase = julianDate(year, month, day) - lon / 360.0d;
        var offset = tzHours - lon / 15.0d;
        var spNoon = sunPosition(jdBase + 0.5d);
        var midday = fixHour(12.0d - spNoon[1]);

        var out = new SalahSchedule();
        out.fajr    = fixHour(sunAngleTime(jdBase, lat, fajrAngle, 5.0d / 24.0d, true) + offset);
        out.shuruq  = fixHour(sunAngleTime(jdBase, lat, 0.833d,    6.0d / 24.0d, true) + offset);
        out.dhuhr   = fixHour(midday + offset + dhuhrMargin);
        out.asr     = fixHour(asrTime(jdBase, lat, (asrFactor == 2) ? 2 : 1, 15.0d / 24.0d) + offset);
        out.maghrib = fixHour(sunAngleTime(jdBase, lat, 0.833d,    18.0d / 24.0d, false) + offset);
        if (ishaFixedMin > 0.0d) {
            out.isha = fixHour(out.maghrib + ishaFixedMin / 60.0d);
        } else {
            out.isha = fixHour(sunAngleTime(jdBase, lat, ishaAngle, 19.0d / 24.0d, false) + offset);
        }

        out.qiblaDeg = computeQiblaDeg(lat, lon);
        out.qiblaDir = compassLabel(out.qiblaDeg);

        // Live Solar Azimuth & Elevation -> Solar-Relative Qibla Angle (zero magnetometer drift!)
        var spNow = sunPosition(jdBase + nowHours / 24.0d);
        var declNow = spNow[0];
        var solarTime = fixHour(nowHours - offset + spNow[1]);
        var hourAngle = (solarTime - 12.0d) * 15.0d;
        out.sunElevationDeg = dAsin(
            dSin(lat) * dSin(declNow) + dCos(lat) * dCos(declNow) * dCos(hourAngle)
        ).toFloat();
        var sunAzY = -dSin(hourAngle) * dCos(declNow);
        var sunAzX = dSin(declNow) * dCos(lat) - dCos(declNow) * dSin(lat) * dCos(hourAngle);
        out.sunAzimuthDeg = Math.round(fixAngle(dAtan2(sunAzY, sunAzX))).toNumber() % 360;
        out.relQiblaFromSunDeg = (out.qiblaDeg - out.sunAzimuthDeg + 360) % 360;

        // Post-midnight high-latitude Isha handling
        var ishaOrd = (out.isha < out.maghrib) ? (out.isha + 24.0d) : out.isha;
        var timesOrd = [out.fajr, out.dhuhr, out.asr, out.maghrib, ishaOrd] as Array<Double>;
        var timesDisp = [out.fajr, out.dhuhr, out.asr, out.maghrib, out.isha] as Array<Double>;
        var names = ["FAJR", "DHUHR", "ASR", "MAGHRIB", "ISHA"] as Array<String>;
        var shorts = ["FJR", "DHR", "ASR", "MGB", "ISH"] as Array<String>;

        var nextIdx = -1;
        for (var i = 0; i < 5; i++) {
            if (timesOrd[i] > nowHours) {
                nextIdx = i;
                break;
            }
        }

        var prevH as Double;
        var nextH as Double;
        if (nextIdx == -1) {
            nextIdx = 0;
            prevH = timesOrd[4];
            nextH = timesOrd[0] + 24.0d;
        } else {
            nextH = timesOrd[nextIdx];
            prevH = (nextIdx == 0) ? (timesOrd[4] - 24.0d) : timesOrd[nextIdx - 1];
        }

        out.nextIndex = nextIdx;
        out.nextName = names[nextIdx];
        out.nextShort = shorts[nextIdx];
        out.nextTime = timesDisp[nextIdx];

        var remMin = Math.round((nextH - nowHours) * 60.0d).toNumber();
        if (remMin < 1) { remMin = 1; }
        out.minutesToNext = remMin;
        out.countdownStr = formatDurationMin(remMin);

        var span = nextH - prevH;
        if (span > 0.01d) {
            var p = ((nowHours - prevH) / span).toFloat();
            if (p < 0.0f) { p = 0.0f; }
            if (p > 1.0f) { p = 1.0f; }
            out.intervalProgress = p;
        }

        // Daylight progress & daylight remaining before Maghrib (critical for hikes)
        if (nowHours >= out.shuruq && nowHours <= out.maghrib && (out.maghrib - out.shuruq) > 0.1d) {
            out.isDaylight = true;
            out.daylightPct = ((nowHours - out.shuruq) / (out.maghrib - out.shuruq)).toFloat();
            out.daylightLeftMin = Math.round((out.maghrib - nowHours) * 60.0d).toNumber();
        } else {
            out.isDaylight = false;
            out.daylightPct = (nowHours < out.shuruq) ? 0.0f : 1.0f;
            out.daylightLeftMin = 0;
        }

        return out;
    }
}
