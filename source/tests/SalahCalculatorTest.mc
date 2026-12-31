import Toybox.Lang;
import Toybox.Test;

//! Official Garmin Connect IQ "Run No Evil" unit tests for Nomad 965 v2.
//! Excluded automatically from release builds; run via `monkeyc --unit-test` or `./build.sh test`.

(:test)
function testJakartaKemenagSchedule(logger as Test.Logger) as Boolean {
    var s = SalahCalculator.compute(2026, 12, 30, 13.7d, -6.2088d, 106.8456d, 7.0d, 0, 1);

    Test.assertMessage(s.fajr < s.shuruq, "Fajr must precede Shuruq");
    Test.assertMessage(s.shuruq < s.dhuhr, "Shuruq must precede Dhuhr");
    Test.assertMessage(s.dhuhr < s.asr, "Dhuhr must precede Asr");
    Test.assertMessage(s.asr < s.maghrib, "Asr must precede Maghrib");
    Test.assertMessage(s.maghrib < s.isha, "Maghrib must precede Isha");

    Test.assertMessage(s.qiblaDeg >= 294 && s.qiblaDeg <= 296, "Jakarta Qibla should be ~295 deg");
    Test.assertEqualMessage(s.qiblaDir, "WNW", "Jakarta Qibla compass should be WNW");
    Test.assertEqualMessage(s.nextName, "ASR", "At 13:42 next prayer in Jakarta should be ASR");
    Test.assertMessage(s.isDaylight, "13:42 in Jakarta should be daylight");
    Test.assertMessage(s.daylightLeftMin > 200, "Daylight remaining before Maghrib should be > 200m");
    return true;
}

(:test)
function testSolarAzimuthAndRelativeQibla(logger as Test.Logger) as Boolean {
    // Late December in Jakarta (-6.2 lat, sun declination -23.2 deg -> sun is South at noon)
    var noon = SalahCalculator.compute(2026, 12, 30, 11.92d, -6.2088d, 106.8456d, 7.0d, 0, 1);
    Test.assertMessage(noon.sunAzimuthDeg >= 170 && noon.sunAzimuthDeg <= 190, "Dec noon sun in Jakarta must be due South (~180)");
    Test.assertMessage(noon.sunElevationDeg > 60.0f, "Dec noon sun elevation in Jakarta must be high");
    Test.assertMessage(noon.relQiblaFromSunDeg >= 0 && noon.relQiblaFromSunDeg < 360, "Relative Qibla angle in [0, 360)");

    // Morning sun must be easterly (0..180), afternoon sun must be westerly (180..360)
    var am = SalahCalculator.compute(2026, 12, 30, 8.5d, -6.2088d, 106.8456d, 7.0d, 0, 1);
    var pm = SalahCalculator.compute(2026, 12, 30, 15.5d, -6.2088d, 106.8456d, 7.0d, 0, 1);
    Test.assertMessage(am.sunAzimuthDeg > 60 && am.sunAzimuthDeg < 160, "Morning sun must be easterly");
    Test.assertMessage(pm.sunAzimuthDeg > 200 && pm.sunAzimuthDeg < 300, "Afternoon sun must be westerly");
    return true;
}

(:test)
function testTokyoWinterTravelMwl(logger as Test.Logger) as Boolean {
    var s = SalahCalculator.compute(2026, 12, 30, 14.25d, 35.6762d, 139.6503d, 9.0d, 1, 1);
    Test.assertMessage(s.fajr > 5.0d && s.fajr < 5.6d, "Tokyo Dec Fajr window");
    Test.assertMessage(s.maghrib > 16.4d && s.maghrib < 16.9d, "Tokyo Dec early sunset window");
    Test.assertMessage(s.qiblaDeg >= 292 && s.qiblaDeg <= 294, "Tokyo Qibla should be ~293 deg");
    return true;
}

(:test)
function testUmmAlQuraFixedIsha90Min(logger as Test.Logger) as Boolean {
    var s = SalahCalculator.compute(2026, 12, 30, 12.0d, 21.4225d, 39.8262d, 3.0d, 2, 1);
    var diff = SalahCalculator.absD((s.isha - s.maghrib) - 1.5d);
    Test.assertMessage(diff < 0.001d, "Umm Al-Qura Isha must be exactly 90 minutes after Maghrib");
    return true;
}

(:test)
function testHanafiAsrLaterThanShafii(logger as Test.Logger) as Boolean {
    var shafii = SalahCalculator.compute(2026, 6, 21, 12.0d, -6.2088d, 106.8456d, 7.0d, 0, 1);
    var hanafi = SalahCalculator.compute(2026, 6, 21, 12.0d, -6.2088d, 106.8456d, 7.0d, 0, 2);
    Test.assertMessage(hanafi.asr > shafii.asr + 0.5d, "Hanafi Asr must be later than Shafi'i Asr");
    return true;
}

(:test)
function testBarometricStormAndAutoMorph(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(NomadAnalytics.classifyBaroDelta(-4.2f), NomadAnalytics.BARO_STORM, "-4.2 hPa/3h must classify as STORM");
    Test.assertEqualMessage(NomadAnalytics.classifyBaroDelta(-1.8f), NomadAnalytics.BARO_FALLING, "-1.8 hPa/3h must classify as FALLING");
    Test.assertEqualMessage(NomadAnalytics.classifyBaroDelta(0.3f), NomadAnalytics.BARO_STEADY, "+0.3 hPa/3h must classify as STEADY");
    Test.assertEqualMessage(NomadAnalytics.classifyBaroDelta(2.1f), NomadAnalytics.BARO_RISING, "+2.1 hPa/3h must classify as RISING");

    // Priority order: STORM > PRE_SALAH > WORKOUT > HIKE > NORMAL
    Test.assertEqualMessage(
        NomadAnalytics.resolveContext(true, NomadAnalytics.BARO_STORM, 5, 145, 1200),
        NomadAnalytics.CTX_STORM,
        "STORM has highest Auto-Morph priority"
    );
    Test.assertEqualMessage(
        NomadAnalytics.resolveContext(true, NomadAnalytics.BARO_STEADY, 10, 145, 1200),
        NomadAnalytics.CTX_PRE_SALAH,
        "PRE_SALAH overrides workout and hike"
    );
    Test.assertEqualMessage(
        NomadAnalytics.resolveContext(true, NomadAnalytics.BARO_STEADY, 45, 140, 1200),
        NomadAnalytics.CTX_WORKOUT,
        "High HR triggers WORKOUT context"
    );
    Test.assertEqualMessage(
        NomadAnalytics.resolveContext(true, NomadAnalytics.BARO_STEADY, 45, 70, 950),
        NomadAnalytics.CTX_HIKE,
        "Elevation >= 500m triggers HIKE context"
    );
    Test.assertEqualMessage(
        NomadAnalytics.resolveContext(false, NomadAnalytics.BARO_STORM, 5, 150, 1500),
        NomadAnalytics.CTX_NORMAL,
        "Disabled Auto-Morph always returns NORMAL"
    );
    return true;
}

(:test)
function testReadinessAndCircadianJetLag(logger as Test.Logger) as Boolean {
    var pushScore = NomadAnalytics.computeReadinessScore(90, 15, 4);
    Test.assertEqualMessage(NomadAnalytics.readinessLabel(pushScore), "PUSH HARD", "High BB + low stress -> PUSH HARD");

    var recScore = NomadAnalytics.computeReadinessScore(22, 80, 40);
    Test.assertEqualMessage(NomadAnalytics.readinessLabel(recScore), "RECOVER", "Low BB + high stress -> RECOVER");

    Test.assertEqualMessage(NomadAnalytics.computeHomeBioPhase(2.0d), "SLEEP", "02:00 home time -> SLEEP");
    Test.assertEqualMessage(NomadAnalytics.computeHomeBioPhase(14.0d), "PEAK", "14:00 home time -> PEAK");
    Test.assertEqualMessage(NomadAnalytics.computeHomeBioPhase(21.5d), "WIND-DN", "21:30 home time -> WIND-DN");
    return true;
}

(:test)
function testFormatTimeEdgeCases(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(SalahCalculator.formatTime(0.0d, true), "00:00", "24h midnight");
    Test.assertEqualMessage(SalahCalculator.formatTime(0.0d, false), "12:00", "12h midnight");
    Test.assertEqualMessage(SalahCalculator.formatTime(12.5d, false), "12:30", "12h noon");
    Test.assertEqualMessage(SalahCalculator.formatTime(23.9999d, true), "00:00", "23:59:59 wraps safely");
    return true;
}
