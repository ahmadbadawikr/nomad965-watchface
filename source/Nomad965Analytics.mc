import Toybox.Lang;
import Toybox.Math;

//! Pure sensor-fusion analytics for Nomad 965 v2:
//! - Offline Barometric Storm Predictor (3-hour pressure derivative)
//! - Gym / Swim / Hike Readiness Synthesis & Body Battery Velocity
//! - Traveler Home Circadian Jet-Lag Phase
//! - Contextual Auto-Morph HUD Resolver
module NomadAnalytics {
    // Barometer trend states
    const BARO_STEADY as Number = 0;
    const BARO_RISING as Number = 1;
    const BARO_FALLING as Number = 2;
    const BARO_STORM as Number = 3;

    // Contextual Auto-Morph states (priority order)
    const CTX_NORMAL as Number = 0;
    const CTX_STORM as Number = 1;
    const CTX_PRE_SALAH as Number = 2;
    const CTX_WORKOUT as Number = 3;
    const CTX_HIKE as Number = 4;

    //! Classify 3-hour barometric pressure delta (hPa/3h)
    //! Drop >= 3.0 hPa in 3h signals an incoming storm front / squall.
    function classifyBaroDelta(delta3h as Float) as Number {
        if (delta3h <= -3.0f) { return BARO_STORM; }
        if (delta3h <= -1.2f) { return BARO_FALLING; }
        if (delta3h >= 1.2f)  { return BARO_RISING; }
        return BARO_STEADY;
    }

    function baroStateLabel(state as Number) as String {
        if (state == BARO_STORM)   { return "STORM"; }
        if (state == BARO_FALLING) { return "FALL"; }
        if (state == BARO_RISING)  { return "RISE"; }
        return "STDY";
    }

    function baroStateColor(state as Number) as Number {
        if (state == BARO_STORM)   { return 0xEF4444; }
        if (state == BARO_FALLING) { return 0xF59E0B; }
        if (state == BARO_RISING)  { return 0x38BDF8; }
        return 0x22C55E;
    }

    //! Synthesize 0..100 Workout Readiness score for gym, hiking, and swimming.
    function computeReadinessScore(bb as Number?, stress as Number?, recHours as Number?) as Number {
        var bbV = (bb != null) ? bb : 65;
        var stV = (stress != null) ? stress : 30;
        var rcV = (recHours != null) ? recHours : 12;

        var invStress = 100 - stV;
        if (invStress < 0) { invStress = 0; }
        var invRec = 100 - (rcV * 2);
        if (invRec < 0) { invRec = 0; }

        var raw = (bbV.toFloat() * 0.50f) + (invStress.toFloat() * 0.25f) + (invRec.toFloat() * 0.25f);
        var score = Math.round(raw).toNumber();
        if (score < 0) { return 0; }
        if (score > 100) { return 100; }
        return score;
    }

    function readinessLabel(score as Number) as String {
        if (score >= 70) { return "PUSH HARD"; }
        if (score >= 45) { return "MODERATE"; }
        return "RECOVER";
    }

    function readinessColor(score as Number) as Number {
        if (score >= 70) { return 0x00E676; }
        if (score >= 45) { return 0xFBBF24; }
        return 0xEF4444;
    }

    //! Traveler home-timezone circadian window (helps manage jet-lag recovery)
    function computeHomeBioPhase(homeHour as Double) as String {
        var h = SalahCalculator.fixHour(homeHour);
        if (h >= 23.0d || h < 6.0d) { return "SLEEP"; }
        if (h < 9.0d)               { return "WAKE"; }
        if (h >= 20.0d)             { return "WIND-DN"; }
        return "PEAK";
    }

    function hrZoneLabel(hr as Number) as String {
        if (hr >= 165) { return "Z5 MAX"; }
        if (hr >= 145) { return "Z4 THR"; }
        if (hr >= 125) { return "Z3 AERO"; }
        if (hr >= 100) { return "Z2 EASY"; }
        return "Z1 REST";
    }

    //! Determine highest-priority contextual HUD mode when Auto-Morph is enabled.
    function resolveContext(
        autoMorph as Boolean,
        baroState as Number,
        minsToSalah as Number,
        hr as Number?,
        altitudeM as Number?
    ) as Number {
        if (!autoMorph) { return CTX_NORMAL; }
        if (baroState == BARO_STORM) { return CTX_STORM; }
        if (minsToSalah <= 15) { return CTX_PRE_SALAH; }
        if (hr != null && hr >= 115) { return CTX_WORKOUT; }
        if (altitudeM != null && altitudeM >= 500) { return CTX_HIKE; }
        return CTX_NORMAL;
    }

    //! Map an active context to the ideal Smart Deck lens (0=Timeline, 1=SunQibla, 2=Storm/Hike, 3=Readiness, 4=5 Salah, 5=Stress/Env)
    function contextToDeck(ctx as Number, manualDeck as Number) as Number {
        if (ctx == CTX_STORM)     { return 2; }
        if (ctx == CTX_PRE_SALAH) { return 1; }
        if (ctx == CTX_WORKOUT)   { return 3; }
        if (ctx == CTX_HIKE)      { return 2; }
        return manualDeck;
    }

    //! Offline Feels-Like Temperature (Heat Index in humid heat, Wind Chill in cold wind)
    function computeFeelsLikeC(tempC as Number?, humidity as Number?, windKph as Number?) as Number? {
        if (tempC == null) { return null; }
        var t = tempC.toFloat();
        if (t >= 27.0f && humidity != null && humidity >= 40) {
            var r = humidity.toFloat();
            var hi = -8.784695f
                + 1.61139411f * t
                + 2.338549f * r
                - 0.14611605f * t * r
                - 0.012308094f * t * t
                - 0.016424828f * r * r
                + 0.002211732f * t * t * r
                + 0.00072546f * t * r * r
                - 0.000003582f * t * t * r * r;
            return Math.round(hi).toNumber();
        }
        if (t <= 10.0f && windKph != null && windKph >= 5) {
            var vPow = Math.pow(windKph.toDouble(), 0.16d).toFloat();
            var wc = 13.12f + 0.6215f * t - 11.37f * vPow + 0.3965f * t * vPow;
            return Math.round(wc).toNumber();
        }
        return tempC;
    }

    //! Predict contiguous dry outdoor window (rain < 40%) from 12-hour forecast
    function computeDryWindowLabel(hourlyRain as Array<Number>) as String {
        var n = hourlyRain.size();
        if (n == 0) { return "HOURLY"; }
        if (hourlyRain[0] >= 40) {
            return "RAIN " + hourlyRain[0].format("%d") + "%";
        }
        var dryHrs = 0;
        for (var i = 0; i < n; i++) {
            if (hourlyRain[i] < 40) {
                dryHrs++;
            } else {
                break;
            }
        }
        if (dryHrs >= n) { return "CLEAR " + n.format("%d") + "H"; }
        return "DRY " + dryHrs.format("%d") + "H";
    }

    //! Human Body Battery runway ETA (hours to 5% reserve when draining, or to 100% when recharging)
    function computeBbRunwayLabel(bb as Number?, velPerHr as Float) as String {
        if (bb == null) { return "RUN --"; }
        if (velPerHr <= -0.3f) {
            var rem = (bb - 5).toFloat();
            if (rem < 0.0f) { rem = 0.0f; }
            var hrs = Math.round(rem / (-velPerHr)).toNumber();
            if (hrs > 48) { hrs = 48; }
            return "RUN " + hrs.format("%d") + "H";
        }
        if (velPerHr >= 0.3f) {
            var need = (100 - bb).toFloat();
            if (need <= 0.0f) { return "FULL"; }
            var chg = Math.round(need / velPerHr).toNumber();
            if (chg > 48) { chg = 48; }
            return "CHG " + chg.format("%d") + "H";
        }
        return "HOLD";
    }

    //! Offline Solar UV Index estimate (0..11) from solar elevation angle & rain/cloud cover.
    function computeEstimatedUvIndex(sunElevDegF as Float, rainPct as Number?) as Number {
        var sunElevDeg = sunElevDegF.toDouble();
        if (sunElevDeg <= 2.0d) { return 0; }
        var sinEl = Math.sin(sunElevDeg * 0.017453292519943295d);
        if (sinEl <= 0.0d) { return 0; }
        var uv = 11.5d * Math.pow(sinEl, 1.25d);
        if (rainPct != null && rainPct >= 50) {
            uv *= 0.65d;
        } else if (rainPct != null && rainPct >= 30) {
            uv *= 0.85d;
        }
        var res = Math.round(uv).toNumber();
        if (res < 0) { return 0; }
        if (res > 11) { return 11; }
        return res;
    }

    function uvIndexColor(uv as Number) as Number {
        if (uv <= 2) { return 0x22C55E; }
        if (uv <= 5) { return 0xEAB308; }
        if (uv <= 7) { return 0xF97316; }
        if (uv <= 10) { return 0xEF4444; }
        return 0xC084FC;
    }
}
