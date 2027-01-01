import Toybox.Application.Properties;
import Toybox.Lang;
import Toybox.WatchUi;

//! Native on-watch FR965 Settings Menu (Hold UP -> Watch Face -> Customize).
//! Lets travelers change Theme, Edge Bar Style, Salah Method, Asr Madhab, Auto-Morph,
//! Pre-Salah Alerts, and Home Timezone directly on the watch — zero phone needed!
class Nomad965SettingsMenu extends WatchUi.Menu2 {
    public function initialize() {
        Menu2.initialize({ :title => "Nomad 965" });
        rebuildItems();
    }

    public static function getThemeNames() as Array<String> {
        return [
            "Emerald Mint", "Amp Yellow", "Electric Cyan", "Desert Gold",
            "Trail Orange", "Stealth Ice", "Crimson Tactical", "Ultraviolet Pulse",
            "Ocean Cobalt", "Sakura Rose", "Forest Olive", "Sunset Coral",
            "Pure Monochrome", "Night Red Mono"
        ] as Array<String>;
    }

    public function rebuildItems() as Void {
        var themeNames = getThemeNames();
        var methodNames = ["Kemenag RI", "MWL", "Umm Al-Qura", "Egyptian", "ISNA"] as Array<String>;

        var themeId = readNum("ThemeId", 0);
        if (themeId < 0 || themeId >= themeNames.size()) { themeId = 0; }
        var barStyle = readNum("BarStyle", 1);
        var methodId = readNum("SalahMethod", 0);
        if (methodId < 0 || methodId >= methodNames.size()) { methodId = 0; }
        var asrFactor = readNum("AsrFactor", 1);
        var homeTz = readNum("HomeTzOffset", 7);
        var autoMorph = readBool("AutoMorph", true);
        var salahAlert = readBool("SalahAlert", true);

        addItem(new WatchUi.MenuItem("Accent Theme", themeNames[themeId], :theme, {}));
        addItem(new WatchUi.MenuItem("Edge Bar Style", (barStyle == 1) ? "Smooth Arc" : "Segmented", :barStyle, {}));
        addItem(new WatchUi.MenuItem("Salah Method", methodNames[methodId], :method, {}));
        addItem(new WatchUi.MenuItem("Asr Madhab", (asrFactor == 2) ? "Hanafi (2x)" : "Shafi'i (1x)", :asr, {}));
        addItem(new WatchUi.ToggleMenuItem("Auto-Morph HUD", "Storm/Salah/Hike", :autoMorph, autoMorph, {}));
        addItem(new WatchUi.ToggleMenuItem("Pre-Salah Banner", "10m before prayer", :salahAlert, salahAlert, {}));
        var tzStr = (homeTz >= 0) ? ("UTC+" + homeTz.format("%d")) : ("UTC" + homeTz.format("%d"));
        addItem(new WatchUi.MenuItem("Home Timezone", tzStr, :homeTz, {}));
    }

    private function readNum(key as String, fallback as Number) as Number {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Number) { return v; }
        } catch (ex) {}
        return fallback;
    }

    private function readBool(key as String, fallback as Boolean) as Boolean {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Boolean) { return v; }
        } catch (ex) {}
        return fallback;
    }
}

class Nomad965SettingsDelegate extends WatchUi.Menu2InputDelegate {
    private var _app as Nomad965App;

    public function initialize(app as Nomad965App) {
        Menu2InputDelegate.initialize();
        _app = app;
    }

    public function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        var themeNames = Nomad965SettingsMenu.getThemeNames();
        var methodNames = ["Kemenag RI", "MWL", "Umm Al-Qura", "Egyptian", "ISNA"] as Array<String>;

        if (id == :theme) {
            var cur = readNum("ThemeId", 0);
            var nxt = (cur + 1) % themeNames.size();
            Properties.setValue("ThemeId", nxt);
            item.setSubLabel(themeNames[nxt]);
        } else if (id == :barStyle) {
            var cur = readNum("BarStyle", 1);
            var nxt = (cur == 1) ? 0 : 1;
            Properties.setValue("BarStyle", nxt);
            item.setSubLabel((nxt == 1) ? "Smooth Arc" : "Segmented");
        } else if (id == :method) {
            var cur = readNum("SalahMethod", 0);
            var nxt = (cur + 1) % methodNames.size();
            Properties.setValue("SalahMethod", nxt);
            item.setSubLabel(methodNames[nxt]);
        } else if (id == :asr) {
            var cur = readNum("AsrFactor", 1);
            var nxt = (cur == 2) ? 1 : 2;
            Properties.setValue("AsrFactor", nxt);
            item.setSubLabel((nxt == 2) ? "Hanafi (2x)" : "Shafi'i (1x)");
        } else if (id == :autoMorph && item instanceof WatchUi.ToggleMenuItem) {
            Properties.setValue("AutoMorph", item.isEnabled());
        } else if (id == :salahAlert && item instanceof WatchUi.ToggleMenuItem) {
            Properties.setValue("SalahAlert", item.isEnabled());
        } else if (id == :homeTz) {
            var cur = readNum("HomeTzOffset", 7);
            var nxt = cur + 1;
            if (nxt > 12) { nxt = -11; }
            Properties.setValue("HomeTzOffset", nxt);
            var tzStr = (nxt >= 0) ? ("UTC+" + nxt.format("%d")) : ("UTC" + nxt.format("%d"));
            item.setSubLabel(tzStr);
        }

        _app.onSettingsChanged();
    }

    public function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }

    private function readNum(key as String, fallback as Number) as Number {
        try {
            var v = Properties.getValue(key);
            if (v instanceof Number) { return v; }
        } catch (ex) {}
        return fallback;
    }
}
