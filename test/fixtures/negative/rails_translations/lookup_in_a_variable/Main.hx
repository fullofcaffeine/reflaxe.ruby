import rails.i18n.TextGroup;
import rails.I18n;

class Main {
	static function main() {
		trace(status(i18n.Texts.notes.statuses, "open"));
	}

	static function status(statuses:TextGroup, name:String):String {
		return I18n.lookup(statuses, name, "");
	}
}
