import i18n.Texts;
import rails.I18n;

class Main {
	static function main() {
		var title:String = Texts.notes.index.introHtml({name: "Ada"});
		// Rails would print this value without escaping it.
		var greeting:rails.action_view.SafeHtml = "<b>Ada</b>";
		// The text prints the escaped markup.
		Texts.notes.index.greeting({firstName: Texts.notes.index.introHtml({name: "Ada"})});
		I18n.withLocale("de", () -> title);
		I18n.lookup(Texts.notes, "open", "");
	}
}
