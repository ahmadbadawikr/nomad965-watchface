import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

//! Entry point for the Nomad 965 Forerunner 965 watch face.
class Nomad965App extends Application.AppBase {
    private var _view as Nomad965View? = null;

    public function initialize() {
        AppBase.initialize();
    }

    public function onStart(state as Dictionary?) as Void {
    }

    public function onStop(state as Dictionary?) as Void {
    }

    public function getInitialView() as [Views] or [Views, InputDelegates] {
        var view = new Nomad965View();
        _view = view;
        return [view, new Nomad965Delegate(view)];
    }

    public function onSettingsChanged() as Void {
        var view = _view;
        if (view != null) {
            view.reloadSettings();
            WatchUi.requestUpdate();
        }
    }
}

function getApp() as Nomad965App {
    return Application.getApp() as Nomad965App;
}
