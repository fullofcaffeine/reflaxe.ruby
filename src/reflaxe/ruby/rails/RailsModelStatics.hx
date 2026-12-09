package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import reflaxe.data.ClassVarData;
import reflaxe.ruby.compiler.RubyStaticInitOrder.RubyStaticInitPlacement;

/**
	One static variable of a model, as `RubyCompiler.compileVarField` compiled it.

	`name` is the Ruby accessor name and `assignment` is the `@name = value`
	statement. `initialized` is false when the Haxe field has no initializer.
**/
typedef RailsModelStaticPart = {
	final name:String;
	final assignment:String;
	final initialized:Bool;
}

/** The lines that a model class body gets for its static variables. **/
typedef RailsModelStaticLines = {
	/** Accessors and inline assignments: these go before the class methods. **/
	final beforeMethods:Array<String>;

	/** Assignments that call into the model: these go after the class methods. **/
	final afterMethods:Array<String>;
}

/**
	Static variables of a `@:railsModel` class.

	Why: a model is written as a raw ActiveRecord class body, not through the
	plain-class path, and it used to drop every static variable. A read such as
	`Todo.pageSize` then failed in Rails with `NoMethodError`.

	What: `emitted` selects the static variables that become Ruby, and `lines`
	prints them as one class-level accessor block plus `@name = value`
	assignments. That is the same storage a plain class uses (a class-level
	instance variable behind `attr_accessor`), so a caller compiles to
	`Todo.page_size` for both.

	`ModelMacro` adds the ref tables `fields`, `f`, `associations`, `a`, and
	`attachments` to each model. They exist for typing only, carry
	`@:rubyNoEmit`, and are never emitted. A model with no other static
	variable therefore keeps the output it had before.
**/
class RailsModelStatics {
	/** The static variables of a model that become Ruby, in declaration order. **/
	public static function emitted(varFields:Array<ClassVarData>):Array<ClassVarData> {
		return [
			for (field in varFields)
				if (field.isStatic && !field.field.meta.has(":rubyNoEmit")) field
		];
	}

	/**
		Prints the compiled static variables of one model.

		The order follows the plain-class rule in `RubyStaticInitOrder`: an
		initializer that calls a method of the model moves below the methods,
		because Ruby runs a class body from top to bottom. A variable without
		an initializer keeps its assignment at the top in every case, so that
		it cannot overwrite a value that such a method stored.

		Rails output has no loader, so `Deferred` does not occur for a model;
		it is treated as `AfterMethods`.
	**/
	public static function lines(parts:Array<RailsModelStaticPart>, placement:RubyStaticInitPlacement):RailsModelStaticLines {
		var beforeMethods:Array<String> = [];
		var afterMethods:Array<String> = [];
		if (parts.length == 0) {
			return {beforeMethods: beforeMethods, afterMethods: afterMethods};
		}
		beforeMethods.push("class << self");
		beforeMethods.push("  attr_accessor " + [for (part in parts) ":" + part.name].join(", "));
		beforeMethods.push("end");
		var comment = switch (placement) {
			case Inline: null;
			case AfterMethods(lines) | Deferred(lines): lines;
		}
		for (part in parts) {
			var target = comment != null && part.initialized ? afterMethods : beforeMethods;
			for (line in part.assignment.split("\n")) {
				target.push(line);
			}
		}
		if (comment != null && afterMethods.length > 0) {
			afterMethods = [for (line in comment) "# " + line].concat(afterMethods);
		}
		return {beforeMethods: beforeMethods, afterMethods: afterMethods};
	}
}
#end
