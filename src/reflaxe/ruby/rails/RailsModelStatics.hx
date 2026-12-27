package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.compiler.RubyStaticInitOrder.RubyStaticInitPlacement;

/**
	One static variable of a model, as `RubyCompiler.compileVarField` compiled it.

	`name` is the Ruby accessor name and `assignment` is the structural
	`@name = value` statement. `initialized` is false when the Haxe field has
	no initializer.
**/
typedef RailsModelStaticPart = {
	final name:String;
	final assignment:RubyStatement;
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

	Reserved names: the accessor is a singleton method of the model, so it
	would replace an ActiveRecord class method of the same name (`limit`,
	`count`, `where`), and every query that uses that method would then fail or
	return the stored value. `emitted` stops the build for such a name. The
	names come from Rails (`RailsActiveRecordClassMethodNames`). A name that
	every Ruby class already has (`name`, `new`, `hash`) does not reach this
	check: `RubyMemberNames` gives it a trailing underscore first.
**/
class RailsModelStatics {
	static var reservedNames:Null<Map<String, Bool>> = null;

	/**
		The static variables of a model that become Ruby, in declaration order.

		Reports a compile error for a variable whose Ruby accessor name is a
		class method of `ActiveRecord::Base`.
	**/
	public static function emitted(varFields:Array<ClassVarData>):Array<ClassVarData> {
		var result = [
			for (field in varFields)
				if (field.isStatic && !field.field.meta.has(":rubyNoEmit")) field
		];
		for (field in result) {
			rejectReservedName(field);
		}
		return result;
	}

	static function rejectReservedName(field:ClassVarData):Void {
		// The same name that `RubyCompiler.compileVarField` gives the accessor.
		var rubyName = RubyMemberNames.lookup(field.classType, field.field.name) ?? RubyNaming.toLocalName(field.field.name);
		if (!isActiveRecordClassMethod(rubyName)) {
			return;
		}
		Context.error("Static variable "
			+ field.classType.name
			+ "."
			+ field.field.name
			+ " would replace the ActiveRecord class method `"
			+ rubyName
			+ "`: a static variable of a @:railsModel class becomes the class-level accessor `"
			+ field.classType.name
			+ "."
			+ rubyName
			+ "`, and Rails "
			+ RailsActiveRecordClassMethodNames.RAILS_VERSION
			+ " already defines `ActiveRecord::Base."
			+ rubyName
			+ "`. Rename the variable, for example to `"
			+ suggestion(field.field.name)
			+ "`.",
			field.field.pos);
	}

	/** True when `ActiveRecord::Base` has a class method, public or private, with this Ruby name. **/
	public static function isActiveRecordClassMethod(rubyName:String):Bool {
		var names = reservedNames;
		if (names == null) {
			names = [];
			for (name in ~/\s+/g.split(RailsActiveRecordClassMethodNames.NAMES)) {
				names.set(name, true);
			}
			reservedNames = names;
		}
		return names.exists(rubyName);
	}

	/** A free name close to `haxeName`: `limit` gives `defaultLimit`. **/
	static function suggestion(haxeName:String):String {
		var candidate = "default" + haxeName.charAt(0).toUpperCase() + haxeName.substr(1);
		return isActiveRecordClassMethod(RubyNaming.toLocalName(candidate)) ? haxeName + "Value" : candidate;
	}

	/**
		Prints the compiled static variables of one model.

		The order follows the plain-class rule in `RubyStaticInitOrder`: an
		initializer that calls a method of the model moves below the methods,
		because Ruby runs a class body from top to bottom. A variable without
		an initializer keeps its assignment at the top in every case, so that
		it cannot overwrite a value that such a method stored.

		`classInit` is the code of `__init__` (`RubyClassInit`), which goes last.

		Rails output has no loader, so `Deferred` does not occur for a model;
		it is treated as `AfterMethods`.
	**/
	public static function lines(parts:Array<RailsModelStaticPart>, placement:RubyStaticInitPlacement, classInit:Array<RubyStatement>):RailsModelStaticLines {
		var beforeMethods:Array<String> = [];
		var afterMethods:Array<String> = classInit.length == 0 ? [] : RubyASTPrinter.printEmbeddedStatements(classInit);
		if (parts.length == 0) {
			return {beforeMethods: beforeMethods, afterMethods: afterMethods};
		}
		beforeMethods.push("class << self");
		beforeMethods.push("  attr_accessor " + [for (part in parts) ":" + part.name].join(", "));
		beforeMethods.push("end");
		var afterAssignments = afterMethods;
		afterMethods = [];
		var comment = switch (placement) {
			case Inline: null;
			case AfterMethods(lines) | Deferred(lines): lines;
		}
		for (part in parts) {
			var target = comment != null && part.initialized ? afterMethods : beforeMethods;
			// The model body is still Rails text, so the assignment is printed into it (a print-reembed site).
			for (line in RubyASTPrinter.printEmbeddedStatements([part.assignment])) {
				target.push(line);
			}
		}
		if (comment != null && afterMethods.length > 0) {
			afterMethods = [for (line in comment) "# " + line].concat(afterMethods);
		}
		return {beforeMethods: beforeMethods, afterMethods: afterMethods.concat(afterAssignments)};
	}
}
#end
