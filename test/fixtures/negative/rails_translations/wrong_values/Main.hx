import i18n.Texts;

class Main {
	static function main() {
		trace(Texts.notes.index.count());
		trace(Texts.notes.index.countHtml({count: 1}));
		trace(Texts.notes.index.countHtml({count: "1", author: "Ada"}));
		trace(Texts.notes.index.greeting({firstName: "Ada", lastName: "Lovelace"}));
		trace(Texts.notes.index.title({name: "Ada"}));
	}
}
