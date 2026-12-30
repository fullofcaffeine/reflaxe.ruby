package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsColumnTypes;

/** An association that a structure reads, with the ones that lead to it. **/
private typedef JsonPath = Array<{model:ClassType, name:String}>;

/** One structure to fill: `outer` has the names of the structures around it. **/
private typedef JsonTarget = {
	final name:String;
	final type:Type;
	final outer:Array<String>;

	/** True inside a list whose query already loads the associations. **/
	final loaded:Bool;
}

/**
	`asJson(todo, TodoJson)` of `ControllerDsl`: a structure with values of a record.

	Why: `render json: todo` in Rails sends every column, and `only: [:titel]`
	drops a misspelled name without a word. Here the typedef is the list of the
	fields, and a Haxe client can use the same one.

	How: the macro writes the object literal that an author would write, one
	field of the typedef after the other. A list becomes a `map`, and the macro
	adds `includes` for each association in it, so there is no query for each row.

	Boundary: only the names in the typedef reach the client. A value that is no
	column, association or method of the model needs a hand-written literal.
**/
class RecordJson {
	public static function asJson(source:Expr, type:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(type, "type:Expr", [source]);
		if (unfinished != null) {
			return unfinished;
		}
		if (EditorRequest.atCursor(type)) {
			return type;
		}
		return UserCode.expand(() -> expand(source, type, null));
	}

	/** Keep the projection and eager loading identical to asJson, even for nested associations. **/
	public static function jsonPage(source:Expr, type:Null<Expr>, options:Null<Expr>):Expr {
		var unfinished = EditorRequest.unfinishedCall(options, "type and page options", [source, type]);
		if (unfinished != null) {
			return unfinished;
		}
		if (EditorRequest.atCursor(type)) {
			return type;
		}
		return UserCode.expand(() -> expand(source, type, options));
	}

	/** The name of a variable for one record: `lineItem` for `LineItem`, and `record` for a model such as `Package`, whose name is a keyword. **/
	public static function variableName(model:ClassType):String {
		var name = model.name.charAt(0).toLowerCase() + model.name.substr(1);
		return try {
			Context.parse("var " + name, model.pos);
			name;
		} catch (_:haxe.macro.Expr.Error)
			"record";
	}

	static function expand(source:Expr, type:Expr, options:Null<Expr>):Expr {
		var sourceType = UserCode.typeof(source);
		var written = options == null ? typePath(type, "asJson",
			"asJson(todo, TodoJson)") : typePath(type, "jsonPage", "jsonPage(todos, TodoJson, {page: null, perPage: 20})");
		var target = try Context.typeof(macro(null : $written)) catch (error:haxe.macro.Expr.Error) Context.error(error.message, type.pos);
		var pos = type.pos;
		var record = modelOf(sourceType);
		var relation = listOf(sourceType, "rails.active_record.Relation");
		if (options != null && relation == null) {
			fail("jsonPage needs an ordered relation. Give it the query before toArray() so the database can limit the rows.", source.pos);
		}
		var array = listOf(sourceType, "Array");
		var model = record ?? relation ?? array;
		if (model == null) {
			Context.error("asJson takes a record, a relation, or an array of records, and this is " + TypeTools.toString(sourceType) + ".", source.pos);
		}
		var result = if (options != null) macro :rails.action_controller.JsonPage<$written> else if (record == null) macro :Array<$written> else written;
		if (EditorRequest.active()) {
			if (options != null) {
				return macro @:pos(pos) {
					($options : rails.action_controller.JsonPagination.PageOptions);
					(null : $result);
				};
			}
			return macro @:pos(pos) (null : $result);
		}
		var problem = JsonValues.problem(target, true);
		if (problem != null) {
			Context.error(problem, pos);
		}
		var json:JsonTarget = {
			name: TypeNames.pathOf(type),
			type: target,
			outer: [],
			loaded: record == null
		};
		if (record != null) {
			// A call would run again for each field.
			if (TypeNames.pathOf(source) != null) {
				return macro @:pos(pos) (${object(source, model, json, pos)} : $result);
			}
			var name = variableName(model);
			return macro @:pos(pos) {
				final $name = $source;
				(${object(macro @:pos(pos) $i{name}, model, json, pos)} : $result);
			};
		}
		var paths = associations(model, json, pos);
		if (array != null && paths.length > 0) {
			fail("Each record of the array would load `"
				+ paths[0].map(step -> step.name)
					.join(".") + "` with a query of its own. Give asJson the relation without toArray(), and it loads them for all records together.",
				source.pos);
		}
		var query = withAssociations(source, paths, pos);
		if (options != null) {
			var row = object(macro @:pos(pos) record, model, json, pos);
			return macro @:pos(pos) (rails.action_controller.JsonPagination.read($query, $options, record -> ($row : $written)) : $result);
		}
		return macro @:pos(pos) (${list(query, model, json, pos)} : $result);
	}

	static function list(source:Expr, model:ClassType, target:JsonTarget, pos:Position):Expr {
		var name = variableName(model);
		return macro @:pos(pos) [
			for ($i{name} in $source)
				${object(macro @:pos(pos) $i{name}, model, target, pos)}
		];
	}

	static function object(record:Expr, model:ClassType, target:JsonTarget, pos:Position):Expr {
		return {
			expr: EObjectDecl([
				for (field in fieldsOf(target, pos))
					{field: field.name, expr: value(record, model, field, target, pos)}
			]),
			pos: pos
		};
	}

	/** The value of one field: a column, a method, or the structure of an association. **/
	static function value(record:Expr, model:ClassType, field:ClassField, target:JsonTarget, pos:Position):Expr {
		var member = memberOf(model, field, target, pos);
		var name = member.name;
		var read = macro @:pos(pos) $record.$name;
		var type = member.type;
		switch (Context.follow(type)) {
			case TFun([], result):
				read = macro @:pos(pos) $read();
				type = result;
			case _:
		}
		var column = member.meta.has(":railsColumn") ? RailsColumnTypes.info(member, _ -> "") : null;
		var nullable = QueryRefs.isNullable(type) || (column != null && column.nullable);
		var place = target.name + "." + field.name;
		if (nullable && !QueryRefs.isNullable(field.type)) {
			fail(place + " cannot be null, and " + model.name + "." + name + " can. Write `var ?" + field.name + "`, or the type Null<"
				+ TypeTools.toString(field.type) + ">.",
				pos);
		}
		var related = QueryRefs.associationModel(member);
		if (related != null) {
			var inner = associationTarget(member, field, target, pos);
			if (isList(member)) {
				var rows = target.loaded ? read : withAssociations(read, associations(related, inner, pos), pos);
				return list(rows, related, inner, pos);
			}
			var row = object(read, related, inner, pos);
			return nullable ? macro @:pos(pos) ($read == null ? null : $row) : row;
		}
		var found = QueryRefs.withoutNull(type);
		var wanted = QueryRefs.withoutNull(field.type);
		if (Context.follow(wanted).match(TInst(_.toString() => "String", _))) {
			switch (Context.follow(found)) {
				case TInst(_.get().module => "ruby.Date", _):
					return convert(nullable ? "nullableDate" : "date", read, pos);
				case TInst(_.get().module => "ruby.Time" | "rails.active_support.TimeWithZone", _):
					return convert(nullable ? "nullableTime" : "time", read, pos);
				case _:
			}
		}
		if (!Context.unify(found, wanted)) {
			fail(place
				+ " is "
				+ TypeTools.toString(wanted)
				+ ", and "
				+ model.name
				+ "."
				+ name
				+ " is "
				+ TypeTools.toString(found)
				+ ".", pos);
		}
		var isDecimal = column != null && (column.railsType == "decimal" || column.railsType == "numeric");
		return isDecimal ? convert(nullable ? "nullableNumber" : "number", read, pos) : read;
	}

	static function convert(name:String, value:Expr, pos:Position):Expr {
		return macro @:pos(pos) rails.active_record.ColumnJson.$name($value);
	}

	/** The structure that `field` gives for the records of an association. **/
	static function associationTarget(member:ClassField, field:ClassField, target:JsonTarget, pos:Position):JsonTarget {
		var place = target.name + "." + field.name;
		var type = QueryRefs.withoutNull(field.type);
		if (isList(member)) {
			switch (Context.follow(type)) {
				case TInst(_.toString() => "Array", [item]):
					type = item;
				case _:
					fail(place + " is " + TypeTools.toString(type) + ", and " + member.name + " has many records. Write an Array of a structure.", pos);
			}
		}
		if (!Context.follow(type).match(TAnonymous(_))) {
			fail(place
				+ " is "
				+ TypeTools.toString(type)
				+ ", and "
				+ member.name
				+ " is an association. Write a structure with the fields that the client needs.",
				pos);
		}
		var name = TypeTools.toString(type);
		if (target.outer.contains(name)) {
			fail(place
				+ " has the type "
				+ name
				+ ", which is around it, so the JSON has no end. Give the inner records a type with fewer fields.", pos);
		}
		return {
			name: type.match(TType(_, _)) ? name.split(".").pop() : place,
			type: type,
			outer: target.outer.concat([name]),
			loaded: target.loaded
		};
	}

	/** The associations that `target` reads, each with the ones around it. An outer one is not in the list when it has inner ones. **/
	static function associations(model:ClassType, target:JsonTarget, pos:Position):Array<JsonPath> {
		var paths:Array<JsonPath> = [];
		for (field in fieldsOf(target, pos)) {
			var member = memberOf(model, field, target, pos);
			var related = QueryRefs.associationModel(member);
			if (related != null) {
				var step = {model: model, name: member.name};
				var inner = associations(related, associationTarget(member, field, target, pos), pos);
				paths = paths.concat(inner.length == 0 ? [[step]] : inner.map(path -> [step].concat(path)));
			}
		}
		return paths;
	}

	static function withAssociations(relation:Expr, paths:Array<JsonPath>, pos:Position):Expr {
		for (path in paths) {
			var refs = [
				for (step in path) {
					var parts = step.model.module.split(".");
					if (parts[parts.length - 1] != step.model.name) {
						parts.push(step.model.name);
					}
					haxe.macro.MacroStringTools.toFieldExpr(parts.concat(["a", step.name]), pos);
				}
			];
			var ref = refs.pop();
			while (refs.length > 0) {
				ref = macro @:pos(pos) rails.active_record.Association.nested(${refs.pop()}, $ref);
			}
			relation = macro @:pos(pos) $relation.includes($ref);
		}
		return relation;
	}

	/** The column, association or method for `field`. An API with Ruby names can write `due_on` for `dueOn`. **/
	static function memberOf(model:ClassType, field:ClassField, target:JsonTarget, pos:Position):ClassField {
		var members = membersOf(model);
		var found = Lambda.find(members,
			member -> member.name == field.name) ?? Lambda.find(members, member -> RubyNaming.toMethodName(member.name) == field.name);
		if (found == null) {
			var names = [for (member in members) if (!member.kind.match(FMethod(_))) member.name];
			if (field.name == "id") {
				// Rails has this column, but only the app knows its type.
				fail(target.name
					+ ".id: "
					+ model.name
					+ " does not declare its primary key. Add it to the model: @:railsColumn({primaryKey: true, dbType: \"bigint\"}) public var id:Int;",
					pos);
			}
			fail(target.name
				+ "."
				+ field.name
				+ ": "
				+ model.name
				+ " has no column, association or method \""
				+ field.name
				+ "\"."
				+ RubyNameSuggestions.hint(field.name, [for (member in members) member.name])
				+ " It has "
				+ names.join(", ")
				+ ".",
				pos);
		}
		return found;
	}

	/** The public members that the app declares, without `save` and the other methods of Rails. **/
	static function membersOf(model:ClassType):Array<ClassField> {
		var parent = model.superClass?.t.get();
		var own = [
			for (member in model.fields.get())
				if (member.isPublic && !member.meta.has(":noCompletion") && !isValidation(member) && takesNoArgument(member)) member
		];
		return parent == null || parent.pack[0] == "rails" ? own : own.concat(membersOf(parent));
	}

	static function isValidation(member:ClassField):Bool {
		return member.meta.has(":validates");
	}

	static function takesNoArgument(member:ClassField):Bool {
		return !member.kind.match(FMethod(_)) || Context.follow(member.type).match(TFun([], _));
	}

	static function isList(member:ClassField):Bool {
		return member.meta.has(":hasMany");
	}

	/** The fields in the order of the typedef. Haxe gives them in another one. **/
	public static function inSourceOrder(fields:Array<ClassField>):Array<ClassField> {
		var ordered = [for (field in fields) {field: field, place: Context.getPosInfos(field.pos)}];
		ordered.sort((left, right) -> left.place.file == right.place.file ? left.place.min
			- right.place.min : Reflect.compare(left.place.file, right.place.file));
		return [for (entry in ordered) entry.field];
	}

	/** The fields in the order of their declaration. Haxe does not keep that order. **/
	static function fieldsOf(target:JsonTarget, pos:Position):Array<ClassField> {
		return switch (Context.follow(target.type)) {
			case TAnonymous(_.get().fields => fields):
				inSourceOrder(fields);
			case _:
				fail(target.name + " is not a structure. Write a typedef with the fields that the client needs.", pos);
		}
	}

	static function modelOf(type:Type):Null<ClassType> {
		return switch (Context.follow(type)) {
			case TInst(_.get() => owner, _) if (JsonValues.isModel(owner)): owner;
			case _: null;
		}
	}

	static function listOf(type:Type, module:String):Null<ClassType> {
		return switch (Context.follow(type)) {
			case TInst(_.get() => owner, params) if (owner.module == module && params.length > 0): modelOf(params[0]);
			case _: null;
		}
	}

	/** The type that `TodoJson` or `shared.TodoJson` names. `caller` and `example` are for the message. **/
	public static function typePath(type:Expr, caller:String, example:String):ComplexType {
		var path = TypeNames.pathOf(type);
		if (path == null) {
			Context.error(caller + " takes the name of a structure type, for example " + example + ".", type.pos);
		}
		var parts = path.split(".");
		var name = parts.pop();
		return parts.length > 0
			&& ~/^[A-Z]/.match(parts[parts.length - 1]) ? TPath({name: parts.pop(), pack: parts, sub: name}) : TPath({pack: parts, name: name});
	}

	static function fail<T>(message:String, pos:Position):T {
		return Context.error(RailsDiagnosticCodes.tag(RailsDiagnosticCodes.JSON_FIELD) + message, pos);
	}
}
#end
