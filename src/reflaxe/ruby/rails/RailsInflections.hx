package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
/**
	The default English inflections of Rails: `ActiveSupport::Inflector#singularize`
	and `#pluralize` for the underscored names of associations and models.

	Why: Rails derives some association names. `has_many :owners, through:
	:todos` looks for `owner` on the through model, and `counter_cache: true`
	uses `todos_count`. A compile-time check of such a name needs the same rule.

	What: the rules of `active_support/inflections.rb` in the order that Rails
	tries them, last rule first. Rails froze that list, so it does not drift;
	`npm run test:active-record-model` compares both directions with the
	installed Active Support.

	Boundary: an app can add rules in `config/initializers/inflections.rb`, and
	the compiler does not read that file. A caller must leave the author a way
	to write the name.
**/
class RailsInflections {
	/** Each irregular pair is a singular and its plural. **/
	static final irregulars = [
		["zombie", "zombies"],
		["move", "moves"],
		["sex", "sexes"],
		["child", "children"],
		["man", "men"],
		["person", "people"]
	];

	static final uncountables = ~/\b(equipment|information|rice|money|species|series|fish|sheep|jeans|police)$/i;

	static final singularRules:Array<{pattern:EReg, by:String}> = [
		{pattern: ~/(database)s$/i, by: "$1"},
		{pattern: ~/(quiz)zes$/i, by: "$1"},
		{pattern: ~/(matr)ices$/i, by: "$1ix"},
		{pattern: ~/(vert|ind)ices$/i, by: "$1ex"},
		{pattern: ~/^(ox)en/i, by: "$1"},
		{pattern: ~/(alias|status)(es)?$/i, by: "$1"},
		{pattern: ~/(octop|vir)(us|i)$/i, by: "$1us"},
		{pattern: ~/^(a)x[ie]s$/i, by: "$1xis"},
		{pattern: ~/(cris|test)(is|es)$/i, by: "$1is"},
		{pattern: ~/(shoe)s$/i, by: "$1"},
		{pattern: ~/(o)es$/i, by: "$1"},
		{pattern: ~/(bus)(es)?$/i, by: "$1"},
		{pattern: ~/^(m|l)ice$/i, by: "$1ouse"},
		{pattern: ~/(x|ch|ss|sh)es$/i, by: "$1"},
		{pattern: ~/(m)ovies$/i, by: "$1ovie"},
		{pattern: ~/(s)eries$/i, by: "$1eries"},
		{pattern: ~/([^aeiouy]|qu)ies$/i, by: "$1y"},
		{pattern: ~/([lr])ves$/i, by: "$1f"},
		{pattern: ~/(tive)s$/i, by: "$1"},
		{pattern: ~/(hive)s$/i, by: "$1"},
		{pattern: ~/([^f])ves$/i, by: "$1fe"},
		{pattern: ~/(^analy)(sis|ses)$/i, by: "$1sis"},
		{pattern: ~/(analy|ba|diagno|parenthe|progno|synop|the)(sis|ses)$/i, by: "$1sis"},
		{pattern: ~/([ti])a$/i, by: "$1um"},
		{pattern: ~/(n)ews$/i, by: "$1ews"},
		{pattern: ~/(ss)$/i, by: "$1"},
		{pattern: ~/s$/i, by: ""}
	];

	static final pluralRules:Array<{pattern:EReg, by:String}> = [
		{pattern: ~/(quiz)$/i, by: "$1zes"},
		{pattern: ~/^(oxen)$/i, by: "$1"},
		{pattern: ~/^(ox)$/i, by: "$1en"},
		{pattern: ~/^(m|l)ice$/i, by: "$1ice"},
		{pattern: ~/^(m|l)ouse$/i, by: "$1ice"},
		{pattern: ~/(matr|vert|ind)(ix|ex)$/i, by: "$1ices"},
		{pattern: ~/(x|ch|ss|sh)$/i, by: "$1es"},
		{pattern: ~/([^aeiouy]|qu)y$/i, by: "$1ies"},
		{pattern: ~/(hive)$/i, by: "$1s"},
		{pattern: ~/([^f])fe$/i, by: "$1ves"},
		{pattern: ~/([lr])f$/i, by: "$1ves"},
		{pattern: ~/sis$/i, by: "ses"},
		{pattern: ~/([ti])a$/i, by: "$1a"},
		{pattern: ~/([ti])um$/i, by: "$1a"},
		{pattern: ~/(buffal|tomat)o$/i, by: "$1oes"},
		{pattern: ~/(bu)s$/i, by: "$1ses"},
		{pattern: ~/(alias|status)$/i, by: "$1es"},
		{pattern: ~/(octop|vir)i$/i, by: "$1i"},
		{pattern: ~/(octop|vir)us$/i, by: "$1i"},
		{pattern: ~/^(ax|test)is$/i, by: "$1es"},
		{pattern: ~/s$/i, by: "s"},
		{pattern: ~/$/, by: "s"}
	];

	/** `owner` for `owners`, `child` for `children`. **/
	public static function singularize(word:String):String {
		return inflect(word, 1, 0, singularRules);
	}

	/** `todos` for `todo`, `line_items` for `line_item`. **/
	public static function pluralize(word:String):String {
		return inflect(word, 0, 1, pluralRules);
	}

	static function inflect(word:String, from:Int, to:Int, rules:Array<{pattern:EReg, by:String}>):String {
		if (word == "" || uncountables.match(word)) {
			return word;
		}
		for (pair in irregulars) {
			// Rails matches both forms, so `people` stays `people` in `pluralize`.
			for (form in [pair[from], pair[to]]) {
				if (StringTools.endsWith(word, form)) {
					return word.substr(0, word.length - form.length) + pair[to];
				}
			}
		}
		for (rule in rules) {
			if (rule.pattern.match(word)) {
				return rule.pattern.replace(word, rule.by);
			}
		}
		return word;
	}
}
#end
