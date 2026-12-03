package views;

import rails.action_view.HtmlNode;

// A compile-time-only type: the compiler emits no Ruby class for it.

@:rubyNoEmit
class CompileTimeLabels {
	public static function label(name:String):String {
		return "Label " + name;
	}
}

typedef UnsafeExpressionNoEmitCallLocals = {
	var name:String;
}

// Negative fixture: this file must NOT compile.
//
// The generic static-call fallback would print
// `Views::CompileTimeLabels.label(name)`. No such Ruby constant exists, so
// Rails would raise NameError at render time.

@:railsTemplate("invalid/_unsafe_expression_no_emit_call")
@:railsTemplateAst("render")
class UnsafeExpressionNoEmitCallView {
	public static function render(locals:UnsafeExpressionNoEmitCallLocals):HtmlNode {
		return <p>${CompileTimeLabels.label(locals.name)}</p>;
	}
}
