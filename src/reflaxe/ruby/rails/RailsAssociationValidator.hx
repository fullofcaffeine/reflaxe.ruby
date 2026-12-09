package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;

/**
	Checks the association options that name something on another model.

	`inverseOf`, `source`, and a `@:hasMany`/`@:hasOne` `foreignKey` are strings
	in the metadata, but each one names an association or column of a second
	model. Rails only finds a wrong name at runtime
	(`ActiveRecord::InverseOfAssociationNotFoundError`, a missing-column SQL
	error). This module rejects the wrong name at compile time, at the position
	of the option value.

	The checks run when the compiler emits the model, not in the model build
	macro. Two models that reference each other are built one inside the other,
	so the build macro of the first sees the second with no fields yet. At
	emission every model is typed and its field metadata is complete.

	Ownership boundary: only a Haxe-owned target is checked. An `extern`
	`@:railsModel` class is a contract for a Rails-owned model whose
	associations and columns live in Ruby, so its names are accepted as written.
	The options that only concern the declaring model (`dependent`, `optional`,
	`through`, a `@:belongsTo` `foreignKey`, `className`) are checked by
	`rails.macros.ModelMacro`.
**/
class RailsAssociationValidator {
	static final associationMetaNames = [":belongsTo", ":hasMany", ":hasOne"];

	/** Validates every association that `model` declares. Reports with `Context.error`. **/
	public static function validateModel(model:ClassType):Void {
		var fields = model.fields.get();
		for (field in fields) {
			var entry = associationEntry(field);
			if (entry == null) {
				continue;
			}
			var target = targetModel(field.type);
			var through = stringOption(entry, "through");
			var inverseOf = stringOption(entry, "inverseOf");
			if (inverseOf != null && target != null && isHaxeOwned(target)) {
				requireAssociation(target, inverseOf.value, inverseOf.pos, "@"
					+ entry.name
					+ " option inverseOf on "
					+ model.name
					+ "."
					+ field.name,
					"Use the name of the "
					+ target.name
					+ " association field that points back to "
					+ model.name
					+ ".");
			}
			var source = stringOption(entry, "source");
			if (source != null && through != null) {
				var throughModel = throughTargetModel(fields, through.value);
				if (throughModel != null && isHaxeOwned(throughModel)) {
					requireAssociation(throughModel, source.value, source.pos, "@"
						+ entry.name
						+ " option source on "
						+ model.name
						+ "."
						+ field.name,
						"source names the association on the through model "
						+ throughModel.name
						+ " that leads to the target.");
				}
			}
			var foreignKey = stringOption(entry, "foreignKey");
			// A @:belongsTo key is a column of the declaring model, which the build
			// macro checks. A through association does not use foreign_key.
			if (foreignKey != null && entry.name != ":belongsTo" && through == null && target != null && isHaxeOwned(target)) {
				requireColumn(target, foreignKey.value, foreignKey.pos, "@" + entry.name + " option foreignKey on " + model.name + "." + field.name);
			}
		}
	}

	static function requireAssociation(target:ClassType, name:String, pos:Position, subject:String, advice:String):Void {
		var declared = [
			for (field in target.fields.get())
				if (associationEntry(field) != null) field.name
		];
		if (matchesDeclaredName(name, declared)) {
			return;
		}
		var known = declared.length == 0 ? target.name + " declares no associations." : target.name
			+ " declares: "
			+ declared.join(", ")
			+ ".";
		Context.error(subject + ' names "' + name + '", but ' + target.name + " has no association with that name."
			+ RubyNameSuggestions.hint(name, declared) + " " + known + " " + advice,
			pos);
	}

	static function requireColumn(target:ClassType, name:String, pos:Position, subject:String):Void {
		var declared = [
			for (field in target.fields.get())
				if (field.meta.has(":railsColumn")) field.name
		];
		// A model without @:railsColumn fields does not describe its schema in
		// Haxe, so there is nothing to check the key against.
		if (declared.length == 0 || matchesDeclaredName(name, declared)) {
			return;
		}
		Context.error(subject
			+ ' names "'
			+ name
			+ '", but '
			+ target.name
			+ " has no @:railsColumn field with that name."
			+ RubyNameSuggestions.hint(name, declared)
			+ " The foreign key of a has-many or has-one association is a column of the target model "
			+ target.name
			+ ".",
			pos);
	}

	/** The Haxe field name, or any spelling with the same Ruby name (`userId`, `user_id`). **/
	static function matchesDeclaredName(name:String, declared:Array<String>):Bool {
		var rubyName = RubyNaming.toMethodName(name);
		for (candidate in declared) {
			if (candidate == name || RubyNaming.toMethodName(candidate) == rubyName) {
				return true;
			}
		}
		return false;
	}

	static function isHaxeOwned(model:ClassType):Bool {
		return !model.isExtern && model.meta.has(":railsModel");
	}

	static function associationEntry(field:ClassField):Null<MetadataEntry> {
		for (name in associationMetaNames) {
			var entries = field.meta.extract(name);
			if (entries.length > 0) {
				return entries[0];
			}
		}
		return null;
	}

	/** A string-literal option of the association's options object, with its source position. **/
	static function stringOption(entry:MetadataEntry, name:String):Null<{value:String, pos:Position}> {
		if (entry.params == null || entry.params.length == 0) {
			return null;
		}
		return switch (entry.params[0].expr) {
			case EObjectDecl(options):
				for (option in options) {
					if (option.field == name) {
						switch (option.expr.expr) {
							case EConst(CString(value, _)):
								return {value: value, pos: option.expr.pos};
							case _:
						}
					}
				}
				null;
			case _:
				null;
		}
	}

	/**
		The target model class of an association field type.

		`BelongsTo<Model>` and `HasOne<Model>` are aliases of the model (inside
		`Null<...>` when Rails can return `nil`), so the followed type is the
		model class. `HasMany<Model>` resolves to `Relation<Model, Criteria>`,
		where the model is the first type parameter.
	**/
	public static function targetModel(associationType:Type):Null<ClassType> {
		return switch (TypeTools.follow(associationType)) {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]):
				targetModel(inner);
			case TInst(_.get() => {pack: ["rails", "active_record"], name: "Relation"}, params):
				params.length == 0 ? null : switch (TypeTools.follow(params[0])) {
					case TInst(ref, _): ref.get();
					case _: null;
				}
			case TInst(ref, _):
				ref.get();
			case _:
				null;
		}
	}

	static function throughTargetModel(fields:Array<ClassField>, throughName:String):Null<ClassType> {
		for (field in fields) {
			if (field.name == throughName && associationEntry(field) != null) {
				return targetModel(field.type);
			}
		}
		return null;
	}
}
#end
