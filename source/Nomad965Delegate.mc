import Toybox.Complications;
import Toybox.Lang;
import Toybox.WatchUi;

//! Handles press-and-hold interactions on the Forerunner 965 touchscreen:
//! - Lower Smart Deck (y >= 300): cycles between Gym/Body, All 5 Salah, and Hike/Env.
//! - Right Weather block (x >= 236, y 150..212): launches native Weather widget.
//! - Right HR block (x >= 236, y 212..295): launches native Heart Rate widget.
class Nomad965Delegate extends WatchUi.WatchFaceDelegate {
    private var _view as Nomad965View;

    public function initialize(view as Nomad965View) {
        WatchFaceDelegate.initialize();
        _view = view;
    }

    public function onPress(clickEvent as WatchUi.ClickEvent) as Boolean {
        var coords = clickEvent.getCoordinates();
        var x = coords[0];
        var y = coords[1];

        // Press & hold lower Smart Deck -> cycle between Gym/Body, All 5 Salah, and Hike/Env
        if (y >= 300) {
            _view.cycleDeck();
            return true;
        }

        // Press & hold Weather or HR blocks -> jump straight into native FR965 glance
        if (x >= 236 && y >= 150 && y < 212) {
            return launchComplication(Complications.COMPLICATION_TYPE_CURRENT_WEATHER);
        }
        if (x >= 236 && y >= 212 && y < 300) {
            return launchComplication(Complications.COMPLICATION_TYPE_HEART_RATE);
        }

        return false;
    }

    private function launchComplication(type as Complications.Type) as Boolean {
        try {
            var id = new Complications.Id(type);
            Complications.exitTo(id);
            return true;
        } catch (ex) {
            return false;
        }
    }
}
