import reflaxe.ruby.rails.RailsInflections;

/** Prints `[[word, singular, plural], ...]` for its arguments. `runtime.rb` compares it with Active Support. **/
class InflectionsProbe {
	static function main():Void {
		Sys.println(haxe.Json.stringify([
			for (word in Sys.args()) [word, RailsInflections.singularize(word), RailsInflections.pluralize(word)]
		]));
	}
}
