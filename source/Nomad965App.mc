import Toybox.Application;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.WatchUi;

//! Entry point for Nomad 965 v2 (Forerunner 965).
//! Wires foreground WatchFace, on-watch Menu2 settings, and offline Pre-Salah temporal background service.
(:background)
class Nomad965App extends Application.AppBase {
    private var _view as Nomad965View? = null;

    public function initialize() {
        AppBase.initialize();
    }

    public function onStart(state as Dictionary?) as Void {
    }

    public function onStop(state as Dictionary?) as Void {
    }

    public function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new Nomad965View();
        _view = view;
        scheduleNextSalahEvent();
        return [view, new Nomad965Delegate(view)];
    }

    public function getSettingsView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] or Null {
        return [new Nomad965SettingsMenu(), new Nomad965SettingsDelegate(self)];
    }

    public function getServiceDelegate() as [System.ServiceDelegate] {
        return [new Nomad965BackgroundService()];
    }

    public function onBackgroundData(data as Application.PersistableType) as Void {
        if (data instanceof Dictionary) {
            Storage.setValue("bgSalahAlert", data);
        }
        scheduleNextSalahEvent();
        WatchUi.requestUpdate();
    }

    public function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.reloadSettings();
        }
        scheduleNextSalahEvent();
        WatchUi.requestUpdate();
    }

    //! Schedules the offline temporal wake 10 minutes before the next Salah (min 5-min CIQ spacing).
    public function scheduleNextSalahEvent() as Void {
        if (!(Toybox has :Background)) { return; }

        var enabled = true;
        try {
            var e = Properties.getValue("SalahAlert");
            if (e instanceof Boolean) { enabled = e; }
        } catch (ex) {}

        if (!enabled) {
            Background.deleteTemporalEvent();
            return;
        }

        try {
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
            }
            var method = 0;
            var asrFactor = 1;
            var m = Properties.getValue("SalahMethod");
            if (m instanceof Number) { method = m; }
            var a = Properties.getValue("AsrFactor");
            if (a instanceof Number) { asrFactor = a; }

            var monthNum = (greg.month instanceof Number) ? (greg.month as Number) : 1;
            var sched = SalahCalculator.compute(
                greg.year,
                monthNum,
                greg.day,
                clock.hour.toDouble() + clock.min.toDouble() / 60.0d,
                lat,
                lon,
                clock.timeZoneOffset.toDouble() / 3600.0d,
                method,
                asrFactor
            );

            // Fire 10 minutes before next Salah (at least 6 minutes from now to satisfy CIQ 5-min minimum)
            var delayMin = sched.minutesToNext - 10;
            if (delayMin < 6) {
                delayMin = sched.minutesToNext + 5;
            }
            var wakeMoment = now.add(new Time.Duration(delayMin * 60));
            Background.registerForTemporalEvent(wakeMoment);
        } catch (ex) {
            // Safe fallback if temporal registration is throttled
        }
    }
}

function getApp() as Nomad965App {
    return Application.getApp() as Nomad965App;
}
