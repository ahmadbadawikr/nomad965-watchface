import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;

//! Lightweight (:background) ServiceDelegate scheduled 10 minutes before each Salah.
//! Computes upcoming prayer offline from persisted GPS coordinates and wakes the foreground UI
//! via AppBase.onBackgroundData() to display the high-contrast Pre-Salah Alert Banner.
(:background)
class Nomad965BackgroundService extends System.ServiceDelegate {
    public function initialize() {
        ServiceDelegate.initialize();
    }

    public function onTemporalEvent() as Void {
        var clock = System.getClockTime();
        var now = Time.now();
        var greg = Gregorian.info(now, Time.FORMAT_SHORT);

        var lat = -6.2088d;
        var lon = 106.8456d;
        var sLat = Storage.getValue("gpsLat");
        var sLon = Storage.getValue("gpsLon");
        if (sLat instanceof Double && sLon instanceof Double) {
            lat = sLat;
            lon = sLon;
        } else {
            try {
                var pLat = Properties.getValue("DefaultLat");
                var pLon = Properties.getValue("DefaultLon");
                if (pLat instanceof Float || pLat instanceof Double || pLat instanceof Number) { lat = pLat.toDouble(); }
                if (pLon instanceof Float || pLon instanceof Double || pLon instanceof Number) { lon = pLon.toDouble(); }
            } catch (ex) {}
        }

        var method = 0;
        var asrFactor = 1;
        try {
            var m = Properties.getValue("SalahMethod");
            if (m instanceof Number) { method = m; }
            var a = Properties.getValue("AsrFactor");
            if (a instanceof Number) { asrFactor = a; }
        } catch (ex) {}

        var tzHours = clock.timeZoneOffset.toDouble() / 3600.0d;
        var nowHours = clock.hour.toDouble() + clock.min.toDouble() / 60.0d;
        var monthNum = (greg.month instanceof Number) ? (greg.month as Number) : 1;

        var sched = SalahCalculator.compute(
            greg.year,
            monthNum,
            greg.day,
            nowHours,
            lat,
            lon,
            tzHours,
            method,
            asrFactor
        );

        var payload = {
            "name" => sched.nextName,
            "time" => SalahCalculator.formatTime(sched.nextTime, System.getDeviceSettings().is24Hour),
            "mins" => sched.minutesToNext,
            "ts"   => now.value()
        } as Dictionary<String, Object>;

        Background.exit(payload);
    }
}
