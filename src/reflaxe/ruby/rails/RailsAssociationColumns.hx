package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import rails.macros.QueryRefs;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;

/** A column that an association option names: the option, the model that has the column, and the text for messages. **/
private typedef ColumnReference = {
	var owner:ClassType;
	var subject:String;
	var pos:Position;
}

/**
	Checks the association options that depend on columns: `counterCache`,
	`touch`, `primaryKey`, and the two sides of a polymorphic association
	(`polymorphic` and `as`).

	Why: Rails uses these columns only when a row is saved or loaded. A wrong
	counter column is an SQL error on `create`, a wrong key type finds no rows,
	and an `as` name without its counterpart fails at the first query.

	What: each name must be a `@:railsColumn` of the model that Rails reads,
	with a type that fits. Both sides of a polymorphic association must agree.

	How: `RailsAssociationValidator` calls `validate` for each association of an
	emitted model, when every model is typed.

	Boundary: a model without `@:railsColumn` fields does not describe its table
	in Haxe, so nothing about its columns is reported. A Rails-owned (`extern`)
	model that declares columns is checked like an emitted one: these options are
	new in 1.x, and one line on the contract declares a missing column.
**/
class RailsAssociationColumns {
	public static function validate(model:ClassType, field:ClassField, entry:MetadataEntry, target:Null<ClassType>):Void {
		var belongsTo = entry.name == ":belongsTo";
		var as = RailsAssociationValidator.stringOption(entry, "as");
		if (as != null && target != null) {
			checkPolymorphicSides(model, field, entry, target, as);
		}
		checkPrimaryKey(model, field, entry, target);
		// The target of a polymorphic association is an interface. Its `as` side
		// checks the columns of each target model (`checkPolymorphicSides`).
		if (target == null || isPolymorphic(field)) {
			return;
		}
		// `belongs_to` counts in the target; `has_many` reads its own counter.
		checkCounterCache(model, field, entry, belongsTo ? target : model, belongsTo ? model : null, null);
		checkTouch(model, field, entry, target, null);
	}

	/** Whether an association field is `@:belongsTo({polymorphic: true})`. **/
	public static function isPolymorphic(field:ClassField):Bool {
		var entry = RailsAssociationValidator.associationEntry(field);
		return entry != null && RailsAssociationValidator.optionExpr(entry, "polymorphic") != null;
	}

	/** Whether the foreign key of a `@:belongsTo` field holds the `id` of one target table. **/
	public static function referencesId(field:ClassField):Bool {
		var entry = RailsAssociationValidator.associationEntry(field);
		if (entry == null || isPolymorphic(field)) {
			return false;
		}
		var primaryKey = RailsAssociationValidator.optionExpr(entry, "primaryKey");
		return primaryKey == null || primaryKey.expr.match(EConst(CString("id", _)));
	}

	/** Whether an association field has the option `primaryKey`. **/
	public static function namesPrimaryKey(field:ClassField):Bool {
		var entry = RailsAssociationValidator.associationEntry(field);
		return entry != null && RailsAssociationValidator.optionExpr(entry, "primaryKey") != null;
	}

	/** The foreign key of a `@:belongsTo` field as a Haxe name: `foreignKey`, or `<field>Id`. **/
	public static function foreignKeyOf(field:ClassField):String {
		return foreignKeyName(field, RailsAssociationValidator.associationEntry(field));
	}

	/** The `id` column that a model declares, or null. **/
	public static function idColumn(model:ClassType):Null<ClassField> {
		return findColumn(model, "id");
	}

	/** Whether `model` or one of its parents implements `wanted`, directly or through another interface. **/
	public static function implementsInterface(model:ClassType, wanted:ClassType):Bool {
		return RailsAssociationValidator.sameModel(model, wanted)
			|| Lambda.exists(model.interfaces, implemented -> implementsInterface(RubyTypeSnapshots.classOf(implemented.t), wanted))
			|| (model.superClass != null && implementsInterface(RubyTypeSnapshots.classOf(model.superClass.t), wanted));
	}

	/**
		Rejects a polymorphic association in `joins`, `leftJoins`, and `eagerLoad`.

		One SQL join needs one table, so Rails raises `EagerLoadPolymorphicError`.
		`includes` and `preload` load each target model with its own query. A ref
		that is stored in a variable first is not seen here.
	**/
	public static function rejectJoin(method:String, association:TypedExpr):Void {
		var name = switch (method) {
			case "joins" | "leftJoins": method;
			case "left_joins": "leftJoins";
			case "eagerLoad" | "eager_load": "eagerLoad";
			case _: return;
		}
		function visit(expr:TypedExpr):Void {
			switch (expr.expr) {
				case TField(_, FAnon(_.get() => ref)) if (ref.meta.has(":railsPolymorphicAssociation")):
					Context.error(name
						+ " cannot use the polymorphic association "
						+ ref.name
						+ ": its rows are in more than one table, and Rails raises EagerLoadPolymorphicError. Use includes or preload.",
						expr.pos);
				case _:
					TypedExprTools.iter(expr, visit);
			}
		}
		visit(association);
	}

	/** The Ruby name of the association in `whereAssociationIn`. A subquery compares one key, so the ref must be direct. **/
	public static function subqueryKey(association:TypedExpr):String {
		var path = QueryRefs.associations(association);
		if (path == null || path.length != 1) {
			Context.error("whereAssociationIn needs one generated association ref such as Invoice.a.customer, written in the call. "
				+ "For a longer path, use whereAssociationIn again in the related query.",
				association.pos);
		}
		return RubyNaming.toMethodName(path[0].name);
	}

	/** Checks `as` on `model.field` against the `@:belongsTo({polymorphic: true})` that it names on `target`. **/
	static function checkPolymorphicSides(model:ClassType, field:ClassField, entry:MetadataEntry, target:ClassType, as:{value:String, pos:Position}):Void {
		var subject = subjectOf(model, field, entry, "as");
		var other = RailsAssociationValidator.findAssociation(target, as.value);
		if (other == null) {
			if (RailsAssociationValidator.isHaxeOwned(target)) {
				RailsAssociationValidator.requireAssociation(target, as.value, as.pos, subject,
					"as names the @:belongsTo({polymorphic: true}) association of " + target.name + ".");
			}
			return;
		}
		var side = target.name + "." + other.name;
		if (!isPolymorphic(other)) {
			Context.error(subject
				+ ' names "'
				+ as.value
				+ '", but '
				+ side
				+ " is not polymorphic. Declare it as @:belongsTo({polymorphic: true}).", as.pos);
			return;
		}
		var shared = RailsAssociationValidator.targetModel(other.type);
		if (shared != null && !implementsInterface(model, shared)) {
			Context.error(subject + ' names "' + as.value + '", so ' + side + " can be a record of " + model.name + ", but " + model.name
				+ " does not implement " + shared.name + ", the type of that association. Add `implements " + shared.name + "` to " + model.name + ".",
				as.pos);
		}
		var otherEntry = RailsAssociationValidator.associationEntry(other);
		var otherKey = foreignKeyName(other, otherEntry);
		var key = RailsAssociationValidator.stringOption(entry, "foreignKey");
		var keyName = key == null ? RubyNaming.toMethodName(as.value) + "_id" : RubyNaming.toMethodName(key.value);
		if (keyName != RubyNaming.toMethodName(otherKey)) {
			Context.error(subject + " uses the key column " + keyName + ", but " + side + " uses " + RubyNaming.toMethodName(otherKey)
				+ ". Set foreignKey: \"" + otherKey + "\" here too.",
				(key ?? as).pos);
		}
		requireSameType(findColumn(target, otherKey), target, Lambda.find(model.fields.get(), isPrimaryKey), model, subject, as.pos);
		// The columns that the polymorphic side writes are on this model too.
		checkCounterCache(target, other, otherEntry, model, target, as.pos);
		checkTouch(target, other, otherEntry, model, as.pos);
	}

	/**
		Checks `primaryKey`: the column that the foreign key holds, in place of
		`id`. It is on the target of a `belongs_to`, and on the declaring model
		of a `has_many` or a `has_one`.
	**/
	static function checkPrimaryKey(model:ClassType, field:ClassField, entry:MetadataEntry, target:Null<ClassType>):Void {
		var primaryKey = RailsAssociationValidator.stringOption(entry, "primaryKey");
		if (primaryKey == null || target == null) {
			return;
		}
		var belongsTo = entry.name == ":belongsTo";
		var keyOwner = belongsTo ? target : model;
		var foreignOwner = belongsTo ? model : target;
		var subject = subjectOf(model, field, entry, "primaryKey");
		var reference = {owner: keyOwner, subject: subject, pos: primaryKey.pos};
		var column = requireColumn(reference, primaryKey.value, "The primary key of the association is a column of " + keyOwner.name + ".");
		var explicit = RailsAssociationValidator.stringOption(entry, "foreignKey");
		var foreignKey = belongsTo ? foreignKeyName(field, entry) : (explicit != null ? explicit.value : RubyNaming.toMethodName(model.name) + "_id");
		requireSameType(findColumn(foreignOwner, foreignKey), foreignOwner, column, keyOwner, subject, primaryKey.pos);
	}

	/**
		Checks that `counterCache` names an `Int` column of `owner`.

		`counted` is the model whose rows are counted, or null on the `has_many`
		side: Rails derives `todos_count` from the model `Todo` for `belongs_to`,
		and from the association name `todos` for `has_many`. `side` is the
		position of the `as` option when the check belongs to it.
	**/
	static function checkCounterCache(model:ClassType, field:ClassField, entry:MetadataEntry, owner:ClassType, counted:Null<ClassType>,
			side:Null<Position>):Void {
		var option = RailsAssociationValidator.optionExpr(entry, "counterCache");
		if (option == null) {
			return;
		}
		var explicit = RailsAssociationValidator.stringOption(entry, "counterCache");
		var derived = counted == null ? RubyNaming.toMethodName(field.name) : RailsInflections.pluralize(RubyNaming.toMethodName(counted.name));
		var name = explicit != null ? explicit.value : derived + "_count";
		var reference = {owner: owner, subject: subjectOf(model, field, entry, "counterCache"), pos: side ?? option.pos};
		var advice = "Declare `@:railsColumn({defaultValue: 0}) public var "
			+ haxeName(name)
			+ ":Int;` on "
			+ owner.name
			+ (explicit != null ? "." : ", or write the name of its counter column in place of true.");
		var column = requireColumn(reference, name, advice);
		if (column != null && baseTypeName(column.type) != "Int") {
			Context.error(reference.subject + " uses the column " + owner.name + "." + column.name + ", which must be an Int, but is "
				+ TypeTools.toString(column.type) + ".",
				reference.pos);
		}
	}

	/**
		Checks that `touch` updates a date or time column of `owner`.

		`touch: true` updates `updated_at`. Rails does nothing when the table has
		no such column, so a model that declares neither `@:railsTimestamps` nor
		the column gives a warning.
	**/
	static function checkTouch(model:ClassType, field:ClassField, entry:MetadataEntry, owner:ClassType, side:Null<Position>):Void {
		var option = RailsAssociationValidator.optionExpr(entry, "touch");
		if (option == null) {
			return;
		}
		var reference = {owner: owner, subject: subjectOf(model, field, entry, "touch"), pos: side ?? option.pos};
		var name = RailsAssociationValidator.stringOption(entry, "touch");
		if (name == null) {
			var timestamped = owner.meta.has(":railsTimestamps")
				|| findColumn(owner, "updated_at") != null
				|| findColumn(owner, "updated_on") != null;
			if (!timestamped && columnNames(owner).length > 0) {
				RailsAssociationValidator.report(reference.subject
					+ " updates updated_at of "
					+ owner.name
					+ ", but "
					+ owner.name
					+ " declares neither @:railsTimestamps nor that column. Rails does nothing when the table has no updated_at. Add @:railsTimestamps to "
					+ owner.name
					+ ", or name the column to update.",
					reference.pos);
			}
			return;
		}
		var column = requireColumn(reference, name.value, "touch writes the current time to a column of " + owner.name + ".");
		if (column != null && ["Int", "Float", "Bool", "String"].indexOf(baseTypeName(column.type)) >= 0) {
			Context.error(reference.subject + " uses the column " + owner.name + "." + column.name + ", which must be a date or time, but is "
				+ TypeTools.toString(column.type) + ".",
				reference.pos);
		}
	}

	static function requireSameType(foreignKey:Null<ClassField>, foreignOwner:ClassType, primaryKey:Null<ClassField>, keyOwner:ClassType, subject:String,
			pos:Position):Void {
		if (foreignKey == null || primaryKey == null) {
			return;
		}
		var foreignType = baseTypeName(foreignKey.type);
		var primaryType = baseTypeName(primaryKey.type);
		if (foreignType != primaryType) {
			Context.error(subject + " compares " + foreignOwner.name + "." + foreignKey.name + ":" + foreignType + " with " + keyOwner.name + "."
				+ primaryKey.name + ":" + primaryType + ". The two columns must have the same type.",
				pos);
		}
	}

	/** The column `name` of the referenced model. Null after an error, or when the model declares no columns. **/
	static function requireColumn(reference:ColumnReference, name:String, advice:String):Null<ClassField> {
		var column = findColumn(reference.owner, name);
		var declared = columnNames(reference.owner);
		if (column == null && declared.length > 0) {
			Context.error(reference.subject + ' names "' + name + '", but ' + reference.owner.name + " has no @:railsColumn field with that name."
				+ RubyNameSuggestions.hint(name, declared) + " " + advice,
				reference.pos);
		}
		return column;
	}

	static function findColumn(model:ClassType, name:String):Null<ClassField> {
		return Lambda.find(model.fields.get(), field -> field.meta.has(":railsColumn")
			&& RailsAssociationValidator.matchesDeclaredName(name, [field.name]));
	}

	static function columnNames(model:ClassType):Array<String> {
		return [
			for (field in model.fields.get())
				if (field.meta.has(":railsColumn")) field.name
		];
	}

	public static function isPrimaryKey(field:ClassField):Bool {
		return Lambda.exists(field.meta.extract(":railsColumn"), entry -> {
			var option = RailsAssociationValidator.optionExpr(entry, "primaryKey");
			option != null
			&& option.expr.match(EConst(CIdent("true")));
		});
	}

	/** The foreign key of a `belongs_to` as a Haxe name: `foreignKey`, or `<field>Id`. **/
	static function foreignKeyName(field:ClassField, entry:MetadataEntry):String {
		var explicit = RailsAssociationValidator.stringOption(entry, "foreignKey");
		return explicit != null ? explicit.value : field.name + "Id";
	}

	/** The type that the database compares: `Int` for `Int`, `Null<Int>`, and `abstract UserId(Int)`. **/
	public static function baseTypeName(type:Type):String {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]): baseTypeName(inner);
			case followed: TypeTools.toString(Context.followWithAbstracts(followed));
		}
	}

	static function haxeName(name:String):String {
		var parts = name.split("_");
		return parts.shift() + [for (part in parts) part.charAt(0).toUpperCase() + part.substr(1)].join("");
	}

	static function subjectOf(model:ClassType, field:ClassField, entry:MetadataEntry, option:String):String {
		return "@" + entry.name + " option " + option + " on " + model.name + "." + field.name;
	}
}
#end
