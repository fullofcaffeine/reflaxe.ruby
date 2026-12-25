package rails.macros;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsModelTables;

/** A generated column ref such as `Todo.f.title`. `valueType` of a nullable column is `Null<T>`. **/
typedef QueryColumn = {
	final name:String;
	final model:ClassType;
	final valueType:Type;
}

/** One association that a query joins. `outer` means that the joined row can be missing. **/
typedef QueryJoin = {
	final name:String;
	final model:ClassType;
	final outer:Bool;
}

/** An association ref with the model that it leads to. **/
typedef QueryAssociation = {
	final name:String;
	final model:ClassType;
}

/**
	Reads typed ActiveRecord refs and relation chains from a typed expression.

	Why: `Projection`, `Group`, and the Ruby compiler must agree on what a query
	names: the column, its model, and the associations that the query joins. The
	refs are compile-time names, so the typed expression is the only place that
	has this information.

	How: `ModelMacro` marks each ref with `@:railsField` or
	`@:railsAssociation`, and the type parameters carry the models. `joins`
	walks a chain from its last call to its first one.

	Boundary: a chain ends at the first value that is not a relation call in the
	same expression, for example a local variable or a scope. What that value
	joins is not visible here, so a caller must not treat it as absent.
**/
class QueryRefs {
	/**
		The ref inside parentheses, metadata, and casts.

		A `NullableField` that is used as a `Field` is an inlined conversion:
		`@:implicitCast { var this = Todo.f.notes; ... }`. The first variable of
		that block is the ref.
	**/
	public static function strip(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TMeta({name: ":implicitCast"}, {expr: TBlock(statements)}):
				switch (statements.length == 0 ? null : statements[0].expr) {
					case TVar(_, init) if (init != null): strip(init);
					case _: expr;
				}
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): strip(inner);
			case _: expr;
		}
	}

	/** The column that `expr` names, or null when it is not a generated column ref. **/
	public static function column(expr:TypedExpr):Null<QueryColumn> {
		var ref = strip(expr);
		var name = columnName(ref);
		if (name == null) {
			return null;
		}
		return switch (resolve(ref.t)) {
			case TAbstract(_.get() => {pack: ["rails", "active_record"], name: "Field"}, [model, value]):
				columnOf(name, model, value);
			case TAbstract(_.get() => {pack: ["rails", "active_record"], name: "NullableField"}, [model, value]):
				columnOf(name, model, nullable(value));
			case _: null;
		}
	}

	/** The Haxe name of the column that `expr` names, also for `Field.named("title")`. **/
	public static function columnName(expr:TypedExpr):Null<String> {
		return switch (strip(expr).expr) {
			case TField(_, FInstance(_, _, field) | FStatic(_, field) | FAnon(field) | FClosure(_, field)): refName(field.get());
			case TConst(TString(name)): name;
			case _: null;
		}
	}

	/** The associations of `Todo.a.user` or `Association.nested(...)`, outermost first. Null for any other value. **/
	public static function associations(expr:TypedExpr):Null<Array<QueryAssociation>> {
		var ref = strip(expr);
		return switch (ref.expr) {
			case TField(_, FAnon(_.get() => field)):
				var name = metaString(field.meta, ":railsAssociation");
				if (name == null) {
					return null;
				}
				switch (resolve(ref.t)) {
					case TAbstract(_.get() => {name: "Association"}, [_, target]):
						var model = modelOf(target);
						model == null ? null : [{name: name, model: model}];
					case _: null;
				}
			case TCall({expr: TField(_, FStatic(_.get() => {name: "Association_Impl_"}, _.get() => {name: "nested"}))},
				[parent, child]): var outer = associations(parent); var inner = associations(child); outer == null || inner == null ? null : outer.concat(inner);
			case _: null;
		}
	}

	/** The SQL joins that the calls of `source` make with `joins` and `leftJoins`. An association is listed once. **/
	public static function joins(source:TypedExpr):Array<QueryJoin> {
		var found:Array<QueryJoin> = [];
		var call = relationCall(source);
		var dropped:Array<String> = [];
		while (call != null) {
			dropped = dropped.concat(droppedJoins(call.name, call.args));
			if ((call.name == "joins" || call.name == "leftJoins") && !dropped.contains(call.name)) {
				var outer = call.name == "leftJoins";
				for (association in associations(call.args[0]) ?? []) {
					var known = Lambda.find(found, join -> join.name == association.name && sameModel(join.model, association.model));
					// Rails makes one INNER JOIN of `joins` and `leftJoins` for the same association.
					if (known == null || (known.outer && !outer)) {
						found.remove(known);
						found.push({name: association.name, model: association.model, outer: outer});
					}
				}
			}
			call = relationCall(call.target);
		}
		return found;
	}

	/** The join calls, `joins` or `leftJoins`, whose joins this call drops: `unscope(QueryPart.joins)`, or `only` without them. **/
	static function droppedJoins(name:String, args:Array<TypedExpr>):Array<String> {
		if (name != "unscope" && name != "except" && name != "only") {
			return [];
		}
		var parts = switch (strip(args[0]).expr) {
			case TArrayDecl(values): values.map(partName);
			case _: [partName(args[0])];
		}
		return [
			for (call => part in ["joins" => "joins", "leftJoins" => "left_outer_joins"])
				if (parts.contains(null) || parts.contains(part) == (name != "only")) call
		];
	}

	/** The Rails name of a `QueryPart` that is written in the call, or null for another value. **/
	public static function partName(part:TypedExpr):Null<String> {
		return switch (strip(part).expr) {
			case TConst(TString(name)): name;
			case _: null;
		}
	}

	/**
		The Haxe name of a relation method. Haxe renames a member with `@:native`
		after the macros run, so the compiler reads `left_joins` where a macro
		reads `leftJoins`.
	**/
	static function haxeCallName(name:String):String {
		return switch (name) {
			case "to_a": "toArray";
			case "empty?": "isEmpty";
			case "exists?": "exists";
			case "readonly": "readOnly";
			case _ if (name.indexOf("_") > 0):
				var words = name.split("_");
				words.shift() + [for (word in words) word.charAt(0).toUpperCase() + word.substr(1)].join("");
			case _: name;
		}
	}

	/** `target.name(args)` when `target` is a relation or a model class; otherwise null. **/
	public static function relationCall(expr:TypedExpr):Null<{target:TypedExpr, name:String, args:Array<TypedExpr>}> {
		return switch (strip(expr).expr) {
			case TCall({expr: TField(target, FInstance(_.get() => owner, _, field))}, args) if (isRelation(owner)):
				{target: target, name: haxeCallName(field.get().name), args: args};
			case TCall({expr: TField(target, FStatic(_.get() => owner, field))}, args) if (owner.meta.has(":railsModel")):
				{target: target, name: haxeCallName(field.get().name), args: args};
			case _: null;
		}
	}

	/** The model that a source queries: a `@:railsModel` class, or the model of a relation. **/
	public static function sourceModel(source:TypedExpr):Null<ClassType> {
		return switch (strip(source).expr) {
			case TTypeExpr(TClassDecl(_.get() => model)): model.meta.has(":railsModel") ? model : null;
			case _:
				switch (resolve(source.t)) {
					case TInst(_.get() => owner, [model, _]) if (isRelation(owner)): modelOf(model);
					case _: null;
				}
		}
	}

	/** The associations of `model` that lead to `target`, by Haxe name. **/
	public static function associationsTo(model:ClassType, target:ClassType):Array<String> {
		return [
			for (field in model.fields.get()) {
				var leads = associationModel(field);
				if (leads != null && sameModel(leads, target)) field.name;
			}
		];
	}

	/** The model that an association field leads to, or null when the field is no association. **/
	public static function associationModel(field:ClassField):Null<ClassType> {
		if (!field.meta.has(":belongsTo") && !field.meta.has(":hasMany") && !field.meta.has(":hasOne")) {
			return null;
		}
		return switch (resolve(field.type)) {
			case TInst(_.get() => owner, [related, _]) if (isRelation(owner)): modelOf(related);
			case TAbstract(_.get() => {pack: [], name: "Null"}, [related]): modelOf(related);
			case related: modelOf(related);
		}
	}

	/** `count`, `sum`, ... for a typed aggregate such as `Todo.f.id.count()`; otherwise null. **/
	public static function aggregateName(expr:TypedExpr):Null<String> {
		var call = aggregateCall(expr);
		return call == null ? null : call.name;
	}

	/** The column that a typed aggregate reads. **/
	public static function aggregateColumn(expr:TypedExpr):Null<QueryColumn> {
		var call = aggregateCall(expr);
		return call == null ? null : column(call.arg);
	}

	static function aggregateCall(expr:TypedExpr):Null<{name:String, arg:TypedExpr}> {
		return switch (strip(expr).expr) {
			case TCall({
				expr: TField(_,
					FStatic(_.get() => {pack: ["rails", "active_record"], name: "FieldTools" | "NullableFieldTools" | "Aggregate"}, _.get().name => name))
			}, [arg]) if (AGGREGATES.contains(name)): {name: name, arg: arg};
			case _: null;
		}
	}

	/** The Haxe names of the typed aggregates. **/
	static final AGGREGATES = ["count", "countDistinct", "sum", "average", "minimum", "maximum"];

	/** The table of a model. Null for a Rails-owned model that does not name it: Rails then derives the name. **/
	public static function tableName(model:ClassType):Null<String> {
		return model.isExtern ? RailsModelTables.explicitName(model) : RailsModelTables.tableName(model);
	}

	/**
		The table of an association that does not have the name of its table, or
		null when both names are equal.

		`where({customer: {...}})` makes Rails give the joined table `customers`
		the alias `customer`. An Arel node such as an aggregate or `lower` names
		the table, so the query fails when both are used. A `hasMany` that has the
		name of its table has no alias.
	**/
	public static function aliasedTable(association:{final name:String; final model:ClassType;}):Null<String> {
		var table = tableName(association.model);
		return table == null || table == rubyName(association.name) ? null : table;
	}

	/** The Ruby name of an association or a column: `lineItems` is `line_items`. **/
	public static function rubyName(name:String):String {
		return RubyNaming.toMethodName(name);
	}

	public static function sameModel(left:BaseType, right:BaseType):Bool {
		return left.name == right.name && left.pack.join(".") == right.pack.join(".") && left.module == right.module;
	}

	/** `T` as `Null<T>`. A type that is already nullable is unchanged. **/
	public static function nullable(type:Type):Type {
		if (isNullable(type)) {
			return type;
		}
		return switch (Context.getType("Null")) {
			case TAbstract(ref, _): TAbstract(ref, [type]);
			case _: type;
		}
	}

	public static function withoutNull(type:Type):Type {
		return switch (resolve(type)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): inner;
			case _: type;
		}
	}

	public static function isNullable(type:Type):Bool {
		return resolve(type).match(TAbstract(_.get() => {pack: [], name: "Null"}, _));
	}

	/** `type` without typedefs. `Context.follow` cannot be used here: it also removes `Null`. **/
	public static function resolve(type:Type):Type {
		return switch (type) {
			case TType(_, _): resolve(Context.follow(type, true));
			case TLazy(lazy): resolve(lazy());
			case TMono(ref) if (ref.get() != null): resolve(ref.get());
			case _: type;
		}
	}

	static function isRelation(owner:ClassType):Bool {
		return owner.name == "Relation" && owner.pack.join(".") == "rails.active_record";
	}

	static function columnOf(name:String, owner:Type, valueType:Type):Null<QueryColumn> {
		var model = modelOf(owner);
		return model == null ? null : {name: name, model: model, valueType: valueType};
	}

	static function modelOf(type:Type):Null<ClassType> {
		return switch (resolve(type)) {
			case TInst(_.get() => model, _): model;
			case _: null;
		}
	}

	/** The column of a ref: `@:railsField("title")`, or the 1.x static `titleField`. **/
	static function refName(field:ClassField):Null<String> {
		var name = metaString(field.meta, ":railsField");
		if (name != null) {
			return name;
		}
		return StringTools.endsWith(field.name, "Field") ? field.name.substr(0, field.name.length - "Field".length) : null;
	}

	static function metaString(meta:MetaAccess, name:String):Null<String> {
		var entry = meta.extract(name)[0];
		return switch (entry == null || entry.params == null || entry.params.length == 0 ? null : entry.params[0].expr) {
			case EConst(CString(value, _)): value;
			case _: null;
		}
	}
}
#end
