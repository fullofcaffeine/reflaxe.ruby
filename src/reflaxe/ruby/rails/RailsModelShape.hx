package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.data.ClassFuncData;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.compiler.RubyMethodFields;
import reflaxe.ruby.naming.RubyNaming;

/**
	Output-shape decisions for the class body of a `@:railsModel`.

	Why: a generated model should read like a hand-written Rails model. Text
	that only repeats what ActiveRecord already does (a forwarding
	`initialize`, a `foreign_key:` that equals the derived one) is noise, and
	text that documents the Haxe contract (the `# haxe column` lines) must be
	accurate.

	Rule: text is left out only when Rails behaves the same without it in every
	app, whatever its configuration. A value that depends on app settings or
	inflections (`self.table_name`, `optional: false` under
	`belongs_to_required_by_default`) is kept. The module reads typed
	metadata and returns text, and `RubyCompiler` places that text. Code
	that Rails would never run is an error instead (`constructor`).
**/
class RailsModelShape {
	/**
		The `initialize` text for a model constructor, or `null` to emit none.

		ActiveRecord owns construction: `Todo.new(title: "x")`, `Todo.new(attrs)`,
		and a block all reach `ActiveRecord::Core#initialize(attributes = nil)`,
		and Ruby passes keywords to a method without keyword parameters as one
		positional Hash. The constructor that Haxe adds, or one that only calls
		`super` with its own arguments, therefore needs no Ruby method.

		Code written in the constructor is an error (RHX2028,
		haxe_ruby-xq5l.20). ActiveRecord builds a loaded row without calling
		`initialize`, so no Ruby method could run it for every record. Earlier
		releases emitted a forwarding `initialize` without the code, which
		never ran. The error points at the first such statement.

		Haxe also puts the initial value of an instance variable into the
		constructor (`isInitialValue`). That value is not code that the author
		wrote there: a literal initial value of a `@:railsColumn` is how its
		type can be inferred (`ModelMacro.inferUntypedColumnTypes`), and such
		models compiled before. A constructor with only initial values keeps
		its old output: the forwarding method, whose comment says that the
		constructor body is not emitted.
	**/
	public static function constructor(field:ClassFuncData):Null<String> {
		if (RubyMethodFields.onlyForwardsToSuper(field)) {
			return null;
		}
		var statements = switch (unwrapTypedExpr(field.expr).expr) {
			case TBlock(exprs): exprs;
			case _: [field.expr];
		}
		for (statement in statements) {
			if (!unwrapTypedExpr(statement).expr.match(TCall({expr: TConst(TSuper)}, _)) && !isInitialValue(statement)) {
				Context.error(RailsDiagnosticText.modelConstructorBody(field.classType.name), statement.pos);
			}
		}
		return "# ActiveRecord builds model instances itself (loaded rows skip initialize), so the Haxe\n"
			+ "# constructor body is not emitted; this method only passes the arguments to ActiveRecord.\n"
			+ "def initialize(*args, **kwargs)\n  args = args + [kwargs] unless kwargs.empty?\n  super(*args)\nend";
	}

	/**
		True for the assignment that Haxe adds to a constructor for the
		initial value of an instance variable: its target has the position of
		the variable declaration, not of code in the constructor.
	**/
	static function isInitialValue(statement:TypedExpr):Bool {
		return switch (unwrapTypedExpr(statement).expr) {
			case TBinop(OpAssign, target = {expr: TField({expr: TConst(TThis)}, FInstance(_, _, fieldRef))}, _): var declared = Context.getPosInfos(fieldRef.get()
					.pos); var assigned = Context.getPosInfos(target.pos); declared.file == assigned.file && declared.min == assigned.min && declared.max == assigned.max;
			case _:
				false;
		}
	}

	/**
		The Haxe type of a model column, as the `# haxe column` comment shows it.

		The comment documents the Haxe contract of the column, so it keeps type
		parameters: `Null<String>`, not `Null`.
	**/
	public static function columnTypeLabel(type:Type):String {
		function withParams(name:String, params:Array<Type>):String {
			return params.length == 0 ? name : name + "<" + [for (param in params) columnTypeLabel(param)].join(", ") + ">";
		}
		return switch (type) {
			case TAbstract(ref, params): withParams(ref.get().name, params);
			case TInst(ref, params): withParams(ref.get().name, params);
			case TEnum(ref, params): withParams(ref.get().name, params);
			case TType(ref, params): withParams(ref.get().name, params);
			case TLazy(lazy): columnTypeLabel(lazy());
			case TDynamic(_): "Dynamic";
			case TFun(_, _): "Function";
			case TAnonymous(_): "Anonymous";
			case TMono(_): "Unknown";
		}
	}

	/**
		The foreign key that Rails derives for `belongs_to :association` of
		`model`, or `null` when the compiler cannot be sure of it.

		Rails derives `"#{name}_id"` for every `belongs_to`
		(`AssociationReflection#derive_foreign_key`), with no app setting or
		inflection involved. One model-level call changes that: after
		`query_constraints`, Rails derives a composite key instead. A model that
		names `query_constraints` through `@:railsClassMacro`, or that mixes in a
		Ruby module that could call it, gets `null`, so its explicit
		`foreign_key:` stays.
	**/
	public static function derivedBelongsToForeignKey(model:ClassType, association:String):Null<String> {
		for (metaName in [":rubyInclude", ":rubyPrepend", ":rubyExtend"]) {
			if (model.meta.has(metaName)) {
				return null;
			}
		}
		for (entry in model.meta.extract(":railsClassMacro")) {
			if (entry.params == null || entry.params.length == 0) {
				continue;
			}
			switch (entry.params[0].expr) {
				case EConst(CString("query_constraints", _)):
					return null;
				case EConst(CString(_, _)):
				case _:
					return null;
			}
		}
		return RubyNaming.toMethodName(association) + "_id";
	}

	/**
		Whether association option `name: value` is a `foreignKey` that equals
		`derived` (from `derivedBelongsToForeignKey`), so Rails needs no
		`foreign_key:` for it. Only a String literal can be compared.
	**/
	/** The fields of an association options literal, without a `foreignKey` that Rails derives itself. **/
	public static function associationOptionFields(expr:Expr, derived:Null<String>):Array<haxe.macro.Expr.ObjectField> {
		return switch (expr.expr) {
			case EObjectDecl(fields): withoutDerivedForeignKey(fields, derived);
			case _: [];
		}
	}

	/** The association options without a `foreignKey` that Rails derives itself (`isDerivedForeignKey`). **/
	public static function withoutDerivedForeignKey(fields:Array<haxe.macro.Expr.ObjectField>, derived:Null<String>):Array<haxe.macro.Expr.ObjectField> {
		return [
			for (field in fields)
				if (!isDerivedForeignKey(field.field, field.expr, derived)) field
		];
	}

	public static function isDerivedForeignKey(name:String, value:Expr, derived:Null<String>):Bool {
		if (derived == null || name != "foreignKey") {
			return false;
		}
		return switch (value.expr) {
			case EConst(CString(key, _)): RubyNaming.toMethodName(key) == derived;
			case _: false;
		}
	}
}
#end
