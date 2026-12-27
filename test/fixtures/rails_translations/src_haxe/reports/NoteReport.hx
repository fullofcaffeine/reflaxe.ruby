package reports;

import i18n.Texts;
import rails.I18n;
import rails.i18n.LocalizeFormat;
import ruby.Date as RubyDate;

/** `self` has no `t` here, so the calls name `I18n`. **/
class NoteReport {
	public static function lines(author:String):Array<String> {
		return [
			Texts.siteName(),
			Texts.notes.index.count({count: 2}),
			Texts.notes.index.introHtml({name: author}) + "",
			I18n.l(new RubyDate(2026, 3, 1), LocalizeFormat.Short),
			I18n.withLocale(Locales.de, () -> Texts.notes.new_.title() + " (" + I18n.locale + ")"),
			controllers.NotesController.heading()
		];
	}
}
