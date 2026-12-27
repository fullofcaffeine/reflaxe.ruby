package reflaxe.ruby.ast;

/** The Ruby text of a Haxe Float literal, for the AST printer and for a Rails module that writes Ruby text. **/
class RubyFloatLiteral {
	/** Haxe accepts `.5`, `-.5`, and `5.`; Ruby needs a digit on both sides of the point. **/
	public static function rubyFloatLiteral(value:String):String {
		if (value == null || value.length == 0) {
			return "0.0";
		}
		var point = value.indexOf(".");
		var literal = point == 0 || (point == 1 && value.charAt(0) == "-") ? value.substr(0, point) + "0" + value.substr(point) : value;
		return ~/\.([eE]|$)/.replace(literal, ".0$1");
	}
}
