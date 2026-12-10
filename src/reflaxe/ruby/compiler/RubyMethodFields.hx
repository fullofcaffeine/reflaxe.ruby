package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.hasMeta;

using reflaxe.helpers.ClassFieldHelper;

/**
	Tells the Haxe constructor of a class apart from a method whose Ruby name is
	`new`, and selects the methods a Rails artifact class defines.

	Why: after typing, Haxe stores a `@:native` field under its native name and
	keeps the source name in `@:realPath`. The Rails form action is written
	`@:native("new") public function newAction()`, so it reaches the compiler as
	an instance method named `new`: the name the constructor has. Code that
	tested `field.name == "new"` took the action for the constructor and did not
	emit it (or emitted it as `initialize`).

	How: Haxe does not rename a constructor, and no other member can be called
	`new` in Haxe source. So the constructor is the instance method whose source
	name (`getHaxeName`, which reads `@:realPath`) is `new`.

	Ruby meaning: an instance method named `new` is legal Ruby and does not
	change construction. `Klass.new` is a class method; it allocates the object
	and calls `initialize`. Only the constructor becomes `initialize`; a
	`@:native("new")` instance method stays `def new`.
**/
class RubyMethodFields {
	/** True for the constructor of the class; false for a method that `@:native` renamed to `new`. **/
	public static function isHaxeConstructor(field:ClassFuncData):Bool {
		return !field.isStatic && field.field.getHaxeName() == "new";
	}

	/**
		The methods that a Rails artifact class (controller, mailer, job, channel,
		or cable connection) defines: each method with a body, without the Haxe
		constructor and without `@:rubyExternStub` declarations. Rails creates
		these objects itself, so a Haxe constructor body is not emitted. A
		`@:native("new")` action is a method and is kept, except in a mailer,
		where Rails cannot call it (`RailsReservedMethodNames.mailerMethods`).
	**/
	public static function railsArtifactMethods(funcFields:Array<ClassFuncData>):Array<ClassFuncData> {
		return [
			for (field in funcFields)
				if (!isHaxeConstructor(field) && field.expr != null && !hasMeta(field.field.meta, ":rubyExternStub")) field
		];
	}
}
#end
