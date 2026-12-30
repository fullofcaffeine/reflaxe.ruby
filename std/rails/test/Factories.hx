package rails.test;

import haxe.macro.Expr;
#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import rails.macros.QueryRefs;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyMemberNames;
#else
import rails.active_record.ModelKey;
#end

/**
	FactoryBot for Haxe-authored Rails tests. The Ruby factory name is the
	model's Rails parameter key. Supply a column literal, optionally preceded
	by a trait of the same model. Ruby owns defaults, traits and persistence.
**/
class Factories {
	/** Build an unsaved record, for example `build(Card, {title: "Draft"})`. **/
	public static macro function build(model:Expr, args:Array<Expr>):Expr {
		return call("build", model, null, args);
	}

	/** Persist one record using the named Ruby factory. **/
	public static macro function create(model:Expr, args:Array<Expr>):Expr {
		return call("create", model, null, args);
	}

	/** Persist a list, for example `createList(Card, 2, assigned, {title: "Batch"})`. **/
	public static macro function createList(model:Expr, args:Array<Expr>):Expr {
		// A required parameter before the rest argument prevents Haxe from
		// calling the macro while the editor is completing the first model.
		var count = args.shift();
		var unfinished = EditorRequest.unfinishedCall(count, "count:Int", [model]);
		if (unfinished != null)
			return unfinished;
		return call("createList", model, count, args);
	}

	#if macro
	/**
		Keep the arguments in Ruby order so count, trait and column expressions
		run once in source order. The model key carries the result type across
		the extern boundary, including the element type of a list.
	**/
	static function call(method:String, model:Expr, count:Null<Expr>, args:Array<Expr>):Expr {
		return UserCode.expand(() -> {
			var type = switch (UserCode.typeExpr(model).expr) {
				case TTypeExpr(TClassDecl(_.get() => cls)) if (cls.meta.has(":railsModel")): cls;
				case _: Context.error(method + " expects a Rails model class.", model.pos);
			}
			var values:Array<Expr> = [macro @:pos(model.pos) $model.railsParamKey];
			if (count != null)
				values.push(count);
			var attrs = switch (args) {
				case []: {expr: EObjectDecl([]), pos: model.pos};
				case [literal]: literal;
				case [trait, literal]:
					values.push(trait);
					method += "WithTrait";
					literal;
				case _: Context.error("Expected an optional trait followed by a column literal.", Context.currentPos());
			}
			values.push(attributes(type, attrs));
			return macro @:pos(model.pos) @:privateAccess rails.test.Factories.NativeFactoryBot.$method($a{values});
		});
	}

	/**
		FactoryBot symbolizes the top-level keys of its override hash. Convert
		only those names to Ruby spelling. Unlike an HTTP form, the overrides
		are model values, so each expression must have the column type.
	**/
	static function attributes(model:ClassType, attrs:Expr):Expr {
		var columns = model.fields.get().filter(field -> field.meta.has(":railsColumn"));
		if (EditorRequest.atCursor(attrs)) {
			var names = EditorRequest.unfinishedObject(columns);
			return macro @:pos(attrs.pos) ($attrs : $names);
		}
		var fields = switch (attrs.expr) {
			case EObjectDecl(fields): fields;
			// In a macro argument Haxe parses the empty literal as an empty block.
			case EBlock([]): [];
			case _: Context.error("Factory overrides must be a column literal such as {title: \"Ship\"}.", attrs.pos);
		}
		var checked:Array<ObjectField> = [
			for (field in fields) {
				var column = Lambda.find(columns, c -> c.name == field.field);
				if (column == null) Context.error(model.name + " has no column " + field.field + ".", field.expr.pos);
				var expected = Context.toComplexType(column.type);
				var value = field.expr;
				// An explicit Ruby name must match the reader and the database column.
				var name = RubyMemberNames.nativeNameOf(column.meta) ?? QueryRefs.rubyName(column.name);
				{field: name, expr: macro @:pos(value.pos) ($value : $expected)};
			}
		];
		return {expr: EObjectDecl(checked), pos: attrs.pos};
	}
	#end
}

#if !macro
/**
	The last argument is the checked override hash built above. Only the macro
	calls these private externs. FactoryBot accepts a trait before the hash.
**/
@:native("FactoryBot")
@:noCompletion
extern class NativeFactoryBot {
	private static function build<T, A>(factory:ModelKey<T>, attrs:A):T;
	private static function create<T, A>(factory:ModelKey<T>, attrs:A):T;
	private static function createList<T, A>(factory:ModelKey<T>, count:Int, attrs:A):Array<T>;
	@:native("build")
	private static function buildWithTrait<T, A>(factory:ModelKey<T>, trait:FactoryTrait<T>, attrs:A):T;
	@:native("create")
	private static function createWithTrait<T, A>(factory:ModelKey<T>, trait:FactoryTrait<T>, attrs:A):T;
	@:native("create_list")
	private static function createListWithTrait<T, A>(factory:ModelKey<T>, count:Int, trait:FactoryTrait<T>, attrs:A):Array<T>;
}
#end
