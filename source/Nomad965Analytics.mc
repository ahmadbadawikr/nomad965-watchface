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

    //! Map an active context to the ideal Smart Deck lens (0=Timeline, 1=SunQibla, 2=Storm/Hike, 3=Readiness, 4=5 Salah)
    function contextToDeck(ctx as Number, manualDeck as Number) as Number {
        if (ctx == CTX_STORM)     { return 2; }
        if (ctx == CTX_PRE_SALAH) { return 1; }
        if (ctx == CTX_WORKOUT)   { return 3; }
        if (ctx == CTX_HIKE)      { return 2; }
        return manualDeck;
    }
}
