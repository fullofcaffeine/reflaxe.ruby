package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import rails.macros.RailsDiagnosticCodes;

/**
	Compile-error text for view-local helpers of a `@:railsTemplateAst` class.

	`RubyCompiler` still owns the checks and reports each error at its own
	position. This module owns only the wording, so the long messages stay out
	of the root file. `helper` is the helper as `Owner.method`.

	The messages use `+` and not `'${...}'` interpolation. Haxe 4.3.7 parses
	each interpolated expression behind as many spaces as the byte offset of
	the string in its file, so interpolation is slow to type in a large file.
	See "Typing cost of string interpolation" in `docs/performance.md`.
**/
class RailsViewHelperDiagnostics {
	public static function returnsMarkup(helper:String):String {
		return "View-local helper " + helper + " returns HtmlNode; use it as HHX child markup, not inside a text or attribute expression.";
	}

	public static function unknownReturnType(helper:String):String {
		return "View-local helper "
			+ helper
			+ " must return a known scalar display type such as String, Bool, Int, or Float for text/attribute use, or HtmlNode for HHX child markup.";
	}

	public static function argumentCount(helper:String, expected:Int, actual:Int):String {
		return "View-local helper " + helper + " expects " + expected + " arguments, got " + actual + ".";
	}

	public static function usesLocal(helper:String, local:String):String {
		return "View-local helper "
			+ helper
			+ " uses local \""
			+ local
			+ "\". The first RailsHx helper slice can only inline helpers whose return expression depends on helper arguments and constants.";
	}

	public static function unsafeCall(helper:String, method:String):String {
		return "View-local helper "
			+ helper
			+ " calls \""
			+ method
			+
			"\". View-local helpers must stay pure presentation logic; load data or mutate state in controllers/models/services and pass typed locals into the view.";
	}

	public static function recursive(helper:String):String {
		return RailsDiagnosticCodes.tag(RailsDiagnosticCodes.VIEW_HELPER_RECURSION)
			+ "View-local helper "
			+ helper
			+ " calls itself. RailsHx writes the body of a helper into the template in place of each call, so a recursive helper has no end. "
			+ "Compute the value in the controller, or in a class that is not a template, and pass it as a typed local.";
	}
}
#end
