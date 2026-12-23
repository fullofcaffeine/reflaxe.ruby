package views;

import loose.Loose;

typedef LooseLocals = {
	var title:String;
	var count:Null<Int>;
}

// Markup is code of the user too. The compiler turns it into calls at the same
// places, and none of those calls may be reported.

@:railsTemplate("loose/index")
@:railsTemplateAst("render")
class LooseView {
	public static function render(locals:LooseLocals):Dynamic { // error: render returns Dynamic
		return <section class="cast">
			<h1>untyped Dynamic cast ${locals.title}</h1>
			<if ${locals.count != null}><p>${locals.title}</p></if>
			<p>${(cast locals.count : String)}</p> // error: This cast is not checked
		</section>;
	}

	static function main():Void {}
}
