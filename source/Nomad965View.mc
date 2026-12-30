import Toybox.Application.Properties;
import Toybox.Application.Storage;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.WatchUi;

//! Main 454x454 AMOLED WatchFace view for Nomad 965 (Forerunner 965).
class Nomad965View extends WatchUi.WatchFace {
    private var _provider as NomadDataProvider;
    private var _isSleeping as Boolean = false;
    private var _deckIdx as Number = 0; // 0=Gym/Body, 1=All 5 Salah, 2=Hike/Env

    // Theme & user settings
    private var _accentColor as Number = 0x00E676;
    private var _secondaryColor as Number = 0x38BDF8;
    private var _dimAccentColor as Number = 0x0B5E35;
    private var _barStyle as Number = 1; // 0=Segmented, 1=Smooth
    private var _edgeNw as Number = 0;
    private var _edgeNe as Number = 1;
    private var _edgeSw as Number = 2;
    private var _edgeSe as Number = 3;

    // Scalable VectorFonts (FR965 API 5.x) with safe fallbacks
    private var _fontTime as Graphics.FontType = Graphics.FONT_NUMBER_THAI_HOT;
    private var _fontAodTime as Graphics.FontType = Graphics.FONT_NUMBER_HOT;
    private var _fontRim as Graphics.VectorFont? = null;
    private var _fontMed as Graphics.FontType = Graphics.FONT_SMALL;
    private var _fontSmall as Graphics.FontType = Graphics.FONT_XTINY;
    private var _fontMicro as Graphics.FontType = Graphics.FONT_XTINY;

    public function initialize() {
        WatchFace.initialize();
        _provider = new NomadDataProvider();

        var savedDeck = Storage.getValue("deckIdx");
        if (savedDeck instanceof Number && savedDeck >= 0 && savedDeck <= 2) {
            _deckIdx = savedDeck;
        }
        reloadSettings();
        initFonts();
    }

    private function initFonts() as Void {
        if (Graphics has :getVectorFont) {
            var boldFaces = ["RobotoCondensedBold", "BionicBold", "RobotoRegular"] as Array<String>;
            var regFaces = ["RobotoCondensedRegular", "RobotoRegular", "BionicRegular"] as Array<String>;

            var fTime = Graphics.getVectorFont({ :face => boldFaces, :size => 104 });
            if (fTime != null) { _fontTime = fTime; }

            var fAod = Graphics.getVectorFont({ :face => regFaces, :size => 96 });
            if (fAod != null) { _fontAodTime = fAod; }

            _fontRim = Graphics.getVectorFont({ :face => boldFaces, :size => 17 });

            var fMed = Graphics.getVectorFont({ :face => boldFaces, :size => 25 });
            if (fMed != null) { _fontMed = fMed; }

            var fSmall = Graphics.getVectorFont({ :face => boldFaces, :size => 19 });
            if (fSmall != null) { _fontSmall = fSmall; }

            var fMicro = Graphics.getVectorFont({ :face => regFaces, :size => 15 });
            if (fMicro != null) { _fontMicro = fMicro; }
        }
    }

    private function readPropNum(key as String, fallback as Number) as Number {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Number) { return v; }
        } catch (ex) {}
        return fallback;
    }

    public function reloadSettings() as Void {
        var themeId = readPropNum("ThemeId", 0);
        if (themeId == 1) {
            _accentColor = 0xD4FF00;
            _secondaryColor = 0x00D9FF;
            _dimAccentColor = 0x5A6E08;
        } else if (themeId == 2) {
            _accentColor = 0x00E5FF;
            _secondaryColor = 0x52FF9A;
            _dimAccentColor = 0x085A66;
        } else if (themeId == 3) {
            _accentColor = 0xFBBF24;
            _secondaryColor = 0x38BDF8;
            _dimAccentColor = 0x6B500D;
        } else if (themeId == 4) {
            _accentColor = 0xFF6B1A;
            _secondaryColor = 0x00D9FF;
            _dimAccentColor = 0x6E2D0B;
        } else if (themeId == 5) {
            _accentColor = 0xE2E8F0;
            _secondaryColor = 0x60A5FA;
            _dimAccentColor = 0x475569;
        } else {
            _accentColor = 0x00E676;
            _secondaryColor = 0x38BDF8;
            _dimAccentColor = 0x0B5E35;
        }

        _barStyle = readPropNum("BarStyle", 1);
        _edgeNw = readPropNum("EdgeNw", 0);
        _edgeNe = readPropNum("EdgeNe", 1);
        _edgeSw = readPropNum("EdgeSw", 2);
        _edgeSe = readPropNum("EdgeSe", 3);
        _provider.invalidateSalahCache();
    }

    public function cycleDeck() as Void {
        _deckIdx = (_deckIdx + 1) % 3;
        Storage.setValue("deckIdx", _deckIdx);
        WatchUi.requestUpdate();
    }

    public function onEnterSleep() as Void {
        _isSleeping = true;
        WatchUi.requestUpdate();
    }

    public function onExitSleep() as Void {
        _isSleeping = false;
        WatchUi.requestUpdate();
    }

    public function onUpdate(dc as Dc) as Void {
        if (dc has :setAntiAlias) {
            dc.setAntiAlias(true);
        }

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var snap = _provider.collect();
        if (_isSleeping) {
            drawAod(dc, snap);
        } else {
            drawActive(dc, snap);
        }
    }

    // =========================================================================
    // BURN-IN SAFE AMOLED AOD MODE (<10% LIT PIXELS + PER-MINUTE ORBITAL SHIFT)
    // =========================================================================
    private function drawAod(dc as Dc, snap as NomadSnapshot) as Void {
        var cx = dc.getWidth() / 2;

        var step = snap.minute % 12;
        var rad = (10 + (step % 3) * 4).toDouble();
        var ang = (step * 47).toDouble() * Math.PI / 180.0d;
        var ox = Math.round(Math.cos(ang) * rad).toNumber();
        var oy = Math.round(Math.sin(ang) * rad).toNumber();

        var hDisp = snap.hour24;
        if (!snap.is24h) {
            hDisp = hDisp % 12;
            if (hDisp == 0) { hDisp = 12; }
        }
        var hhStr = snap.is24h ? hDisp.format("%02d") : hDisp.format("%d");
        var mmStr = snap.minute.format("%02d");

        dc.setColor(0x64748B, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + ox, 156 + oy, _fontAodTime, hhStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(_dimAccentColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + ox, 256 + oy, _fontAodTime, mmStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        var footer = snap.salah.nextShort + " " + SalahCalculator.formatTime(snap.salah.nextTime, snap.is24h)
            + " · " + snap.batteryPct.format("%d") + "%";
        dc.setColor(0x52525B, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + ox, 336 + oy, _fontMicro, footer, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // =========================================================================
    // ACTIVE 454x454 NOMAD 965 SPLIT HUD
    // =========================================================================
    private function drawActive(dc as Dc, snap as NomadSnapshot) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;

        drawCompassTicks(dc, cx, cy);
        drawQuadrant(dc, cx, cy, 0, _edgeNw, snap);
        drawQuadrant(dc, cx, cy, 1, _edgeNe, snap);
        drawQuadrant(dc, cx, cy, 2, _edgeSw, snap);
        drawQuadrant(dc, cx, cy, 3, _edgeSe, snap);

        drawTopHeader(dc, cx, snap);
        drawLeftClock(dc, snap);

        dc.setColor(0x1E2736, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(236, 96, 2, 200);
        dc.setColor(_accentColor, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(235, 174, 3, 24);

        drawSalahBlock(dc, snap);
        drawWeatherBlock(dc, snap);
        drawHrBlock(dc, snap);
        drawRecoverySpo2Row(dc, snap);
        drawBottomDeck(dc, cx, snap);
    }

    private function drawCompassTicks(dc as Dc, cx as Number, cy as Number) as Void {
        dc.setColor(0x273040, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(cx, cy - 219, cx, cy - 210);
        dc.drawLine(cx + 210, cy, cx + 219, cy);
        dc.drawLine(cx, cy + 210, cx, cy + 219);
        dc.drawLine(cx - 219, cy, cx - 210, cy);
    }

    private function drawQuadrant(dc as Dc, cx as Number, cy as Number, quad as Number, metricId as Number, snap as NomadSnapshot) as Void {
        var pct = 0.0f;
        var col = _accentColor;
        var label = "";

        if (metricId == 0) {
            var bb = snap.bodyBattery;
            if (bb != null) {
                pct = bb.toFloat() / 100.0f;
                label = "BODY BAT " + bb.format("%d");
            } else {
                label = "BODY BAT --";
            }
            col = _secondaryColor;
        } else if (metricId == 1) {
            pct = snap.batteryPct.toFloat() / 100.0f;
            col = getBatteryColor(snap.batteryPct);
            label = "BAT " + snap.batteryPct.format("%d") + "% · " + snap.batteryDays.format("%d") + "D";
        } else if (metricId == 2) {
            pct = (snap.activeMinGoal > 0) ? (snap.activeMinWeek.toFloat() / snap.activeMinGoal.toFloat()) : 0.0f;
            col = 0xA78BFA;
            label = "ACTIVE " + snap.activeMinWeek.format("%d") + "/" + snap.activeMinGoal.format("%d") + "M";
        } else if (metricId == 3) {
            pct = (snap.stepGoal > 0) ? (snap.steps.toFloat() / snap.stepGoal.toFloat()) : 0.0f;
            col = _accentColor;
            if (snap.steps >= 1000) {
                label = "STEPS " + (snap.steps.toFloat() / 1000.0f).format("%.1f") + "K";
            } else {
                label = "STEPS " + snap.steps.format("%d");
            }
        } else if (metricId == 4) {
            var st = snap.stress;
            if (st != null) {
                pct = st.toFloat() / 100.0f;
                col = getStressColor(st);
                label = "STRESS " + st.format("%d");
            } else {
                col = 0x38BDF8;
                label = "STRESS --";
            }
        } else if (metricId == 5) {
            var ox = snap.spo2;
            if (ox != null) {
                pct = (ox > 80) ? ((ox - 80).toFloat() / 20.0f) : 0.0f;
                label = "SPO2 " + ox.format("%d") + "%";
            } else {
                label = "SPO2 --";
            }
            col = 0x38BDF8;
        } else if (metricId == 6) {
            pct = snap.calories.toFloat() / 2600.0f;
            col = 0xFB923C;
            label = "KCAL " + snap.calories.format("%d");
        } else {
            pct = (snap.floorsGoal > 0) ? (snap.floors.toFloat() / snap.floorsGoal.toFloat()) : 0.0f;
            col = 0x2DD4BF;
            label = "FLOORS " + snap.floors.format("%d");
        }

        if (pct < 0.0f) { pct = 0.0f; }
        if (pct > 1.0f) { pct = 1.0f; }

        var startDeg = 168;
        var endDeg = 108;
        var arcDir = Graphics.ARC_CLOCKWISE;
        var textAngle = 138;
        var textDir = Graphics.RADIAL_TEXT_DIRECTION_CLOCKWISE;

        if (quad == 1) {
            startDeg = 12;
            endDeg = 72;
            arcDir = Graphics.ARC_COUNTER_CLOCKWISE;
            textAngle = 42;
            textDir = Graphics.RADIAL_TEXT_DIRECTION_CLOCKWISE;
        } else if (quad == 2) {
            startDeg = 192;
            endDeg = 252;
            arcDir = Graphics.ARC_COUNTER_CLOCKWISE;
            textAngle = 222;
            textDir = Graphics.RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE;
        } else if (quad == 3) {
            startDeg = 348;
            endDeg = 288;
            arcDir = Graphics.ARC_CLOCKWISE;
            textAngle = 318;
            textDir = Graphics.RADIAL_TEXT_DIRECTION_COUNTER_CLOCKWISE;
        }

        drawEdgeBar(dc, cx, cy, 214, startDeg, endDeg, arcDir, 8, pct, col);

        dc.setColor(col, Graphics.COLOR_TRANSPARENT);
        var fontRim = _fontRim;
        if (fontRim != null && dc has :drawRadialText) {
            dc.drawRadialText(
                cx,
                cy,
                fontRim,
                label,
                Graphics.TEXT_JUSTIFY_CENTER,
                textAngle,
                196,
                textDir
            );
        }
    }

    private function drawEdgeBar(
        dc as Dc,
        cx as Number,
        cy as Number,
        r as Number,
        startDeg as Number,
        endDeg as Number,
        dir as Graphics.ArcDirection,
        penW as Number,
        pct as Float,
        col as Number
    ) as Void {
        var trackColor = 0x161C26;
        dc.setPenWidth(penW);

        var stepSign = (dir == Graphics.ARC_COUNTER_CLOCKWISE) ? 1.0f : -1.0f;
        var span = (endDeg - startDeg).toFloat();
        if (span < 0.0f) { span = -span; }

        if (_barStyle == 1) {
            dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, r, dir, startDeg, endDeg);

            if (pct > 0.02f) {
                var fillEnd = Math.round(startDeg.toFloat() + stepSign * span * pct).toNumber();
                if (fillEnd != startDeg) {
                    dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                    dc.drawArc(cx, cy, r, dir, startDeg, fillEnd);
                    // Rounded tip cap + crisp white progress dot (Connect IQ 0 deg = 3 o'clock, CCW)
                    var endRad = fillEnd.toDouble() * Math.PI / 180.0d;
                    var tipX = cx + Math.round(Math.cos(endRad) * r.toDouble()).toNumber();
                    var tipY = cy - Math.round(Math.sin(endRad) * r.toDouble()).toNumber();
                    dc.fillCircle(tipX, tipY, penW / 2);
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(tipX, tipY, 2);
                }
            }
            return;
        }

        var segs = 10;
        var gap = 2.0f;
        var segSpan = (span - (segs - 1).toFloat() * gap) / segs.toFloat();

        for (var i = 0; i < segs; i++) {
            var s0 = startDeg.toFloat() + stepSign * i.toFloat() * (segSpan + gap);
            var s1 = s0 + stepSign * segSpan;
            var d0 = Math.round(s0).toNumber();
            var d1 = Math.round(s1).toNumber();
            if (d0 == d1) { continue; }

            var segHi = (i + 1).toFloat() / segs.toFloat();
            var segLo = i.toFloat() / segs.toFloat();

            if (pct >= segHi) {
                dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(cx, cy, r, dir, d0, d1);
            } else if (pct > segLo) {
                dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(cx, cy, r, dir, d0, d1);
                var frac = (pct - segLo) / (segHi - segLo);
                var dPart = Math.round(s0 + stepSign * segSpan * frac).toNumber();
                if (dPart != d0) {
                    dc.setColor(col, Graphics.COLOR_TRANSPARENT);
                    dc.drawArc(cx, cy, r, dir, d0, dPart);
                }
            } else {
                dc.setColor(trackColor, Graphics.COLOR_TRANSPARENT);
                dc.drawArc(cx, cy, r, dir, d0, d1);
            }
        }
    }

    private function drawTopHeader(dc as Dc, cx as Number, snap as NomadSnapshot) as Void {
        var btCol = snap.phoneConnected ? 0x38BDF8 : 0x475569;
        var hasNotif = snap.notifications > 0;
        var startX = hasNotif ? (cx - 24) : cx;

        dc.setColor(btCol, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(startX, 35, 4);

        if (hasNotif) {
            dc.setColor(_accentColor, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(startX + 20, 35, 4);
            dc.setColor(0xE2E8F0, Graphics.COLOR_TRANSPARENT);
            dc.drawText(startX + 30, 35, _fontMicro, snap.notifications.format("%d"), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        dc.setColor(0xF1F5F9, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 57, _fontSmall, snap.dateStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x94A3B8, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 77, _fontMicro, snap.locationName, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawLeftClock(dc as Dc, snap as NomadSnapshot) as Void {
        var hDisp = snap.hour24;
        var ampm = "";
        if (!snap.is24h) {
            ampm = (hDisp >= 12) ? "PM" : "AM";
            hDisp = hDisp % 12;
            if (hDisp == 0) { hDisp = 12; }
        }
        var hhStr = snap.is24h ? hDisp.format("%02d") : hDisp.format("%d");
        var mmStr = snap.minute.format("%02d");
        var ssStr = snap.second.format("%02d");

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(144, 141, _fontTime, hhStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(_accentColor, Graphics.COLOR_TRANSPARENT);
        dc.drawText(144, 229, _fontTime, mmStr, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x94A3B8, Graphics.COLOR_TRANSPARENT);
        dc.drawText(205, 185, _fontSmall, ssStr, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        if (!snap.is24h) {
            dc.drawText(205, 165, _fontMicro, ampm, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        var leftMeta = snap.refLabel + " " + snap.refTimeStr + " · Q" + snap.salah.qiblaDeg.format("%d") + "°";
        dc.setColor(0xFBBF24, Graphics.COLOR_TRANSPARENT);
        dc.drawText(148, 286, _fontMicro, leftMeta, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawSalahBlock(dc as Dc, snap as NomadSnapshot) as Void {
        var s = snap.salah;

        dc.setColor(0xFBBF24, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(256, 108, 6);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(259, 106, 5);

        dc.setColor(0xFBBF24, Graphics.COLOR_TRANSPARENT);
        dc.drawText(267, 108, _fontSmall, s.nextName, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(368, 108, _fontSmall, SalahCalculator.formatTime(s.nextTime, snap.is24h), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x94A3B8, Graphics.COLOR_TRANSPARENT);
        dc.drawText(250, 128, _fontMicro, "IN " + s.countdownStr, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(0x64748B, Graphics.COLOR_TRANSPARENT);
        dc.drawText(368, 128, _fontMicro, s.qiblaDir, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x1B2331, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(250, 139, 118, 4, 2);
        var fillW = Math.round(s.intervalProgress * 118.0f).toNumber();
        if (fillW < 4) { fillW = 4; }
        dc.setColor(0xFBBF24, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(250, 139, fillW, 4, 2);
    }

    private function formatTemp(c as Number?, useCelsius as Boolean) as String {
        if (c == null) { return "--"; }
        var v = useCelsius ? c : Math.round((c.toFloat() * 9.0f) / 5.0f + 32.0f).toNumber();
        return v.format("%d") + "°";
    }

    private function drawWeatherBlock(dc as Dc, snap as NomadSnapshot) as Void {
        if (snap.salah.isDaylight) {
            dc.setColor(0xFACC15, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(256, 162, 5);
            dc.setColor(0xE2E8F0, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(262, 167, 5);
            dc.fillCircle(256, 168, 4);
        } else {
            dc.setColor(0x93C5FD, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(257, 166, 6);
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(260, 164, 5);
        }

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(273, 166, _fontMed, formatTemp(snap.tempC, snap.useCelsius), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        var hiLo = formatTemp(snap.hiTempC, snap.useCelsius) + "/" + formatTemp(snap.loTempC, snap.useCelsius);
        dc.setColor(0x8A94A6, Graphics.COLOR_TRANSPARENT);
        dc.drawText(368, 166, _fontMicro, hiLo, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        var rainPct = snap.rainPct;
        var windKph = snap.windKph;
        var humidity = snap.humidity;
        var rStr = (rainPct != null) ? ("R" + rainPct.format("%d") + "%") : "R--";
        var wStr = "W--";
        if (windKph != null) {
            var wVal = snap.useMetric ? windKph : Math.round(windKph.toFloat() * 0.621371f).toNumber();
            wStr = "W" + wVal.format("%d") + (snap.useMetric ? "k" : "m");
        }
        var hStr = (humidity != null) ? ("H" + humidity.format("%d") + "%") : "H--";

        dc.setColor(0x94A3B8, Graphics.COLOR_TRANSPARENT);
        dc.drawText(250, 187, _fontMicro, rStr + " " + wStr + " " + hStr, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(0x1B2331, Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(250, 198, 118, 4, 2);
        if (snap.salah.isDaylight) {
            var sunW = Math.round(snap.salah.daylightPct * 118.0f).toNumber();
            if (sunW > 2) {
                dc.setColor(0x38BDF8, Graphics.COLOR_TRANSPARENT);
                dc.fillRoundedRectangle(250, 198, sunW, 4, 2);
            }
            dc.setColor(0xFEF08A, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(250 + sunW, 200, 3);
        }
    }

    private function drawHrBlock(dc as Dc, snap as NomadSnapshot) as Void {
        var curHr = snap.heartRate;
        var hrVal = (curHr != null) ? curHr : 0;
        var hrCol = getHrColor(hrVal);

        dc.setColor(hrCol, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(254, 224, 4);
        dc.fillCircle(260, 224, 4);
        dc.fillPolygon([[250, 225], [264, 225], [257, 233]] as Array<Graphics.Point2D>);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var hrStr = (curHr != null) ? curHr.format("%d") : "--";
        dc.drawText(270, 226, _fontMed, hrStr, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);

        var rhr = snap.restingHr;
        var rhrStr = (rhr != null) ? ("R" + rhr.format("%d")) : "R--";
        var pkStr = (snap.hrHistory.size() > 0) ? (" ^" + snap.hrMax.format("%d")) : "";
        dc.setColor(0x7C889E, Graphics.COLOR_TRANSPARENT);
        dc.drawText(368, 227, _fontMicro, rhrStr + pkStr, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        var pts = snap.hrHistory;
        var n = pts.size();
        if (n >= 2) {
            var gx = 250.0f;
            var gw = 116.0f;
            var gyTop = 242.0f;
            var gh = 24.0f;
            var minV = snap.hrMin.toFloat();
            var span = (snap.hrMax - snap.hrMin).toFloat();
            if (span < 10.0f) { span = 10.0f; }

            dc.setPenWidth(2);
            dc.setColor(0xEF4444, Graphics.COLOR_TRANSPARENT);
            for (var i = 0; i < n - 1; i++) {
                var x1 = Math.round(gx + (i.toFloat() / (n - 1).toFloat()) * gw).toNumber();
                var y1 = Math.round(gyTop + gh - ((pts[i].toFloat() - minV) / span) * gh).toNumber();
                var x2 = Math.round(gx + ((i + 1).toFloat() / (n - 1).toFloat()) * gw).toNumber();
                var y2 = Math.round(gyTop + gh - ((pts[i + 1].toFloat() - minV) / span) * gh).toNumber();
                dc.drawLine(x1, y1, x2, y2);
            }
            var lastY = Math.round(gyTop + gh - ((pts[n - 1].toFloat() - minV) / span) * gh).toNumber();
            dc.setColor(hrCol, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(366, lastY, 3);
        } else {
            dc.setPenWidth(1);
            dc.setColor(0x1E2736, Graphics.COLOR_TRANSPARENT);
            dc.drawLine(250, 255, 366, 255);
        }
    }

    private function drawRecoverySpo2Row(dc as Dc, snap as NomadSnapshot) as Void {
        var rec = snap.recoveryHours;
        var ox = snap.spo2;
        var recStr = (rec != null) ? ("REC " + rec.format("%d") + "h") : "REC --";
        var o2Str = (ox != null) ? ("O2 " + ox.format("%d") + "%") : "O2 --";

        dc.setColor(0x38BDF8, Graphics.COLOR_TRANSPARENT);
        dc.drawText(250, 286, _fontMicro, recStr, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(0x2DD4BF, Graphics.COLOR_TRANSPARENT);
        dc.drawText(368, 286, _fontMicro, o2Str, Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function drawBottomDeck(dc as Dc, cx as Number, snap as NomadSnapshot) as Void {
        dc.setColor(0x1A2230, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(96, 306, 262, 1);

        var altM = snap.altitudeM;
        var altStr = "--";
        if (altM != null) {
            var av = snap.useMetric ? altM : Math.round(altM.toFloat() * 3.28084f).toNumber();
            altStr = av.format("%d") + (snap.useMetric ? "m" : "ft");
        }
        var baro = snap.baroHpa;
        var baroStr = (baro != null) ? baro.format("%d") : "--";

        if (_deckIdx == 1) {
            var s = snap.salah;
            var labels = ["FJR", "DHR", "ASR", "MGB", "ISH"] as Array<String>;
            var times = [s.fajr, s.dhuhr, s.asr, s.maghrib, s.isha] as Array<Double>;
            var startX = 111;
            var stepX = 58;
            for (var i = 0; i < 5; i++) {
                var px = startX + i * stepX;
                var isNext = (i == s.nextIndex);
                dc.setColor(isNext ? 0xFBBF24 : 0x7C889E, Graphics.COLOR_TRANSPARENT);
                dc.drawText(px, 323, _fontMicro, labels[i], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                dc.setColor(isNext ? Graphics.COLOR_WHITE : 0xCBD5E1, Graphics.COLOR_TRANSPARENT);
                dc.drawText(px, 345, _fontMicro, SalahCalculator.formatTime(times[i], snap.is24h), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                if (isNext) {
                    dc.setColor(0xFBBF24, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(px - 14, 357, 28, 2);
                }
            }
        } else {
            var xs = [136, 227, 318] as Array<Number>;
            var colLabels as Array<String>;
            var colVals as Array<String>;
            var colColors as Array<Number>;

            if (_deckIdx == 0) {
                var st = snap.stress;
                var stVal = (st != null) ? st : 0;
                colLabels = ["STRESS", "KCAL", "FLOORS"] as Array<String>;
                colVals = [
                    (st != null) ? st.format("%d") : "--",
                    snap.calories.format("%d"),
                    snap.floors.format("%d")
                ] as Array<String>;
                colColors = [getStressColor(stVal), 0xFB923C, 0x2DD4BF] as Array<Number>;
            } else {
                var resp = snap.respiration;
                var respStr = (resp != null) ? (resp.format("%d") + "br") : "--";
                colLabels = ["ALTITUDE", "BARO hPa", "RESP"] as Array<String>;
                colVals = [altStr, baroStr, respStr] as Array<String>;
                colColors = [0xCBD5E1, 0x60A5FA, 0xA78BFA] as Array<Number>;
            }

            for (var i = 0; i < 3; i++) {
                dc.setColor(colColors[i], Graphics.COLOR_TRANSPARENT);
                dc.drawText(xs[i], 323, _fontMicro, colLabels[i], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                dc.setColor(0xF8FAFC, Graphics.COLOR_TRANSPARENT);
                dc.drawText(xs[i], 346, _fontMed, colVals[i], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
                if (i < 2) {
                    var mx = (xs[i] + xs[i + 1]) / 2;
                    dc.setColor(0x19212E, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(mx, 318, 1, 36);
                }
            }
        }

        var srqStr = SalahCalculator.formatTime(snap.salah.shuruq, snap.is24h);
        var mgbStr = SalahCalculator.formatTime(snap.salah.maghrib, snap.is24h);
        var footer = "ALT " + altStr + " · " + baroStr + "hPa · " + srqStr + "/" + mgbStr;
        dc.setColor(0x8A94A6, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, 376, _fontMicro, footer, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        for (var d = 0; d < 3; d++) {
            var isCur = (d == _deckIdx);
            dc.setColor(isCur ? _accentColor : 0x2E3748, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx + (d - 1) * 12, 398, isCur ? 3 : 2);
        }
    }

    private function getHrColor(hr as Number) as Number {
        if (hr < 70) { return 0x38BDF8; }
        if (hr < 115) { return 0x22C55E; }
        if (hr < 145) { return 0xEAB308; }
        if (hr < 168) { return 0xF97316; }
        return 0xEF4444;
    }

    private function getStressColor(s as Number) as Number {
        if (s <= 25) { return 0x38BDF8; }
        if (s <= 50) { return 0xFBBF24; }
        if (s <= 75) { return 0xF97316; }
        return 0xEF4444;
    }

    private function getBatteryColor(pct as Number) as Number {
        if (pct <= 15) { return 0xEF4444; }
        if (pct <= 25) { return 0xF59E0B; }
        return 0x22C55E;
    }
}
