import Toybox.Lang;
import Toybox.Test;

//! Official Garmin Connect IQ "Run No Evil" unit tests for Nomad 965.
//! Excluded automatically from release builds; run via `monkeyc --unit-test` or `./build.sh test`.

(:test)
function testJakartaKemenagSchedule(logger as Test.Logger) as Boolean {
    var s = SalahCalculator.compute(2026, 12, 30, 13.7d, -6.2088d, 106.8456d, 7.0d, 0, 1);

    Test.assertMessage(s.fajr < s.shuruq, "Fajr must precede Shuruq");
    Test.assertMessage(s.shuruq < s.dhuhr, "Shuruq must precede Dhuhr");
    Test.assertMessage(s.dhuhr < s.asr, "Dhuhr must precede Asr");
    Test.assertMessage(s.asr < s.maghrib, "Asr must precede Maghrib");
    Test.assertMessage(s.maghrib < s.isha, "Maghrib must precede Isha");

    // Expected astronomical windows for Jakarta in late December (WIB UTC+7)
    Test.assertMessage(s.fajr > 4.0d && s.fajr < 4.5d, "Jakarta Fajr window");
    Test.assertMessage(s.dhuhr > 11.7d && s.dhuhr < 12.2d, "Jakarta Dhuhr window");
    Test.assertMessage(s.maghrib > 17.8d && s.maghrib < 18.4d, "Jakarta Maghrib window");

    Test.assertMessage(s.qiblaDeg >= 294 && s.qiblaDeg <= 296, "Jakarta Qibla should be ~295 deg");
    Test.assertEqualMessage(s.qiblaDir, "WNW", "Jakarta Qibla compass should be WNW");
    Test.assertEqualMessage(s.nextName, "ASR", "At 13:42 next prayer in Jakarta should be ASR");
    Test.assertMessage(s.isDaylight, "13:42 in Jakarta should be daylight");
    Test.assertMessage(s.intervalProgress >= 0.0f && s.intervalProgress <= 1.0f, "Interval progress within [0,1]");
    return true;
}

(:test)
function testTokyoWinterTravelMwl(logger as Test.Logger) as Boolean {
    var s = SalahCalculator.compute(2026, 12, 30, 14.25d, 35.6762d, 139.6503d, 9.0d, 1, 1);

    Test.assertMessage(s.fajr > 5.0d && s.fajr < 5.6d, "Tokyo Dec Fajr window");
    Test.assertMessage(s.maghrib > 16.4d && s.maghrib < 16.9d, "Tokyo Dec early sunset window");
    Test.assertMessage(s.qiblaDeg >= 292 && s.qiblaDeg <= 294, "Tokyo Qibla should be ~293 deg");
    Test.assertEqualMessage(s.nextName, "ASR", "At 14:15 next prayer in Tokyo should be ASR");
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
function testLondonWestLonAndPostIshaRollover(logger as Test.Logger) as Boolean {
    // Late evening after Isha -> next prayer must roll over to tomorrow's Fajr
    var s = SalahCalculator.compute(2026, 12, 30, 22.5d, 51.5074d, -0.1278d, 0.0d, 4, 1);
    Test.assertMessage(s.qiblaDeg >= 118 && s.qiblaDeg <= 120, "London Qibla should be ~119 deg");
    Test.assertEqualMessage(s.qiblaDir, "ESE", "London Qibla compass should be ESE");
    Test.assertEqualMessage(s.nextName, "FAJR", "After Isha next prayer must roll over to FAJR");
    Test.assertMessage(!s.isDaylight, "22:30 in London must be nighttime");
    return true;
}

(:test)
function testHighLatitudeSummerNoCrash(logger as Test.Logger) as Boolean {
    // Extreme northern summer solstice (midnight sun) must clamp cleanly without NaN
    var s = SalahCalculator.compute(2026, 6, 21, 22.0d, 68.0d, 18.0d, 2.0d, 1, 1);
    Test.assertMessage(s.intervalProgress >= 0.0f && s.intervalProgress <= 1.0f, "Progress must stay clamped");
    Test.assertMessage(s.countdownStr.length() > 0, "Countdown must remain valid");
    return true;
}

(:test)
function testFormatTimeEdgeCases(logger as Test.Logger) as Boolean {
    Test.assertEqualMessage(SalahCalculator.formatTime(0.0d, true), "00:00", "24h midnight");
    Test.assertEqualMessage(SalahCalculator.formatTime(0.0d, false), "12:00", "12h midnight");
    Test.assertEqualMessage(SalahCalculator.formatTime(12.5d, false), "12:30", "12h noon");
    Test.assertEqualMessage(SalahCalculator.formatTime(15.3667d, true), "15:22", "24h afternoon");
    Test.assertEqualMessage(SalahCalculator.formatTime(23.9999d, true), "00:00", "23:59:59 rounds safely to 00:00");
    return true;
}
