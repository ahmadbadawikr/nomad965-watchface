import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorHistory;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.Weather;

//! Snapshot of all live FR965 telemetry, GPS coordinates, weather forecasts,
//! barometric storm analytics, Body Battery velocity, jet-lag phase, and Salah/Solar azimuth.
class NomadSnapshot {
    // Clock & Date
    public var hour24 as Number = 12;
    public var minute as Number = 0;
    public var second as Number = 0;
    public var is24h as Boolean = true;
    public var tzOffsetSec as Number = 25200;
    public var tzDeltaHours as Number = 0;
    public var dateStr as String = "WED 30 DEC";
    public var refLabel as String = "UTC";
    public var refTimeStr as String = "05:00";

    // System
    public var batteryPct as Number = 100;
    public var batteryDays as Number = 10;
    public var phoneConnected as Boolean = false;
    public var notifications as Number = 0;

    // GPS & Location
    public var lat as Double = -6.2088d;
    public var lon as Double = 106.8456d;
    public var locationName as String = "GPS";
    public var hasGpsFix as Boolean = false;

    // Local Travel Conditions (Weather + Hourly Forecast + Barometric Storm Predictor)
    public var tempC as Number? = null;
    public var feelsLikeC as Number? = null;
    public var hiTempC as Number? = null;
    public var loTempC as Number? = null;
    public var rainPct as Number? = null;
    public var humidity as Number? = null;
    public var windKph as Number? = null;
    public var uvIndex as Number = 0;
    public var weatherCond as Number? = null;
    public var hourlyRain as Array<Number> = [] as Array<Number>;
    public var dryWindowLabel as String = "HOURLY";
    public var useMetric as Boolean = true;
    public var useCelsius as Boolean = true;
    public var altitudeM as Number? = null;
    public var elevGain3hM as Number = 0;
    public var baroHpa as Number? = null;
    public var baroHistory as Array<Float> = [] as Array<Float>;
    public var baroDelta3h as Float = 0.0f;
    public var baroState as Number = NomadAnalytics.BARO_STEADY;

    // Gym / Hike / Swim Fitness, Readiness & Jet-Lag
    public var heartRate as Number? = null;
    public var restingHr as Number? = null;
    public var hrHistory as Array<Number> = [] as Array<Number>;
    public var hrMin as Number = 50;
    public var hrMax as Number = 120;
    public var bodyBattery as Number? = null;
    public var bbVelocityPerHr as Float = 0.0f;
    public var bbRunwayLabel as String = "HOLD";
    public var stress as Number? = null;
    public var stressAvg as Number? = null;
    public var stressHistory as Array<Number> = [] as Array<Number>;
    public var recoveryHours as Number? = null;
    public var readinessScore as Number = 70;
    public var homeBioPhase as String = "PEAK";
    public var spo2 as Number? = null;
    public var respiration as Number? = null;
    public var steps as Number = 0;
    public var stepGoal as Number = 10000;
    public var activeMinWeek as Number = 0;
    public var activeMinGoal as Number = 150;
    public var calories as Number = 0;
    public var floors as Number = 0;
    public var floorsGoal as Number = 15;

    // Offline GPS Salah, Solar Qibla & Contextual Auto-Morph
    public var salah as SalahSchedule = new SalahSchedule();
    public var activeContext as Number = NomadAnalytics.CTX_NORMAL;
}

//! Gathers live FR965 telemetry safely with strict Monkey C null-guards and GPS persistence.
class NomadDataProvider {
    public function initialize() {
    }

    public function invalidateSalahCache() as Void {
    }

    private function readComplication(type as Complications.Type) as Complications.Value? {
        try {
            var id = new Complications.Id(type);
            var comp = Complications.getComplication(id);
            if (comp != null) {
                return comp.value;
            }
        } catch (ex) {}
        return null;
    }

    private function readNumericProperty(key as String, fallback as Number) as Number {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Number) { return v; }
            if (v instanceof Float) { return v.toNumber(); }
            if (v instanceof Double) { return v.toNumber(); }
        } catch (ex) {}
        return fallback;
    }

    private function readDoubleProperty(key as String, fallback as Double) as Double {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Double) { return v; }
            if (v instanceof Float) { return v.toDouble(); }
            if (v instanceof Number) { return v.toDouble(); }
        } catch (ex) {}
        return fallback;
    }

    private function readStringProperty(key as String, fallback as String) as String {
        try {
            var v = Properties.getValue(key);
            if (v instanceof String && v.length() > 0) { return v; }
        } catch (ex) {}
        return fallback;
    }

    private function readBoolProperty(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Boolean) { return v; }
        } catch (ex) {}
        return fallback;
    }

    private function resolveLocation(snap as NomadSnapshot, wx as Weather.CurrentConditions?) as Void {
        var loc = null;

        if (wx != null) {
            var wxLoc = wx.observationLocationPosition;
            if (wxLoc != null) { loc = wxLoc; }
        }
        if (loc == null) {
            var act = Activity.getActivityInfo();
            if (act != null) {
                var actLoc = act.currentLocation;
                if (actLoc != null) { loc = actLoc; }
            }
        }
        if (loc == null) {
            var posInfo = Position.getInfo();
            if (posInfo != null) {
                var pLoc = posInfo.position;
                if (pLoc != null) { loc = pLoc; }
            }
        }

        if (loc != null) {
            var deg = loc.toDegrees();
            var la = deg[0].toDouble();
            var lo = deg[1].toDouble();
            if (SalahCalculator.absD(la) > 0.0001d || SalahCalculator.absD(lo) > 0.0001d) {
                snap.lat = la;
                snap.lon = lo;
                snap.hasGpsFix = true;
                Storage.setValue("gpsLat", la);
                Storage.setValue("gpsLon", lo);
                return;
            }
        }

        var storedLat = Storage.getValue("gpsLat");
        var storedLon = Storage.getValue("gpsLon");
        if (storedLat instanceof Double && storedLon instanceof Double) {
            snap.lat = storedLat;
            snap.lon = storedLon;
            snap.hasGpsFix = true;
            return;
        }

        snap.lat = readDoubleProperty("DefaultLat", -6.2088d);
        snap.lon = readDoubleProperty("DefaultLon", 106.8456d);
        snap.hasGpsFix = false;
    }

    public function collect() as NomadSnapshot {
        var snap = new NomadSnapshot();
        var clock = System.getClockTime();
        var dev = System.getDeviceSettings();
        var stats = System.getSystemStats();
        var now = Time.now();
        var greg = Gregorian.info(now, Time.FORMAT_MEDIUM);
        var gregNum = Gregorian.info(now, Time.FORMAT_SHORT);

        snap.hour24 = clock.hour;
        snap.minute = clock.min;
        snap.second = clock.sec;
        snap.is24h = dev.is24Hour;
        snap.tzOffsetSec = clock.timeZoneOffset;
        snap.useMetric = (dev.distanceUnits == System.UNIT_METRIC);
        snap.useCelsius = (dev.temperatureUnits == System.UNIT_METRIC);

        var dowRaw = greg.day_of_week;
        var monRaw = greg.month;
        var dow = (dowRaw instanceof String) ? dowRaw.toUpper() : "DAY";
        var mon = (monRaw instanceof String) ? monRaw.toUpper() : "MON";
        snap.dateStr = dow + " " + greg.day.format("%d") + " " + mon;

        // Home / UTC dual clock & Jet-Lag Circadian Phase
        var localTzH = clock.timeZoneOffset.toDouble() / 3600.0d;
        var homeTzH = readNumericProperty("HomeTzOffset", 7).toDouble();
        var homeLbl = readStringProperty("HomeLabel", "JKT").toUpper();
        var nowHours = clock.hour.toDouble() + clock.min.toDouble() / 60.0d;
        var homeHours = nowHours - localTzH + homeTzH;
        snap.tzDeltaHours = Math.round(localTzH - homeTzH).toNumber();
        snap.homeBioPhase = NomadAnalytics.computeHomeBioPhase(homeHours);

        if (SalahCalculator.absD(localTzH - homeTzH) < 0.01d) {
            snap.refLabel = "UTC";
            snap.refTimeStr = SalahCalculator.formatTime(nowHours - localTzH, true);
        } else {
            snap.refLabel = homeLbl;
            snap.refTimeStr = SalahCalculator.formatTime(homeHours, true);
        }

        // System stats
        snap.batteryPct = stats.battery.toNumber();
        var battDaysRaw = (stats has :batteryInDays) ? stats.batteryInDays : null;
        if (battDaysRaw != null) {
            snap.batteryDays = Math.round(battDaysRaw).toNumber();
            if (snap.batteryDays < 1) { snap.batteryDays = 1; }
        } else {
            snap.batteryDays = (snap.batteryPct * 13) / 100;
            if (snap.batteryDays < 1) { snap.batteryDays = 1; }
        }
        snap.phoneConnected = dev.phoneConnected;
        snap.notifications = dev.notificationCount;

        // Weather, Hourly Rain Forecast & GPS
        var wx = Weather.getCurrentConditions();
        resolveLocation(snap, wx);
        if (wx != null) {
            var obsName = wx.observationLocationName;
            if (obsName != null && obsName.length() > 0) {
                var locName = obsName.toUpper();
                if (locName.length() > 12) {
                    locName = locName.substring(0, 12);
                }
                if (locName != null) {
                    snap.locationName = locName;
                }
            }
            var tC = wx.temperature;
            if (tC != null) { snap.tempC = tC.toNumber(); }
            var hiC = wx.highTemperature;
            if (hiC != null) { snap.hiTempC = hiC.toNumber(); }
            var loC = wx.lowTemperature;
            if (loC != null) { snap.loTempC = loC.toNumber(); }
            var rPct = wx.precipitationChance;
            if (rPct != null) { snap.rainPct = rPct.toNumber(); }
            var hum = wx.relativeHumidity;
            if (hum != null) { snap.humidity = hum.toNumber(); }
            var ws = wx.windSpeed;
            if (ws != null) {
                snap.windKph = Math.round(ws.toFloat() * 3.6f).toNumber();
            }
            snap.weatherCond = wx.condition;
        }
        if (snap.locationName.equals("GPS")) {
            var tzInt = Math.round(localTzH).toNumber();
            snap.locationName = (tzInt >= 0) ? ("GPS UTC+" + tzInt.format("%d")) : ("GPS UTC" + tzInt.format("%d"));
        }

        collectHourlyForecast(snap);

        // Offline GPS Salah + Solar Azimuth + Relative Qibla
        var method = readNumericProperty("SalahMethod", 0);
        var asrFactor = readNumericProperty("AsrFactor", 1);
        var monthNum = (gregNum.month instanceof Number) ? (gregNum.month as Number) : 1;
        snap.salah = SalahCalculator.compute(
            gregNum.year,
            monthNum,
            gregNum.day,
            nowHours,
            snap.lat,
            snap.lon,
            localTzH,
            method,
            asrFactor
        );

        // ActivityMonitor (Steps, Active Min, Calories, Floors)
        var am = ActivityMonitor.getInfo();
        if (am != null) {
            var stp = am.steps;
            if (stp != null) { snap.steps = stp; }
            var stpG = am.stepGoal;
            if (stpG != null && stpG > 0) { snap.stepGoal = stpG; }
            var cal = am.calories;
            if (cal != null) { snap.calories = cal; }
            if (am has :floorsClimbed) {
                var flr = am.floorsClimbed;
                if (flr != null) { snap.floors = flr; }
            }
            if (am has :floorsClimbedGoal) {
                var flrG = am.floorsClimbedGoal;
                if (flrG != null && flrG > 0) { snap.floorsGoal = flrG; }
            }
            var actWk = am.activeMinutesWeek;
            if (actWk != null) {
                snap.activeMinWeek = actWk.total;
            }
            var actGoal = am.activeMinutesWeekGoal;
            if (actGoal != null && actGoal > 0) {
                snap.activeMinGoal = actGoal;
            } else {
                snap.activeMinGoal = readNumericProperty("ActiveGoal", 150);
            }
        }

        // Live HR, Altitude & Barometer
        var actInfo = Activity.getActivityInfo();
        if (actInfo != null) {
            var curHr = actInfo.currentHeartRate;
            if (curHr != null) { snap.heartRate = curHr; }
            var curAlt = actInfo.altitude;
            if (curAlt != null) { snap.altitudeM = Math.round(curAlt).toNumber(); }
            var curPres = actInfo.meanSeaLevelPressure;
            if (curPres != null) { snap.baroHpa = Math.round(curPres / 100.0f).toNumber(); }
        }

        var profile = UserProfile.getProfile();
        if (profile != null) {
            var rhr = profile.restingHeartRate;
            if (rhr != null) { snap.restingHr = rhr; }
        }

        collectHrHistory(snap);
        collectBaroStormHistory(snap);
        collectBodyBatteryVelocity(snap);
        collectStressHistory(snap);
        collectElevationGain(snap);

        // Native FR965 Complications + SensorHistory fallbacks
        var bbVal = readComplication(Complications.COMPLICATION_TYPE_BODY_BATTERY);
        if (bbVal instanceof Number) {
            snap.bodyBattery = bbVal;
        }

        var strVal = readComplication(Complications.COMPLICATION_TYPE_STRESS);
        if (strVal instanceof Number) {
            snap.stress = strVal;
        }

        var recVal = readComplication(Complications.COMPLICATION_TYPE_RECOVERY_TIME);
        if (recVal instanceof Number) {
            snap.recoveryHours = (recVal + 30) / 60;
        }

        var spo2Val = readComplication(Complications.COMPLICATION_TYPE_PULSE_OX);
        if (spo2Val instanceof Number) {
            snap.spo2 = spo2Val;
        }

        var respVal = readComplication(Complications.COMPLICATION_TYPE_RESPIRATION_RATE);
        if (respVal instanceof Number) {
            snap.respiration = respVal;
        }

        if (snap.altitudeM == null) {
            var altVal = readComplication(Complications.COMPLICATION_TYPE_ALTITUDE);
            if (altVal instanceof Float || altVal instanceof Number) {
                snap.altitudeM = Math.round(altVal.toFloat()).toNumber();
            }
        }

        if (snap.baroHpa == null) {
            var baroVal = readComplication(Complications.COMPLICATION_TYPE_SEA_LEVEL_PRESSURE);
            if (baroVal instanceof Float || baroVal instanceof Number) {
                snap.baroHpa = Math.round(baroVal.toFloat() / 100.0f).toNumber();
            }
        }

        // Synthesize Feels-Like, UV Index, Dry-Window, BB Runway, Gym/Swim/Hike Readiness & Auto-Morph
        snap.feelsLikeC = NomadAnalytics.computeFeelsLikeC(snap.tempC, snap.humidity, snap.windKph);
        snap.uvIndex = NomadAnalytics.computeEstimatedUvIndex(snap.salah.sunElevationDeg, snap.rainPct);
        snap.dryWindowLabel = NomadAnalytics.computeDryWindowLabel(snap.hourlyRain);
        snap.bbRunwayLabel = NomadAnalytics.computeBbRunwayLabel(snap.bodyBattery, snap.bbVelocityPerHr);
        snap.readinessScore = NomadAnalytics.computeReadinessScore(snap.bodyBattery, snap.stress, snap.recoveryHours);
        var autoMorph = readBoolProperty("AutoMorph", true);
        snap.activeContext = NomadAnalytics.resolveContext(
            autoMorph,
            snap.baroState,
            snap.salah.minutesToNext,
            snap.heartRate,
            snap.altitudeM
        );

        return snap;
    }

    //! Collects next 12 hours of precipitation probability for the Salah + Rain Day-Timeline.
    private function collectHourlyForecast(snap as NomadSnapshot) as Void {
        var rain = [] as Array<Number>;
        if (Weather has :getHourlyForecast) {
            try {
                var forecasts = Weather.getHourlyForecast();
                if (forecasts != null) {
                    var count = forecasts.size();
                    if (count > 12) { count = 12; }
                    for (var i = 0; i < count; i++) {
                        var f = forecasts[i];
                        var rp = f.precipitationChance;
                        rain.add((rp != null) ? rp.toNumber() : 0);
                    }
                }
            } catch (ex) {}
        }
        snap.hourlyRain = rain;
    }

    //! Reads 6h barometric pressure history and computes 3h pressure derivative (hPa/3h) for offline storm alerts.
    private function collectBaroStormHistory(snap as NomadSnapshot) as Void {
        var pts = [] as Array<Float>;
        if (Toybox has :SensorHistory && SensorHistory has :getPressureHistory) {
            try {
                var iter = SensorHistory.getPressureHistory({
                    :period => new Time.Duration(6 * 3600),
                    :order => SensorHistory.ORDER_OLDEST_FIRST
                });
                if (iter != null) {
                    var rawVal = [] as Array<Float>;
                    var rawTs = [] as Array<Number>;
                    var sample = iter.next();
                    while (sample != null) {
                        var sd = sample.data;
                        var sw = sample.when;
                        if (sd != null && sw != null) {
                            var hpa = sd.toFloat() / 100.0f;
                            if (hpa > 800.0f && hpa < 1100.0f) {
                                rawVal.add(hpa);
                                rawTs.add(sw.value());
                            }
                        }
                        sample = iter.next();
                    }

                    var n = rawVal.size();
                    if (n >= 2) {
                        var newest = rawVal[n - 1];
                        var newestTs = rawTs[n - 1];
                        if (snap.baroHpa == null) {
                            snap.baroHpa = Math.round(newest).toNumber();
                        }

                        // Find sample closest to 3 hours ago
                        var targetTs = newestTs - (3 * 3600);
                        var refIdx = 0;
                        var bestDiff = 999999;
                        for (var i = 0; i < n - 1; i++) {
                            var diff = rawTs[i] - targetTs;
                            if (diff < 0) { diff = -diff; }
                            if (diff < bestDiff) {
                                bestDiff = diff;
                                refIdx = i;
                            }
                        }
                        var dtHours = (newestTs - rawTs[refIdx]).toFloat() / 3600.0f;
                        if (dtHours >= 0.5f) {
                            snap.baroDelta3h = ((newest - rawVal[refIdx]) / dtHours) * 3.0f;
                            snap.baroState = NomadAnalytics.classifyBaroDelta(snap.baroDelta3h);
                        }

                        // Downsample to 12 points for 6h sparkline
                        var target = 12;
                        if (n <= target) {
                            pts = rawVal;
                        } else {
                            for (var j = 0; j < target; j++) {
                                var idx = (j * (n - 1)) / (target - 1);
                                pts.add(rawVal[idx]);
                            }
                        }
                    }
                }
            } catch (ex) {}
        }
        snap.baroHistory = pts;
    }

    //! Computes Body Battery drain/charge velocity (points per hour) over the last 2 hours.
    private function collectBodyBatteryVelocity(snap as NomadSnapshot) as Void {
        if (Toybox has :SensorHistory && SensorHistory has :getBodyBatteryHistory) {
            try {
                var iter = SensorHistory.getBodyBatteryHistory({
                    :period => new Time.Duration(2 * 3600),
                    :order => SensorHistory.ORDER_OLDEST_FIRST
                });
                if (iter != null) {
                    var firstVal = null;
                    var firstTs = 0;
                    var lastVal = null;
                    var lastTs = 0;
                    var sample = iter.next();
                    while (sample != null) {
                        var sd = sample.data;
                        var sw = sample.when;
                        if (sd != null && sw != null) {
                            if (firstVal == null) {
                                firstVal = sd.toFloat();
                                firstTs = sw.value();
                            }
                            lastVal = sd.toFloat();
                            lastTs = sw.value();
                        }
                        sample = iter.next();
                    }
                    if (lastVal != null) {
                        if (snap.bodyBattery == null) {
                            snap.bodyBattery = Math.round(lastVal).toNumber();
                        }
                        if (firstVal != null && lastTs > firstTs + 900) {
                            var dtH = (lastTs - firstTs).toFloat() / 3600.0f;
                            snap.bbVelocityPerHr = (lastVal - firstVal) / dtH;
                        }
                    }
                }
            } catch (ex) {}
        }
    }

    private function collectHrHistory(snap as NomadSnapshot) as Void {
        var pts = [] as Array<Number>;
        var minV = 220;
        var maxV = 40;

        if (Toybox has :SensorHistory && SensorHistory has :getHeartRateHistory) {
            var iter = SensorHistory.getHeartRateHistory({
                :period => new Time.Duration(4 * 3600),
                :order => SensorHistory.ORDER_OLDEST_FIRST
            });
            if (iter != null) {
                var raw = [] as Array<Number>;
                var sample = iter.next();
                while (sample != null) {
                    var sd = sample.data;
                    if (sd != null) {
                        var hr = sd.toNumber();
                        if (hr >= 35 && hr <= 220) {
                            raw.add(hr);
                            if (hr < minV) { minV = hr; }
                            if (hr > maxV) { maxV = hr; }
                        }
                    }
                    sample = iter.next();
                }

                var n = raw.size();
                if (n > 0) {
                    if (snap.heartRate == null) {
                        snap.heartRate = raw[n - 1];
                    }
                    var target = 28;
                    if (n <= target) {
                        pts = raw;
                    } else {
                        for (var i = 0; i < target; i++) {
                            var idx = (i * (n - 1)) / (target - 1);
                            pts.add(raw[idx]);
                        }
                    }
                }
            }
        }

        snap.hrHistory = pts;
        if (pts.size() > 0) {
            snap.hrMin = minV;
            snap.hrMax = (maxV > minV + 5) ? maxV : (minV + 10);
        }
    }

    //! Collects 4h Stress History (16 bars) plus average stress & fallback live stress value.
    private function collectStressHistory(snap as NomadSnapshot) as Void {
        var pts = [] as Array<Number>;
        if (Toybox has :SensorHistory && SensorHistory has :getStressHistory) {
            try {
                var iter = SensorHistory.getStressHistory({
                    :period => new Time.Duration(4 * 3600),
                    :order => SensorHistory.ORDER_OLDEST_FIRST
                });
                if (iter != null) {
                    var raw = [] as Array<Number>;
                    var sum = 0;
                    var sample = iter.next();
                    while (sample != null) {
                        var sd = sample.data;
                        if (sd != null) {
                            var v = sd.toNumber();
                            if (v >= 0 && v <= 100) {
                                raw.add(v);
                                sum += v;
                            }
                        }
                        sample = iter.next();
                    }
                    var n = raw.size();
                    if (n > 0) {
                        snap.stressAvg = Math.round(sum.toFloat() / n.toFloat()).toNumber();
                        if (snap.stress == null) {
                            snap.stress = raw[n - 1];
                        }
                        var target = 16;
                        if (n <= target) {
                            pts = raw;
                        } else {
                            for (var i = 0; i < target; i++) {
                                var idx = (i * (n - 1)) / (target - 1);
                                pts.add(raw[idx]);
                            }
                        }
                    }
                }
            } catch (ex) {}
        }
        snap.stressHistory = pts;
    }

    //! Accumulates 3-hour barometric elevation gain (meters) using a 2m deadband to reject noise.
    private function collectElevationGain(snap as NomadSnapshot) as Void {
        if (Toybox has :SensorHistory && SensorHistory has :getElevationHistory) {
            try {
                var iter = SensorHistory.getElevationHistory({
                    :period => new Time.Duration(3 * 3600),
                    :order => SensorHistory.ORDER_OLDEST_FIRST
                });
                if (iter != null) {
                    var lastAlt = null;
                    var gain = 0.0f;
                    var sample = iter.next();
                    while (sample != null) {
                        var sd = sample.data;
                        if (sd != null) {
                            var cur = sd.toFloat();
                            if (lastAlt == null) {
                                lastAlt = cur;
                            } else {
                                var delta = cur - lastAlt;
                                if (delta >= 2.0f) {
                                    gain += delta;
                                    lastAlt = cur;
                                } else if (delta <= -2.0f) {
                                    lastAlt = cur;
                                }
                            }
                        }
                        sample = iter.next();
                    }
                    snap.elevGain3hM = Math.round(gain).toNumber();
                    if (snap.altitudeM == null && lastAlt != null) {
                        snap.altitudeM = Math.round(lastAlt).toNumber();
                    }
                }
            } catch (ex) {}
        }
    }
}
