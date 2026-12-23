import views.Texts;

/** The texts of the fixture on the Haxe interpreter, as JSON. **/
class Oracle {
	static function main():Void {
		Sys.println(haxe.Json.stringify({
			TAG: Texts.TAG,
			TWO_TAGS: Texts.TWO_TAGS,
			OPEN: Texts.OPEN,
			OPEN_TWICE: Texts.OPEN_TWICE,
			CLOSE: Texts.CLOSE,
			LITERAL: Texts.LITERAL,
			SHORT: Texts.SHORT,
			MIXED: Texts.MIXED,
			ENTITY: Texts.ENTITY,
			LESS: Texts.LESS,
			PERCENT: Texts.PERCENT,
			QUOTES: Texts.QUOTES
		}));
	}
}
