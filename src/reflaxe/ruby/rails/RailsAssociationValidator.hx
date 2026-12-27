package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;
import rails.macros.RailsDiagnosticCodes;

/**
	Checks the association options that name something on another model.

	`inverseOf`, `source`, and a `@:hasMany`/`@:hasOne` `foreignKey` are strings
	in the metadata, but each one names an association or column of a second
	model. Rails only finds a wrong name at runtime
	(`ActiveRecord::InverseOfAssociationNotFoundError`, a missing-column SQL
	error). This module rejects the wrong name at compile time, at the position
	of the option value.

	A fault that Rails always reports is an error. A fault that Rails does
	not report, such as an inverse that leads to a third model, is warning
	RHX2045: such code compiled in earlier 1.x releases.
	`-D reflaxe_ruby_strict_associations` makes it an error.

	The checks run when the compiler emits the model, not in the model build
	macro. Two models that reference each other are built one inside the other,
	so the build macro of the first sees the second with no fields yet. At
	emission every model is typed and its field metadata is complete.

	Ownership boundary: a missing name is an error only on a Haxe-owned target. An `extern`
	`@:railsModel` class is a contract for a Rails-owned model whose
	associations and columns live in Ruby, so its names are accepted as written.
	The options that only concern the declaring model (`dependent`, `optional`,
	`through`, a `@:belongsTo` `foreignKey`, `className`) are checked by
	`rails.macros.ModelMacro`. `RailsAssociationColumns` checks the options that
	need column types, and polymorphic associations.
**/
class RailsAssociationValidator {
	/** Makes the association warnings (RHX2045) errors. **/
	public static inline final STRICT_DEFINE = "reflaxe_ruby_strict_associations";

	static final associationMetaNames = [":belongsTo", ":hasMany", ":hasOne"];

	/** Model metadata that runs Ruby code in the class body, which can declare associations that Haxe does not see. **/
	static final hiddenDeclarationMeta = [":rubyInclude", ":rubyPrepend", ":rubyExtend", ":railsClassMacro"];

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
			if (inverseOf != null && target != null) {
				checkInverseTarget(model, field, entry.name, target, inverseOf);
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
			if (through != null) {
				checkThroughSource(model, field, entry, fields, through, source);
			}
			RailsAssociationColumns.validate(model, field, entry, target);
			var foreignKey = stringOption(entry, "foreignKey");
			// A @:belongsTo key is a column of the declaring model, which the build
			// macro checks. A through association does not use foreign_key.
			if (foreignKey != null && entry.name != ":belongsTo" && through == null && target != null && isHaxeOwned(target)) {
				requireColumn(target, foreignKey.value, foreignKey.pos, "@" + entry.name + " option foreignKey on " + model.name + "." + field.name);
			}
		}
	}

	/**
		Checks that the inverse association leads back to the declaring model.

		Rails sets the inverse of each loaded record without a type check, so
		`post.author` can become a `Comment`, and only a later call shows it.
		An association that is its own inverse is an error, because Rails raises
		`InverseOfAssociationRecursiveError` when the association is first used.
	**/
	static function checkInverseTarget(model:ClassType, field:ClassField, kind:String, target:ClassType, inverseOf:{value:String, pos:Position}):Void {
		var inverse = findAssociation(target, inverseOf.value);
		if (inverse == null) {
			return;
		}
		var subject = "@" + kind + " option inverseOf on " + model.name + "." + field.name + ' names "' + inverseOf.value + '"';
		if (sameModel(target, model) && inverse.name == field.name) {
			Context.error(subject
				+
				", which is the association itself. Rails raises InverseOfAssociationRecursiveError when it is used. Name the association of the other direction.",
				inverseOf.pos);
			return;
		}
		var back = targetModel(inverse.type);
		if (back == null || leadsTo(back, model)) {
			return;
		}
		var candidates = [
			for (candidate in associationFields(target)) {
				var candidateTarget = targetModel(candidate.type);
				if (candidateTarget != null && leadsTo(candidateTarget, model)) candidate.name;
			}
		];
		report(subject
			+ ", but "
			+ target.name
			+ "."
			+ inverse.name
			+ " leads to "
			+ back.name
			+ ", not back to "
			+ model.name
			+ ". Rails stores the "
			+ model.name
			+ " record there without a check, so a later read of "
			+ target.name
			+ "."
			+ inverse.name
			+ " can give a record of the wrong model. "
			+ (candidates.length == 0 ? "Remove inverseOf, or declare an association on "
				+ target.name
				+ " that leads back to "
				+ model.name
				+ "." : "These associations of "
				+ target.name
				+ " lead back: "
				+ candidates.join(", ")
				+ "."),
			inverseOf.pos);
	}

	/**
		Checks the source association of a `through` association.

		Without `source`, Rails looks on the through model for the singular of
		the association name and then for the name itself
		(`ThroughReflection#source_reflection_names`). It raises
		`HasManyThroughSourceAssociationNotFoundError` when neither exists. The
		app can add inflections that the compiler does not know. An inflection
		keeps the first letter, so a candidate with the same first letter gives
		a warning and not an error.
	**/
	static function checkThroughSource(model:ClassType, field:ClassField, entry:MetadataEntry, fields:Array<ClassField>, through:{value:String, pos:Position},
			source:Null<{value:String, pos:Position}>):Void {
		var throughField = Lambda.find(fields, candidate -> candidate.name == through.value && associationEntry(candidate) != null);
		if (throughField == null) {
			return;
		}
		var subject = "@" + entry.name + " option through on " + model.name + "." + field.name;
		if (RailsAssociationColumns.isPolymorphic(throughField)) {
			Context.error(subject + ' names "' + through.value + '", which is polymorphic. Rails cannot join through a polymorphic association.', through.pos);
			return;
		}
		var throughModel = targetModel(throughField.type);
		if (throughModel == null) {
			return;
		}
		var rubyName = RubyNaming.toMethodName(field.name);
		var singular = RailsInflections.singularize(rubyName);
		var found = source != null ? findAssociation(throughModel, source.value) : findAssociation(throughModel, singular);
		if (found == null && source == null) {
			found = findAssociation(throughModel, rubyName);
		}
		if (found != null) {
			if (RailsAssociationColumns.isPolymorphic(found)) {
				Context.error(subject
					+ " leads to "
					+ throughModel.name
					+ "."
					+ found.name
					+ ", which is polymorphic. Rails needs source_type for it, and RailsHx does not support that option yet. Query "
					+ throughModel.name
					+ " directly.",
					(source ?? through).pos);
			} else {
				checkThroughPlace(model, field, entry, fields, throughField, subject, through.pos);
			}
			return;
		}
		if (source != null || !isHaxeOwned(throughModel) || Lambda.exists(hiddenDeclarationMeta, name -> throughModel.meta.has(name))) {
			checkThroughPlace(model, field, entry, fields, throughField, subject, through.pos);
			return;
		}
		var target = targetModel(field.type);
		var declared = associationFields(throughModel);
		var candidates = [
			for (candidate in declared) {
				var candidateTarget = targetModel(candidate.type);
				if (target != null && candidateTarget != null && leadsTo(candidateTarget, target)) candidate.name;
			}
		];
		var message = subject
			+ " has no source option, so Rails looks for the association "
			+ (singular == rubyName ? "" : singular + " or ")
			+ rubyName
			+ " on "
			+ throughModel.name
			+ ", which does not declare it. "
			+ (candidates.length == 0 ? "Declare the association on " + throughModel.name + "." : 'Add source: "' + candidates[0] + '".')
			+ (declared.length == 0 ? "" : " "
				+ throughModel.name
				+ " declares: "
				+ [for (candidate in declared) candidate.name].join(", ") + ".");
		if (Lambda.exists(candidates, name -> name.charAt(0) == rubyName.charAt(0))) {
			report(message, through.pos);
		} else {
			Context.error(message, through.pos);
		}
	}

	/** What Rails raises for the through association itself, when the association is first used. **/
	static function checkThroughPlace(model:ClassType, field:ClassField, entry:MetadataEntry, fields:Array<ClassField>, throughField:ClassField,
			subject:String, pos:Position):Void {
		if (entry.name == ":hasOne" && associationEntry(throughField).name == ":hasMany") {
			Context.error(subject
				+ ' names "'
				+ throughField.name
				+
				'", which is a @:hasMany. Rails cannot choose one of its records and raises HasOneThroughCantAssociateThroughCollection. Use @:hasMany here, or go through a @:hasOne or a @:belongsTo.',
				pos);
		}
		// The class body declares the associations in the order of the fields.
		if (fields.indexOf(throughField) > fields.indexOf(field)) {
			Context.error(subject
				+ ' names "'
				+ throughField.name
				+ '", which '
				+ model.name
				+ " declares later. Rails raises HasManyThroughOrderError when the association is used. Move the field "
				+ throughField.name
				+ " above "
				+ field.name
				+ ".",
				pos);
		}
	}

	/** Reports RHX2045: a warning, or an error under `reflaxe_ruby_strict_associations`. **/
	public static function report(detail:String, pos:Position):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_ASSOCIATION_MISMATCH) + detail;
		if (Context.defined(STRICT_DEFINE)) {
			Context.error(message, pos);
		} else {
			Context.warning(message + " Define " + STRICT_DEFINE + " to make this an error.", pos);
		}
	}

	/** Whether a record of `found` can be used as `wanted`: the same model, a relative of it, or the interface of a polymorphic association. **/
	static function leadsTo(found:ClassType, wanted:ClassType):Bool {
		return extendsModel(found, wanted)
			|| extendsModel(wanted, found)
			|| (found.isInterface && RailsAssociationColumns.implementsInterface(wanted, found));
	}

	static function extendsModel(child:ClassType, parent:ClassType):Bool {
		var current:Null<ClassType> = child;
		while (current != null) {
			if (sameModel(current, parent)) {
				return true;
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return false;
	}

	public static function sameModel(left:ClassType, right:ClassType):Bool {
		return left.module == right.module && left.name == right.name;
	}

	/** The association fields that `model` declares. A RailsHx model cannot extend another model. **/
	static function associationFields(model:ClassType):Array<ClassField> {
		return [
			for (field in model.fields.get())
				if (associationEntry(field) != null) field
		];
	}

	/** The association of `model` with this Haxe or Ruby name, or null. **/
	public static function findAssociation(model:ClassType, name:String):Null<ClassField> {
		return Lambda.find(associationFields(model), field -> matchesDeclaredName(name, [field.name]));
	}

	public static function requireAssociation(target:ClassType, name:String, pos:Position, subject:String, advice:String):Void {
		var declared = [for (field in associationFields(target)) field.name];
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
	public static function matchesDeclaredName(name:String, declared:Array<String>):Bool {
		var rubyName = RubyNaming.toMethodName(name);
		for (candidate in declared) {
			if (candidate == name || RubyNaming.toMethodName(candidate) == rubyName) {
				return true;
			}
		}
		return false;
	}

	public static function isHaxeOwned(model:ClassType):Bool {
		return !model.isExtern && model.meta.has(":railsModel");
	}

	public static function associationEntry(field:ClassField):Null<MetadataEntry> {
		for (name in associationMetaNames) {
			var entries = field.meta.extract(name);
			if (entries.length > 0) {
				return entries[0];
			}
		}
		return null;
	}

	/** A string-literal option of the association's options object, with its source position. **/
	public static function stringOption(entry:MetadataEntry, name:String):Null<{value:String, pos:Position}> {
		var expr = optionExpr(entry, name);
		return switch (expr == null ? null : expr.expr) {
			case EConst(CString(value, _)): {value: value, pos: expr.pos};
			case _: null;
		}
	}

	/** The value of one option of the association's options object, or null. **/
	public static function optionExpr(entry:MetadataEntry, name:String):Null<Expr> {
		if (entry.params == null || entry.params.length == 0) {
			return null;
		}
		return switch (entry.params[0].expr) {
			case EObjectDecl(options):
				var option = Lambda.find(options, candidate -> candidate.field == name);
				option == null ? null : option.expr;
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
			case TInst(RubyTypeSnapshots.classOf(_) => {pack: ["rails", "active_record"], name: "Relation"}, params):
				params.length == 0 ? null : switch (TypeTools.follow(params[0])) {
					case TInst(ref, _): RubyTypeSnapshots.classOf(ref);
					case _: null;
				}
			case TInst(ref, _):
				RubyTypeSnapshots.classOf(ref);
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
