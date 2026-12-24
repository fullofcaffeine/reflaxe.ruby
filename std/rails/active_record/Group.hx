package rails.active_record;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import rails.macros.QueryRefs;
import rails.macros.QuerySpec;
import reflaxe.macros.UserCode;
#end

/**
	Typed counts for each value of one column, as a Haxe map.

	The key is a `String` or `Int` column, or an enum abstract of one, of the
	source model or of a model that the source joins in the same call. A map
	cannot hold a null, Bool, or date key: use `Projection.group`, which returns
	typed rows for every key type.
**/
class Group {
	/** `Group.count(Todo, Todo.f.status)` emits `Todo.group(:status).count` and a typed map. **/
	public static macro function count(source:Expr, field:Expr):Expr {
		#if macro
		return UserCode.expand(() -> {
			var key = groupKey("Group.count", source, field);
			return QuerySpec.typed(macro rails.active_record.GroupRuntime.count($source, $v{key.path}, $v{key.kind}), key.map, field.pos);
		});
		#else
		return macro null;
		#end
	}

	/** `Group.count` for the groups that a typed aggregate predicate selects. **/
	public static macro function countHaving(source:Expr, field:Expr, predicate:Expr):Expr {
		#if macro
		return UserCode.expand(() -> {
			var key = groupKey("Group.countHaving", source, field);
			var model = predicateModel(UserCode.typeof(predicate));
			if (model == null) {
				UserCode.reject("Group.countHaving predicate must be a typed Predicate<TModel>, usually produced by Aggregate.count(...).gt(...).", predicate);
			}
			if (!QueryRefs.sameModel(model, key.model)) {
				Context.error("Group.countHaving predicate refs must belong to the same model as the source.", predicate.pos);
			}
			return QuerySpec.typed(macro rails.active_record.GroupRuntime.countHaving($source, $v{key.path}, $v{key.kind}, $predicate), key.map, field.pos);
		});
		#else
		return macro null;
		#end
	}

	#if macro
	/** The column to group by, with the map type that holds its values. **/
	static function groupKey(label:String, source:Expr, field:Expr):{
		path:String,
		kind:String,
		map:ComplexType,
		model:ClassType
	} {
		var query = new QuerySpec(label, source);
		var column = query.column(field, label + " field refs");
		if (column == null) {
			UserCode.reject(label + " field must be a generated RailsHx model field ref such as Todo.f.status.", field);
		}
		var type = column.valueType;
		var kind = QueryRefs.isNullable(type) ? null : switch (TypeTools.toString(Context.followWithAbstracts(type))) {
			case "String": "string";
			case "Int": "int";
			case _: null;
		}
		if (kind == null) {
			var name = TypeTools.toString(type);
			Context.error(label
				+ " only supports String and Int fields in v1, and enum abstracts of them; unsupported field type: "
				+ name
				+ ". Use Projection.group, which returns typed rows and takes every key type.",
				field.pos);
		}
		return {
			path: column.path,
			kind: kind,
			map: mapType(kind, type),
			model: query.model
		};
	}

	/** `StringMap<Int>` or `IntMap<Int>` for a plain key, and `Map<Status, Int>` for an enum abstract. **/
	static function mapType(kind:String, key:Type):ComplexType {
		return switch (TypeTools.toString(QueryRefs.resolve(key))) {
			case "String": macro :haxe.ds.StringMap<Int>;
			case "Int": macro :haxe.ds.IntMap<Int>;
			case _: TPath({pack: [], name: "Map", params: [TPType(TypeTools.toComplexType(key)), TPType(macro :Int)]});
		}
	}

	static function predicateModel(type:Type):Null<ClassType> {
		return switch (QueryRefs.resolve(type)) {
			case TAbstract(_.get() => {pack: ["rails", "active_record"], name: "Predicate"}, [model]):
				switch (QueryRefs.resolve(model)) {
					case TInst(_.get() => found, _): found;
					case _: null;
				}
			case _: null;
		}
	}
	#end
}
