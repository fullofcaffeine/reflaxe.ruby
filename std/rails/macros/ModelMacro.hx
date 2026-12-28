package rails.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.TypeTools;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.TypingWarnings;
import reflaxe.macros.UserCode;
import reflaxe.ruby.compiler.RubyStageTimes;
import reflaxe.ruby.naming.RubyNameSuggestions;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.rails.RailsArtifactNamespace;
import sys.FileSystem;
import sys.io.File;

class ModelMacro {
	/** `-D reflaxe_ruby_stage_times` times this macro as its own section; without the define this is a plain call. **/
	public static function build():Array<Field> {
		return RubyStageTimes.measure(RubyStageSection.RailsModelBuild, () -> {
			var path = typePath(Context.getLocalClass().get());
			var fields = EditorRequest.declare(buildFields);
			unfinished.remove(path);
			return fields;
		});
	}

	/**
		The models whose build macro runs at this moment, with the fields that the
		author wrote.

		Why: two models that name each other are normal in Rails (`Board` has many
		cards, `Card` belongs to a board). The macro of the second one starts inside
		the macro of the first one, and Haxe gives the first class no fields until
		its macro returns. The second model reads them here.

		`build` removes the entry of a finished model. After an error it stays, and
		Haxe starts each compile with an empty map, also in the compile server.
	**/
	static final unfinished:Map<String, UnfinishedModel> = [];

	static function typePath(type:haxe.macro.Type.BaseType):String {
		return type.pack.concat([type.name]).join(".");
	}

	static function buildFields():Array<Field> {
		var fields = Context.getBuildFields();
		var cls = Context.getLocalClass().get();
		ModelBroadcasts.validateClass(cls);
		inferUntypedColumnTypes(fields);
		unfinished.set(typePath(cls), {fields: fields.copy(), scope: localTypeScope(cls)});
		var pos = Context.currentPos();
		var selfType:ComplexType = TPath({pack: cls.pack, name: cls.name});
		var nullableSelf:ComplexType = TPath({pack: [], name: "Null", params: [TPType(selfType)]});
		var criteriaType = criteriaComplexType(fields);
		if (criteriaType == null) {
			criteriaType = undeclaredCriteriaType(cls.name, cls.pos);
		}
		// Create/build/update accept model attributes, not arbitrary Dynamic hashes.
		// Reuse the schema-derived optional column shape without association-only
		// query fields so @:rubyKwargs remains a truthful, toolable ABI contract.
		var attributesType = withNestedAttributes(criteriaComplexTypeForFields(fields, false, true), fields, typePath(cls));
		var hasTypedAttributes = hasTypedModelAttributes(fields);

		// An `extern` model is a typed contract for a model that Rails owns: see
		// `validateRailsOwnedModel`. The check runs first, so a user who declares
		// something that needs an emitted model gets the mode diagnostic, not a
		// later one about metadata details.
		EditorRequest.check(() -> {
			if (cls.isExtern) {
				validateRailsOwnedModel(fields, cls.name, railsOwnedModelPath(cls.pack, cls.name));
				RailsOwnedModelClassMacros.check(cls);
			}
			validateModelMetadata(fields);
			ModelDeclarationChecks.check(cls, fields);
		});
		// A name such as `@:native("Bill")` keeps the key of the Haxe name, as it always did. A namespace changes the key in Rails too.
		var rubyPath = RubyNativePath.identity(cls, "models");
		var paramKeyOwner:{pack:Array<String>, name:String} = rubyPath.pack.length > 0 ? rubyPath : cls;
		addModelFieldRefs(fields, selfType, paramKeyOwner.pack, paramKeyOwner.name, pos);
		addModelAssociationRefs(fields, selfType, pos);
		addModelAttachmentRefs(fields, selfType, pos);
		addCriteriaOrPredicateStub(fields, "where", criteriaType, selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addCriteriaOrPredicateStub(fields, "whereNot", criteriaType, selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addPlainStub(fields, "whereExpr", predicateComplexType(selfType), relationComplexType(selfType, criteriaType, pos), "predicate", pos);
		addPlainStub(fields, "whereNotExpr", predicateComplexType(selfType), relationComplexType(selfType, criteriaType, pos), "predicate", pos);
		addPlainStub(fields, "whereSql", sqlComplexType(selfType, "SqlWhere"), relationComplexType(selfType, criteriaType, pos), "fragment", pos);
		addPlainStub(fields, "whereNotSql", sqlComplexType(selfType, "SqlWhere"), relationComplexType(selfType, criteriaType, pos), "fragment", pos);
		addFieldArrayPredicateStub(fields, "whereIn", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addFieldArrayPredicateStub(fields, "whereNotIn", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addFieldRangePredicateStub(fields, "whereBetween", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addFieldRangePredicateStub(fields, "whereNotBetween", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		for (name in [
			"whereGt",
			"whereGte",
			"whereLt",
			"whereLte",
			"whereNotGt",
			"whereNotGte",
			"whereNotLt",
			"whereNotLte"
		]) {
			addFieldValuePredicateStub(fields, name, selfType, relationComplexType(selfType, criteriaType, pos), pos);
		}
		addNullableFieldPredicateStub(fields, "whereNull", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addNullableFieldPredicateStub(fields, "whereNotNull", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addStub(fields, "rewhere", criteriaType, relationComplexType(selfType, criteriaType, pos), pos, true);
		addPlainStub(fields, "order", orderComplexType(selfType), relationComplexType(selfType, criteriaType, pos), "order", pos);
		addPlainStub(fields, "reorder", orderComplexType(selfType), relationComplexType(selfType, criteriaType, pos), "order", pos);
		addPlainStub(fields, "orderSql", sqlComplexType(selfType, "SqlOrder"), relationComplexType(selfType, criteriaType, pos), "fragment", pos);
		addPlainStub(fields, "reorderSql", sqlComplexType(selfType, "SqlOrder"), relationComplexType(selfType, criteriaType, pos), "fragment", pos);
		addAssociationStub(fields, "includes", "includes", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addAssociationStub(fields, "preload", "preload", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addAssociationStub(fields, "joins", "joins", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addAssociationStub(fields, "eagerLoad", "eager_load", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addAssociationStub(fields, "leftJoins", "left_joins", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addAssociationInStub(fields, selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addNoArgNativeStub(fields, "strictLoading", "strict_loading", relationComplexType(selfType, criteriaType, pos), pos);
		addPlainStub(fields, "offset", macro :Int, relationComplexType(selfType, criteriaType, pos), "count", pos);
		addNoArgStub(fields, "all", relationComplexType(selfType, criteriaType, pos), pos);
		addNoArgStub(fields, "distinct", relationComplexType(selfType, criteriaType, pos), pos);
		addNoArgStub(fields, "none", relationComplexType(selfType, criteriaType, pos), pos);
		addLockStub(fields, selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addNoArgNativeStub(fields, "reverseOrder", "reverse_order", relationComplexType(selfType, criteriaType, pos), pos);
		addNoArgNativeStub(fields, "readOnly", "readonly", relationComplexType(selfType, criteriaType, pos), pos);
		addFieldRelationStub(fields, "select", selfType, relationComplexType(selfType, criteriaType, pos), pos);
		addFindStub(fields, selfType, pos);
		addStub(fields, "findBy", criteriaType, nullableSelf, pos, true);
		addOptionalStub(fields, "exists", criteriaType, macro :Bool, "criteria", "exists?", pos);
		addNoArgStub(fields, "count", macro :Int, pos);
		if (hasTypedAttributes) {
			addStub(fields, "create", attributesType, selfType, pos, true, selfType);
			addStub(fields, "createBang", attributesType, selfType, pos, true, selfType);
			addStub(fields, "build", attributesType, selfType, pos, true, selfType);
			addInstanceStub(fields, "update", attributesType, macro :Bool, "attrs", pos, true, selfType);
		}
		addNoArgInstanceStub(fields, "destroy", "destroy", macro :Bool, pos);
		// Raises when a `before_destroy` callback stops it. `destroy` returns false then.
		addNoArgInstanceStub(fields, "destroyBang", "destroy!", macro :Void, pos);
		addNoArgStub(fields, "first", nullableSelf, pos);
		addNoArgStub(fields, "last", nullableSelf, pos);
		addPluckStub(fields, selfType, pos);
		addFieldProjectionStub(fields, "minimum", selfType, nullableGenericComplexType("TValue"), pos);
		addFieldProjectionStub(fields, "maximum", selfType, nullableGenericComplexType("TValue"), pos);
		addNumericFieldProjectionStub(fields, "sum", selfType, macro :Int, macro :Float, pos);
		addNumericFieldProjectionStub(fields, "average", selfType, macro :Null<Float>, macro :Null<Float>, pos);
		addTransactionStub(fields, pos);
		addTypedColumnCount(fields, pos);
		// Last: the steps above read the association field types as written.
		applyAssociationReaderTypes(fields);
		if (cls.isExtern) {
			eraseRailsOwnedModelBodies(fields);
		}
		return fields;
	}

	/**
		Metadata that only has an effect when RailsHx emits the model class.

		Each entry lowers to a Rails class macro or a method in the generated
		`app/models/*.rb`. A Rails-owned model (`extern` + `@:railsModel`) emits no
		Ruby, so the declaration would be silently ignored. It is rejected instead.
	**/
	static final emittedModelOnlyMetadata = [
		":validates" => "a validation",
		":validate" => "a validation",
		":railsEnum" => "an enum declaration",
		":acceptsNestedAttributes" => "nested attributes",
		":broadcastsRefreshes" => "a broadcast",
		":railsScope" => "a scope",
		":railsDefaultScope" => "a default scope",
		":railsCallback" => "a callback",
		":beforeValidation" => "a callback",
		":afterValidation" => "a callback",
		":beforeSave" => "a callback",
		":afterSave" => "a callback",
		":beforeCreate" => "a callback",
		":afterCreate" => "a callback",
		":beforeUpdate" => "a callback",
		":afterUpdate" => "a callback",
		":beforeDestroy" => "a callback",
		":afterDestroy" => "a callback",
		":afterCommit" => "a callback",
		":afterRollback" => "a callback"
	];

	/**
		The file that Rails loads the Rails-owned model from, which the
		diagnostics name: `app/models/billing/invoice.rb` for
		`models.billing.Invoice` (`Billing::Invoice`). The packages below `models`
		are the Rails namespace, by the same rule as an emitted model's path.
	**/
	static function railsOwnedModelPath(pack:Array<String>, className:String):String {
		return RailsArtifactNamespace.outputPath(pack, "models", className);
	}

	/**
		Checks the Rails-owned model mode: `@:railsModel extern class Post`.

		Why: an existing Rails app keeps `app/models/post.rb`. Haxe code still needs
		the typed columns, `Post.f.*` refs, `Relation<Post>` queries, and association
		refs. Haxe `extern` already means "this class exists in the target; Haxe only
		declares its shape", and the compiler emits nothing for an extern class, so
		the mode needs no RailsHx-only marker.

		What: columns and associations are declared as for an emitted model, and
		methods that the Ruby class defines are declared as signatures. Anything
		that would need RailsHx to write the Ruby class is a compile error that
		names the mode and the two ways out. Haxe itself only warns about a method
		body in an extern class, and would drop the body without a word.
	**/
	static function validateRailsOwnedModel(fields:Array<Field>, className:String, rubyPath:String):Void {
		var mode = className
			+ " is a Rails-owned model (`extern` with @:railsModel): RailsHx emits no Ruby for it and "
			+ rubyPath
			+ " stays the source of truth.";
		var wayOut = " To let RailsHx own and emit the model instead, remove `extern`.";
		for (field in fields) {
			if (field.meta != null) {
				for (meta in field.meta) {
					var what = emittedModelOnlyMetadata.get(meta.name);
					if (what != null && !(meta.name == NestedAttributes.META && NestedAttributes.isExternal(meta))) {
						UserCode.fail(mode + " @" + meta.name + " on " + field.name + " declares " + what
							+ " that only an emitted model can carry. Declare it in " + rubyPath + "." + wayOut,
							meta.pos);
					}
				}
			}
			// `inline` members are expanded at the Haxe call site, so they need no
			// Ruby method and are allowed to carry an expression.
			if (hasAccess(field, AInline)) {
				continue;
			}
			switch (field.kind) {
				case FFun(fn) if (fn.expr != null):
					UserCode.fail(mode
						+ " The method "
						+ field.name
						+ " has a body, which would never run. Declare only the signature (`public function "
						+ field.name
						+ "(...):T;`) for a method that "
						+ rubyPath
						+ " defines."
						+ wayOut,
						field.pos);
				case FVar(_, expr) | FProp(_, _, _, expr) if (expr != null):
					UserCode.fail(mode
						+ " The field "
						+ field.name
						+ " has an initial value, which would never be assigned. Declare only its type."
						+ wayOut,
						field.pos);
				case _:
			}
		}
	}

	/**
		Turns the generated stubs into extern declarations.

		The stubs normally carry a placeholder body (`return cast null`) and the
		ref objects (`f`, `fields`, `a`, `associations`, `attachments`) carry a
		value, because a normal class needs them to type. Haxe rejects both in an
		extern class. The compiler never reads those bodies or values: calls lower
		from the field metadata (`@:native`, `@:rubyKwargs`, `@:railsField`).
	**/
	static function eraseRailsOwnedModelBodies(fields:Array<Field>):Void {
		for (field in fields) {
			if (hasAccess(field, AInline)) {
				continue;
			}
			switch (field.kind) {
				case FFun(fn):
					fn.expr = null;
				case FVar(type, expr) if (expr != null):
					field.kind = FVar(type, null);
				case _:
			}
		}
	}

	/**
		Metadata for the ref tables that this macro adds (`fields`, `f`,
		`associations`, `a`, `attachments`).

		The tables exist for typing and completion only: the compiler lowers
		`Todo.f.title` from the `@:railsField` metadata and never reads the
		value. `@:rubyNoEmit` on the static tells model emission to skip it, so
		that a static variable that the author declares can be emitted as a
		class-level accessor without these tables next to it.
	**/
	static function compileTimeOnlyStaticMeta(pos:Position):Metadata {
		return [{name: ":rubyNoEmit", pos: pos}];
	}

	static function addModelFieldRefs(fields:Array<Field>, selfType:ComplexType, pack:Array<String>, className:String, pos:Position):Void {
		var paramKey = "railsParamKey";
		// The value is Rails' `param_key` (`billing_invoice` for
		// `models.billing.Invoice`): `form_with`, `requirePermit` and
		// `RequestParams.model` all read it from here. A model that declares its
		// own `railsParamKey` keeps it.
		if (!hasFieldNamed(fields, paramKey)) {
			var paramKeyType:ComplexType = TPath({
				pack: ["rails", "active_record"],
				name: "ModelKey",
				params: [TPType(selfType)]
			});
			fields.push({
				name: paramKey,
				access: [APublic, AStatic, AInline, AFinal],
				kind: FVar(paramKeyType, macro rails.active_record.ModelKey.named($v{RailsArtifactNamespace.paramKey(pack, className)})),
				pos: pos
			});
		}
		var columnFields = [for (field in fields.copy()) if (isRailsColumn(field)) field];
		if (columnFields.length > 0) {
			addFieldsObject(fields, "fields", columnFields, selfType, pos);
			addFieldsObject(fields, "f", columnFields, selfType, pos);
		}
		for (field in columnFields) {
			if (!isRailsColumn(field)) {
				continue;
			}
			var refName = field.name + "Field";
			if (hasFieldNamed(fields, refName)) {
				continue;
			}
			var refType = modelFieldRefComplexType(selfType, fieldValueType(field));
			fields.push({
				name: refName,
				access: [APublic, AStatic, AInline, AFinal],
				kind: FVar(refType, modelFieldRefConstructorExpr(field.name, fieldValueType(field))),
				meta: [
					{
						name: ":railsField",
						params: [macro $v{field.name}],
						pos: pos
					}
				],
				pos: EditorRequest.namePosition(field)
			});
		}
	}

	static function addModelAssociationRefs(fields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		var associationFields = [for (field in fields.copy()) if (isRailsAssociation(field)) field];
		if (associationFields.length == 0) {
			return;
		}
		addAssociationsObject(fields, "associations", associationFields, selfType, pos);
		addAssociationsObject(fields, "a", associationFields, selfType, pos);
	}

	static function addModelAttachmentRefs(fields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		var attachmentFields = [for (field in fields.copy()) if (isRailsAttachment(field)) field];
		if (attachmentFields.length == 0) {
			return;
		}
		addAttachmentsObject(fields, "attachments", attachmentFields, selfType, pos);
	}

	static function addAttachmentsObject(fields:Array<Field>, name:String, attachmentFields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var objectFields:Array<Field> = [];
		var values:Array<ObjectField> = [];
		for (field in attachmentFields) {
			var refType = attachmentComplexType(field, selfType);
			objectFields.push({
				name: field.name,
				access: [],
				kind: FVar(refType, null),
				meta: [
					{name: ":railsAttachment", params: [macro $v{field.name}], pos: pos},
					{name: ":railsAttachmentKind", params: [macro $v{attachmentKind(field)}], pos: pos}
				],
				pos: EditorRequest.namePosition(field)
			});
			values.push({
				field: field.name,
				expr: attachmentConstructorExpr(field)
			});
		}
		fields.push({
			name: name,
			access: [APublic, AStatic, AFinal],
			kind: FVar(TAnonymous(objectFields), {expr: EObjectDecl(values), pos: pos}),
			meta: compileTimeOnlyStaticMeta(pos),
			pos: pos
		});
	}

	static function addAssociationsObject(fields:Array<Field>, name:String, associationFields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var objectFields:Array<Field> = [];
		var values:Array<ObjectField> = [];
		for (field in associationFields) {
			var targetType = associationTargetType(field);
			var assocType = associationComplexType(selfType, targetType);
			var refMeta:Metadata = [{name: ":railsAssociation", params: [macro $v{field.name}], pos: pos}];
			if (isPolymorphicBelongsTo(field)) {
				refMeta.push({name: ":railsPolymorphicAssociation", params: [], pos: pos});
			}
			objectFields.push({
				name: field.name,
				access: [],
				kind: FVar(assocType, null),
				meta: refMeta,
				pos: EditorRequest.namePosition(field)
			});
			values.push({
				field: field.name,
				expr: macro rails.active_record.Association.named($v{field.name})
			});
		}
		fields.push({
			name: name,
			access: [APublic, AStatic, AFinal],
			kind: FVar(TAnonymous(objectFields), {expr: EObjectDecl(values), pos: pos}),
			meta: compileTimeOnlyStaticMeta(pos),
			pos: pos
		});
	}

	static function addFieldsObject(fields:Array<Field>, name:String, columnFields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var objectFields:Array<Field> = [];
		var values:Array<ObjectField> = [];
		for (field in columnFields) {
			var fieldType = modelFieldRefComplexType(selfType, fieldValueType(field));
			objectFields.push({
				name: field.name,
				access: [],
				kind: FVar(fieldType, null),
				meta: [{name: ":railsField", params: [macro $v{field.name}], pos: pos}],
				pos: EditorRequest.namePosition(field)
			});
			values.push({
				field: field.name,
				expr: modelFieldRefConstructorExpr(field.name, fieldValueType(field))
			});
		}
		fields.push({
			name: name,
			access: [APublic, AStatic, AFinal],
			kind: FVar(TAnonymous(objectFields), {expr: EObjectDecl(values), pos: pos}),
			meta: compileTimeOnlyStaticMeta(pos),
			pos: pos
		});
	}

	static function typedFieldComplexType(selfType:ComplexType, fieldType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Field",
			params: [TPType(selfType), TPType(fieldType)]
		});
	}

	static function nullableFieldComplexType(selfType:ComplexType, innerType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "NullableField",
			params: [TPType(selfType), TPType(innerType)]
		});
	}

	static function modelFieldRefComplexType(selfType:ComplexType, fieldType:ComplexType):ComplexType {
		var innerType = nullableInnerComplexType(fieldType);
		return innerType == null ? typedFieldComplexType(selfType, fieldType) : nullableFieldComplexType(selfType, innerType);
	}

	static function modelFieldRefConstructorExpr(name:String, fieldType:ComplexType):Expr {
		return
			nullableInnerComplexType(fieldType) == null ? macro rails.active_record.Field.named($v{name}) : macro rails.active_record.NullableField.named($v{name});
	}

	/**
		Validates the model metadata before any typed member is generated.

		Every mistake is reported with `UserCode.fail` at the user's own source:
		the metadata entry, the offending metadata argument, or the field. Haxe
		then prints `models/Todo.hx:12: characters 14-21 : message`, which an
		editor or a coding agent can jump to. Any other `throw` from a build macro
		prints an "Uncaught exception" stack trace that starts in this file.
		`fail` ends the build macro, so the code after each call only runs for valid input.
	**/
	static function validateModelMetadata(fields:Array<Field>):Void {
		for (field in fields) {
			if (field.meta == null) {
				continue;
			}
			for (meta in field.meta) {
				switch (meta.name) {
					case ":railsColumn":
						if (!isVarField(field)) {
							UserCode.fail("@:railsColumn can only be used on model fields. Move it to a `public var` field.", meta.pos);
						}
						validateColumnOptions(field, meta);
					case ":railsExternalAttribute":
						if (!isVarField(field) || !hasAccess(field, APublic) || hasAccess(field, AStatic)) {
							UserCode.fail("@:railsExternalAttribute can only be used on a public instance model field.", meta.pos);
						}
						if (meta.params != null && meta.params.length != 0) {
							UserCode.fail("@:railsExternalAttribute does not accept arguments; use @:native for a different Ruby attribute name.",
								meta.params[0].pos);
						}
						if (isRailsColumn(field) || isRailsAssociation(field)) {
							UserCode.fail("@:railsExternalAttribute cannot also be a Rails column or association. Remove one of the two metadata entries.",
								meta.pos);
						}
						if (!fieldHasPreciseType(field)) {
							UserCode.fail("@:railsExternalAttribute requires a precise field type. Declare the field type, and do not use Dynamic.", field.pos);
						}
					case ":belongsTo" | ":hasMany" | ":hasOne":
						if (!isVarField(field)) {
							UserCode.fail("@" + meta.name + " can only be used on model fields. Move it to a `public var` field.", meta.pos);
						}
						validateAssociationOptions(field, meta, fields);
					case NestedAttributes.META:
						NestedAttributes.validate(field, meta, associationMetaName(field), isPolymorphicBelongsTo(field), fields, associationTargetType(field));
					case ModelBroadcasts.META:
						ModelBroadcasts.validateField(field, meta, associationMetaName(field));
					case ":hasOneAttached" | ":hasManyAttached":
						if (!isVarField(field)) {
							UserCode.fail("@" + meta.name + " can only be used on model fields. Move it to a `public var` field.", meta.pos);
						}
						validateAttachmentType(field, meta.name);
					case ":railsEnum":
						if (!isVarField(field)) {
							UserCode.fail("@:railsEnum can only be used on model fields. Move it to a `public var` field.", meta.pos);
						}
						if (!isRailsColumn(field)) {
							UserCode.fail("@:railsEnum requires the same field to be marked @:railsColumn. Add @:railsColumn to this field.", meta.pos);
						}
						// A `String`/`Int` field keeps the 1.x literal mapping. Any other
						// field type must be an enum abstract: `ModelEnumMacro` reads the
						// values from the type and rewrites the metadata to that mapping.
						if (ModelEnumMacro.isAbstractBacked(field)) {
							ModelEnumMacro.normalize(field, meta);
						} else {
							validateEnumMetadata(field, meta);
						}
					case ":validates":
						if (!isVarField(field)) {
							UserCode.fail("@:validates can only be used on model fields. Declare a `public var titleValidation:rails.ActiveRecord.Validation<String>;` field.",
								meta.pos);
						}
						if (!hasValidValidationArgs(meta.params)) {
							UserCode.fail("@:validates expects an options object, or a field name followed by an options object. Write @:validates({presence: true}) or @:validates(\"title\", {presence: true}).",
								meta.pos);
						}
						validateValidationMetadata(field, fields, meta);
					case ":validate" | ":beforeValidation" | ":afterValidation" | ":beforeSave" | ":afterSave" | ":beforeCreate" | ":afterCreate" |
						":beforeUpdate" | ":afterUpdate" | ":beforeDestroy" | ":afterDestroy" | ":afterCommit" | ":afterRollback" | ":railsCallback":
						validateCallbackMetadata(field, meta);
					case _:
				}
			}
		}
		validateAssociationMetadata(fields);
	}

	static function validateAssociationMetadata(fields:Array<Field>):Void {
		for (field in fields) {
			if (!isRailsAssociation(field)) {
				continue;
			}
			var associationMeta = associationMetaName(field);
			var target = associationTargetType(field);
			if (isPolymorphicBelongsTo(field)) {
				validatePolymorphicBelongsTo(field, target, fields);
				continue;
			}
			validateAssociationTarget(field, target, associationMeta);
			if (associationMeta == ":belongsTo") {
				validateBelongsToForeignKey(field, fields);
			}
		}
	}

	static function associationMetaName(field:Field):String {
		if (field.meta == null) {
			return "";
		}
		for (meta in field.meta) {
			switch (meta.name) {
				case ":belongsTo" | ":hasMany" | ":hasOne":
					return meta.name;
				case _:
			}
		}
		return "";
	}

	static function associationMeta(field:Field):Null<MetadataEntry> {
		if (field.meta == null) {
			return null;
		}
		for (meta in field.meta) {
			switch (meta.name) {
				case ":belongsTo" | ":hasMany" | ":hasOne":
					return meta;
				case _:
			}
		}
		return null;
	}

	static function associationStringOption(meta:Null<MetadataEntry>, name:String):Null<String> {
		var expr = associationOptionExpr(meta, name);
		return expr != null && isStringExpr(expr) ? stringExprValue(expr) : null;
	}

	/** The value expression of one association option, kept for its source position. **/
	static function associationOptionExpr(meta:Null<MetadataEntry>, name:String):Null<Expr> {
		if (meta == null || meta.params == null || meta.params.length == 0) {
			return null;
		}
		return switch (meta.params[0].expr) {
			case EObjectDecl(options):
				for (option in options) {
					if (option.field == name) {
						return option.expr;
					}
				}
				null;
			case _:
				null;
		}
	}

	static function validateAssociationTarget(field:Field, target:ComplexType, associationMeta:String):Void {
		// The target is the type parameter of the field type, which carries no
		// position of its own, so these diagnostics point at the field.
		switch (target) {
			case TPath(path) if (path.name != "Dynamic"):
				var fullName = path.pack.concat([path.name]).join(".");
				var type = TypeNames.find(fullName);
				if (type == null) {
					// Haxe types the field after this macro and reports the name itself.
					return;
				}
				switch (Context.follow(type)) {
					case TInst(ref, _):
						var cls = ref.get();
						var resolvedName = cls.pack.concat([cls.name]).join(".");
						if (cls.meta == null || !cls.meta.has(":railsModel")) {
							UserCode.fail("@"
								+ associationMeta
								+ " target "
								+ resolvedName
								+
								" must be a @:railsModel class. Add @:railsModel(\"table_name\") to it, or declare an extern @:railsModel contract for a Rails-owned model.",
								field.pos);
						}
					case _:
						UserCode.fail("@" + associationMeta + " target " + fullName + " must resolve to a class.", field.pos);
				}
			case _:
				UserCode.fail("@"
					+ associationMeta
					+
					" must specify a concrete @:railsModel target type. Type the field as rails.ActiveRecord.BelongsTo<Model>, HasMany<Model>, or HasOne<Model>.",
					field.pos);
		}
	}

	/** Whether the field is `@:belongsTo({polymorphic: true})`: one association with several target models. **/
	static function isPolymorphicBelongsTo(field:Field):Bool {
		return associationOptionExpr(associationMeta(field), "polymorphic") != null;
	}

	/**
		Checks `@:belongsTo({polymorphic: true})` in the declaring model.

		The target type is an interface that each target model implements. So
		`comment.commentable = user` compiles only when `User` implements it,
		and a reader gives the members that all targets share. Rails stores the
		row in two columns: `<field>Id` (or `foreignKey`) and `<field>Type`.
	**/
	static function validatePolymorphicBelongsTo(field:Field, target:ComplexType, fields:Array<Field>):Void {
		var isInterface = switch (target) {
			case TPath(path) if (path.name != "Dynamic"): var type = TypeNames.find(path.pack.concat([path.name])
					.join(".")); // Haxe types the field after this macro and reports an unknown name itself.
				type == null || Context.follow(type).match(TInst(_.get() => {isInterface: true}, _));
			case _: false;
		}
		if (!isInterface) {
			UserCode.fail("@:belongsTo({polymorphic: true}) field "
				+ field.name
				+
				" must have an interface as its target type. Declare an interface with the members that the target models share, add `implements` to each target model, and type the field as rails.ActiveRecord.BelongsTo<ThatInterface>.",
				field.pos);
		}
		requireBelongsToForeignKey(field, fields);
		var typeName = field.name + "Type";
		var typeColumn = findFieldNamed(fields, typeName);
		if (typeColumn == null || !isRailsColumn(typeColumn) || complexTypeName(fieldValueType(typeColumn)) != "String") {
			UserCode.fail("@:belongsTo({polymorphic: true}) field "
				+ field.name
				+ " requires a String @:railsColumn named "
				+ typeName
				+ ", where Rails stores the class of the target. Declare `@:railsColumn public var "
				+ typeName
				+ ":String;` on this model.",
				typeColumn != null ? typeColumn.pos : associationMeta(field).pos);
		}
	}

	static function requireBelongsToForeignKey(field:Field, fields:Array<Field>):Field {
		var foreignKeyName = belongsToForeignKeyName(field);
		var foreignKey = findFieldNamed(fields, foreignKeyName);
		var meta = associationMeta(field);
		if (foreignKey == null || !isRailsColumn(foreignKey)) {
			var explicit = associationOptionExpr(meta, "foreignKey");
			UserCode.fail(missingBelongsToForeignKeyMessage(field, fields, foreignKeyName),
				explicit != null ? explicit.pos : (meta != null ? meta.pos : field.pos));
		}
		return foreignKey;
	}

	static function validateBelongsToForeignKey(field:Field, fields:Array<Field>):Void {
		var foreignKeyName = belongsToForeignKeyName(field);
		var foreignKey = requireBelongsToForeignKey(field, fields);
		// `primaryKey` names the column of the target that the key holds, so the
		// key has the type of that column: see `RailsAssociationColumns`.
		if (associationOptionExpr(associationMeta(field), "primaryKey") != null) {
			return;
		}
		if (complexTypeName(fieldValueType(foreignKey)) != "Int") {
			UserCode.fail("@:belongsTo foreign key "
				+ foreignKeyName
				+ " must be Int for the current RailsHx association validator. Declare it as `public var "
				+ foreignKeyName
				+
				":Int;` (or Null<Int> for an optional association). If the target model has a key of another type, name that key, for example primaryKey: \"id\".",
				foreignKey.pos);
		}
	}

	static function missingBelongsToForeignKeyMessage(field:Field, fields:Array<Field>, foreignKeyName:String):String {
		var columns = [for (candidate in fields) if (isRailsColumn(candidate)) candidate.name];
		return "@:belongsTo field "
			+ field.name
			+ " requires a @:railsColumn foreign key named "
			+ foreignKeyName
			+ "."
			+ RubyNameSuggestions.hint(foreignKeyName, columns)
			+ " Declare `@:railsColumn public var "
			+ foreignKeyName
			+ ":Int;` on this model, or set foreignKey to an existing column field.";
	}

	static function validateAssociationOptions(field:Field, meta:MetadataEntry, fields:Array<Field>):Void {
		if (meta.params == null || meta.params.length == 0) {
			return;
		}
		if (meta.params.length != 1) {
			UserCode.fail("@" + meta.name + " expects zero arguments or one options object.", meta.params[1].pos);
		}
		switch (meta.params[0].expr) {
			case EObjectDecl(options):
				for (option in options) {
					switch (option.field) {
						case "dependent":
							validateDependentOption(meta.name, option.expr);
						case "optional":
							if (meta.name != ":belongsTo") {
								UserCode.fail("@:association option optional is only valid for @:belongsTo. Remove it from @" + meta.name + ".",
									option.expr.pos);
							}
							if (!isBoolExpr(option.expr)) {
								UserCode.fail('@:association option optional must be a Bool literal.', option.expr.pos);
							}
						case "foreignKey":
							if (!isStringExpr(option.expr)) {
								UserCode.fail('@:association option foreignKey must be a String literal.', option.expr.pos);
							}
							validateForeignKeyOption(field, meta.name, fields, option.expr);
						case "inverseOf":
							// The name is checked against the target model's associations by
							// reflaxe.ruby.rails.RailsAssociationValidator when the model is
							// emitted, because the target is not always built at this point.
							if (!isStringExpr(option.expr)) {
								UserCode.fail('@:association option inverseOf must be a String literal.', option.expr.pos);
							}
						case "className":
							if (!isStringExpr(option.expr)) {
								UserCode.fail('@:association option className must be a String literal.', option.expr.pos);
							}
							validateClassNameOption(option.expr);
						case "through":
							if (meta.name == ":belongsTo") {
								UserCode.fail('@:association option through is not valid for @:belongsTo. Rails supports through only on has_many and has_one.',
									option.expr.pos);
							}
							if (!isStringExpr(option.expr)) {
								UserCode.fail('@:association option through must be a String literal.', option.expr.pos);
							}
							validateThroughOption(field, fields, option.expr);
						case "source":
							if (meta.name == ":belongsTo") {
								UserCode.fail('@:association option source is not valid for @:belongsTo. Rails supports source only on a through association.',
									option.expr.pos);
							}
							if (!isStringExpr(option.expr)) {
								UserCode.fail('@:association option source must be a String literal.', option.expr.pos);
							}
						case name if (ModelAssociationOptions.names.indexOf(name) >= 0):
							ModelAssociationOptions.validate(meta.name, option);
						case _:
							UserCode.fail("@:association unknown option "
								+ option.field
								+ "."
								+ RubyNameSuggestions.hint(option.field, associationOptionNames)
								+ " Supported options: "
								+ associationOptionNames.join(", ")
								+ ".",
								option.expr.pos);
					}
				}
				ModelAssociationOptions.validateTogether(options);
			case _:
				UserCode.fail("@" + meta.name + " expects an options object, for example @" + meta.name + "({inverseOf: \"name\"}).", meta.params[0].pos);
		}
	}

	static final associationOptionNames = [
		"dependent",
		"optional",
		"foreignKey",
		"inverseOf",
		"className",
		"through",
		"source"
	].concat(ModelAssociationOptions.names);
	static final dependentValues = ["destroy", "deleteAll", "nullify", "restrictWithError", "restrictWithException"];

	static function validateDependentOption(associationMeta:String, expr:Expr):Void {
		if (associationMeta == ":belongsTo") {
			UserCode.fail('@:association option dependent is not valid for @:belongsTo. Declare it on the @:hasMany or @:hasOne side.', expr.pos);
		}
		if (!isStringExpr(expr)) {
			UserCode.fail('@:association option dependent must be a String literal.', expr.pos);
		}
		var value = stringExprValue(expr);
		if (dependentValues.indexOf(value) < 0) {
			UserCode.fail("@:association option dependent has unsupported value " + value + "." + RubyNameSuggestions.hint(value, dependentValues)
				+ " Supported values: " + dependentValues.join(", ") + ".",
				expr.pos);
		}
	}

	/**
		`className` becomes Rails `class_name:`, which Rails resolves with
		`constantize` at runtime. The named class can be Rails-owned, so only the
		shape is checked: a Ruby constant path such as `User` or `Billing::Invoice`.
	**/
	static function validateClassNameOption(expr:Expr):Void {
		var value = stringExprValue(expr);
		if (!~/^(::)?[A-Z][A-Za-z0-9_]*(::[A-Z][A-Za-z0-9_]*)*$/.match(value)) {
			UserCode.fail("@:association option className must be a Ruby constant path such as \"User\" or \"Billing::Invoice\", but is \"" + value + "\".",
				expr.pos);
		}
	}

	static function validateThroughOption(field:Field, fields:Array<Field>, throughExpr:Expr):Void {
		var throughName = stringExprValue(throughExpr);
		var through = findFieldNamed(fields, throughName);
		if (through == null || !isRailsAssociation(through)) {
			var associations = [
				for (candidate in fields)
					if (isRailsAssociation(candidate) && candidate.name != field.name) candidate.name
			];
			UserCode.fail("@:association through option on "
				+ field.name
				+ " must reference a model association named "
				+ throughName
				+ "."
				+ RubyNameSuggestions.hint(throughName, associations)
				+ " Declare that @:hasMany or @:hasOne association on this model first.",
				throughExpr.pos);
		}
		if (through.name == field.name) {
			UserCode.fail("@:association through option on " + field.name + " cannot reference itself.", throughExpr.pos);
		}
	}

	static function validateForeignKeyOption(field:Field, associationMeta:String, fields:Array<Field>, foreignKeyExpr:Expr):Void {
		// A has-many or has-one key is a column of the target model, which
		// RailsAssociationValidator checks when the model is emitted.
		if (associationMeta != ":belongsTo") {
			return;
		}
		var foreignKeyName = stringExprValue(foreignKeyExpr);
		var foreignKey = findFieldNamed(fields, foreignKeyName);
		if (foreignKey == null || !isRailsColumn(foreignKey)) {
			UserCode.fail(missingBelongsToForeignKeyMessage(field, fields, foreignKeyName), foreignKeyExpr.pos);
		}
	}

	static function belongsToForeignKeyName(field:Field):String {
		var explicit = associationStringOption(associationMeta(field), "foreignKey");
		return explicit == null ? field.name + "Id" : explicit;
	}

	static function validateValidationMetadata(field:Field, fields:Array<Field>, meta:MetadataEntry):Void {
		var targetName = validationTargetName(field, meta);
		var targetField = findRailsColumnByHaxeOrRubyName(fields, targetName);
		// An explicit target is the first metadata argument. An inferred target
		// comes from the field name, so the field is the place to fix.
		var explicitTarget = meta.params != null && meta.params.length > 1;
		if (targetField == null) {
			var columns = [for (candidate in fields) if (isRailsColumn(candidate)) candidate.name];
			var advice = explicitTarget ? " Pass the name of a @:railsColumn field of this model." : " The target comes from the field name "
				+ field.name
				+ ": name the field <column>Validation, or pass the column explicitly as @:validates(\"column\", {...}).";
			UserCode.fail("@:validates target "
				+ targetName
				+ " must match a @:railsColumn field."
				+ RubyNameSuggestions.hint(targetName, columns)
				+ advice,
				explicitTarget ? meta.params[0].pos : field.pos);
		}
		var validationType = validationValueType(field);
		var targetType = fieldValueType(targetField);
		if (complexTypeName(validationType) != "Dynamic" && complexTypeName(validationType) != complexTypeName(targetType)) {
			UserCode.fail("@:validates field "
				+ field.name
				+ " must use Validation<"
				+ complexTypeName(targetType)
				+ "> for target "
				+ targetField.name
				+ ".",
				field.pos);
		}
		validateValidationOptions(validationOptionsExpr(meta.params));
	}

	static function validateCallbackMetadata(field:Field, meta:MetadataEntry):Void {
		if (!isFuncField(field)) {
			UserCode.fail("@" + meta.name + " can only be used on model methods.", meta.pos);
		}
		switch (field.kind) {
			case FFun(fn):
				if (fn.args != null && fn.args.length > 0) {
					UserCode.fail("@"
						+ meta.name
						+ " callback methods must not declare arguments. Rails calls a model callback without arguments.", field.pos);
				}
			case _:
		}
		if (field.name == "new") {
			UserCode.fail("@" + meta.name + " cannot be used on model constructors. Put the callback on a separate instance method.", meta.pos);
		}
		if (hasAccess(field, AStatic)) {
			UserCode.fail("@" + meta.name + " callback methods must be instance methods. Remove `static`.", field.pos);
		}
		var callbackName = callbackRubyName(meta);
		if (meta.name == ":railsCallback" && !isAllowedCallbackName(callbackName)) {
			UserCode.fail("@:railsCallback unknown callback "
				+ callbackName
				+ "."
				+ RubyNameSuggestions.hint(callbackName, callbackRubyNames)
				+ " Supported callbacks: "
				+ callbackRubyNames.join(", ")
				+ ".",
				meta.params[0].pos);
		}
	}

	// `after_initialize` runs for a new record and for a loaded row, so it is
	// where code from a model constructor belongs: RailsHx refuses a
	// constructor body (RHX2028). It has no shorthand metadata; write
	// @:railsCallback("after_initialize").
	static final callbackRubyNames = [
		"before_validation",
		"after_validation",
		"before_save",
		"after_save",
		"before_create",
		"after_create",
		"before_update",
		"after_update",
		"before_destroy",
		"after_destroy",
		"after_commit",
		"after_create_commit",
		"after_update_commit",
		"after_destroy_commit",
		"after_save_commit",
		"after_rollback",
		"after_initialize"
	];

	static function callbackRubyName(meta:MetadataEntry):String {
		return switch (meta.name) {
			case ":validate": "validate";
			case ":beforeValidation": "before_validation";
			case ":afterValidation": "after_validation";
			case ":beforeSave": "before_save";
			case ":afterSave": "after_save";
			case ":beforeCreate": "before_create";
			case ":afterCreate": "after_create";
			case ":beforeUpdate": "before_update";
			case ":afterUpdate": "after_update";
			case ":beforeDestroy": "before_destroy";
			case ":afterDestroy": "after_destroy";
			case ":afterCommit": "after_commit";
			case ":afterRollback": "after_rollback";
			case ":railsCallback":
				if (meta.params == null || meta.params.length != 1 || !isStringExpr(meta.params[0])) {
					UserCode.fail('@:railsCallback expects one Rails callback name string, for example @:railsCallback("after_commit").', meta.pos);
				}
				stringExprValue(meta.params[0]);
			case _:
				"";
		}
	}

	static function isAllowedCallbackName(name:String):Bool {
		return callbackRubyNames.indexOf(name) >= 0;
	}

	static function validateEnumMetadata(field:Field, meta:MetadataEntry):Void {
		var params = meta.params;
		if (params == null || params.length != 1) {
			UserCode.fail("@:railsEnum expects one options object, for example @:railsEnum({open: \"open\", done: \"done\"}).", meta.pos);
		}
		var enumValueKind = "";
		switch (params[0].expr) {
			case EObjectDecl(options):
				if (options.length == 0) {
					UserCode.fail("@:railsEnum expects at least one enum value.", params[0].pos);
				}
				for (option in options) {
					var currentKind = switch (option.expr.expr) {
						case EConst(CString(_, _)): "String";
						case EConst(CInt(_, _)): "Int";
						case _:
							UserCode.fail("@:railsEnum value " + option.field + " must be a String or Int literal.", option.expr.pos);
							"";
					}
					if (enumValueKind == "") {
						enumValueKind = currentKind;
					} else if (enumValueKind != currentKind) {
						UserCode.fail("@:railsEnum values must all use the same literal type.", option.expr.pos);
					}
				}
			case _:
				UserCode.fail("@:railsEnum expects one options object, for example @:railsEnum({open: \"open\", done: \"done\"}).", params[0].pos);
		}
		var fieldType = fieldTypeName(field);
		if (fieldType != enumValueKind) {
			UserCode.fail("@:railsEnum " + field.name + " values are " + enumValueKind + " literals, so the field must be " + enumValueKind + ".", field.pos);
		}
	}

	static function validationTargetName(field:Field, meta:MetadataEntry):String {
		if (meta.params != null && meta.params.length > 1) {
			return stringExprValue(meta.params[0]);
		}
		var suffix = "Validation";
		if (StringTools.endsWith(field.name, suffix) && field.name.length > suffix.length) {
			return field.name.substr(0, field.name.length - suffix.length);
		}
		return field.name;
	}

	static final validationOptionNames = [
		"presence",
		"uniqueness",
		"absence",
		"acceptance",
		"confirmation",
		"length",
		"format",
		"inclusion",
		"exclusion",
		"numericality",
		"allowBlank",
		"allowNil",
		"message",
		"on",
		"if",
		"unless",
		"strict"
	];

	static function validateValidationOptions(expr:Expr):Void {
		switch (expr.expr) {
			case EObjectDecl(options):
				for (option in options) {
					switch (option.field) {
						case "presence" | "uniqueness" | "absence" | "acceptance" | "confirmation":
							if (!isBoolExpr(option.expr) && !isObjectExpr(option.expr)) {
								UserCode.fail("@:validates option " + option.field + " must be a Bool literal or an options object.", option.expr.pos);
							}
							validateMetadataLiteralValue(option.expr, "@:validates option " + option.field);
						case "length" | "format" | "inclusion" | "exclusion" | "numericality":
							if (!isObjectExpr(option.expr)) {
								UserCode.fail("@:validates option " + option.field + " must be an options object.", option.expr.pos);
							}
							validateMetadataLiteralValue(option.expr, "@:validates option " + option.field);
						case "allowBlank" | "allowNil":
							if (!isBoolExpr(option.expr)) {
								UserCode.fail("@:validates option " + option.field + " must be a Bool literal.", option.expr.pos);
							}
						case "message" | "on" | "if" | "unless":
							if (!isStringExpr(option.expr)) {
								UserCode.fail("@:validates option " + option.field + " must be a String literal.", option.expr.pos);
							}
						case "strict":
							if (!isBoolExpr(option.expr) && !isStringExpr(option.expr)) {
								UserCode.fail("@:validates option strict must be a Bool or String literal.", option.expr.pos);
							}
						case _:
							UserCode.fail("@:validates unknown option "
								+ option.field
								+ "."
								+ RubyNameSuggestions.hint(option.field, validationOptionNames)
								+ " Supported options: "
								+ validationOptionNames.join(", ")
								+ ".",
								option.expr.pos);
					}
				}
			case _:
				UserCode.fail("@:validates expects an options object, for example @:validates({presence: true}).", expr.pos);
		}
	}

	static function validateMetadataLiteralValue(expr:Expr, label:String):Void {
		switch (expr.expr) {
			case EConst(CIdent("true" | "false" | "null")):
			case EConst(CString(_, _)) | EConst(CInt(_, _)) | EConst(CFloat(_, _)):
			case EConst(CRegexp(_, options)):
				// Rails validation metadata can lower Haxe regex literals to Ruby regexes,
				// but only the shared case-insensitive flag has matching semantics here.
				if (options != null && options != "" && options != "i") {
					UserCode.fail(label + " regex literal only supports the Ruby-compatible i flag.", expr.pos);
				}
			case EArrayDecl(values):
				for (value in values) {
					validateMetadataLiteralValue(value, label);
				}
			case EObjectDecl(options):
				for (option in options) {
					validateMetadataLiteralValue(option.expr, label + "." + option.field);
				}
			case _:
				UserCode.fail(label
					+ " must contain only literal metadata values. Metadata is read at compile time, so a variable or call cannot be used here.",
					expr.pos);
		}
	}

	static final columnOptionNames = [
		"nullable",
		"primaryKey",
		"index",
		"unique",
		"defaultValue",
		"dbType",
		"precision",
		"scale"
	];

	static function validateColumnOptions(field:Field, meta:MetadataEntry):Void {
		var params = meta.params;
		if (params == null || params.length == 0) {
			return;
		}
		if (params.length > 1) {
			UserCode.fail("@:railsColumn expects zero arguments or one options object.", params[1].pos);
		}
		switch (params[0].expr) {
			case EObjectDecl(options):
				for (option in options) {
					switch (option.field) {
						case "nullable" | "primaryKey" | "index" | "unique":
							if (!isBoolExpr(option.expr)) {
								UserCode.fail("@:railsColumn option " + option.field + " must be a Bool literal.", option.expr.pos);
							}
						case "defaultValue":
							validateDefaultValue(field, option.expr);
						case "dbType":
							if (!isStringExpr(option.expr)) {
								UserCode.fail("@:railsColumn option dbType must be a String literal.", option.expr.pos);
							}
						case "precision":
							if (!isPositiveIntExpr(option.expr)) {
								UserCode.fail("@:railsColumn option precision must be a positive Int literal.", option.expr.pos);
							}
						case "scale":
							if (!isNonNegativeIntExpr(option.expr)) {
								UserCode.fail("@:railsColumn option scale must be a non-negative Int literal.", option.expr.pos);
							}
						case _:
							UserCode.fail("@:railsColumn unknown option "
								+ option.field
								+ "."
								+ RubyNameSuggestions.hint(option.field, columnOptionNames)
								+ " Supported options: "
								+ columnOptionNames.join(", ")
								+ ".",
								option.expr.pos);
					}
				}
			case _:
				UserCode.fail("@:railsColumn expects an options object, for example @:railsColumn({nullable: true}).", params[0].pos);
		}
	}

	static function validateDefaultValue(field:Field, expr:Expr):Void {
		var fieldType = fieldTypeName(field);
		switch (fieldType) {
			case "String":
				if (!isStringExpr(expr)) {
					UserCode.fail("@:railsColumn defaultValue for String fields must be a String literal.", expr.pos);
				}
			case "Bool":
				if (!isBoolExpr(expr)) {
					UserCode.fail("@:railsColumn defaultValue for Bool fields must be a Bool literal.", expr.pos);
				}
			case "Int":
				if (!isIntExpr(expr)) {
					UserCode.fail("@:railsColumn defaultValue for Int fields must be an Int literal.", expr.pos);
				}
			case "Float":
				if (!isIntExpr(expr) && !isFloatExpr(expr)) {
					UserCode.fail("@:railsColumn defaultValue for Float fields must be a numeric literal.", expr.pos);
				}
			case _:
		}
	}

	static function fieldTypeName(field:Field):String {
		return switch (field.kind) {
			case FVar(t, _) | FProp(_, _, t, _):
				complexTypeName(t);
			case _:
				"";
		}
	}

	static function complexTypeName(type:Null<ComplexType>):String {
		return switch (type) {
			case TPath(path):
				if (path.name == "Null" && path.params != null && path.params.length == 1) {
					switch (path.params[0]) {
						case TPType(inner): complexTypeName(inner);
						case _: path.name;
					}
				} else {
					path.name;
				}
			case _:
				"";
		}
	}

	static function isVarField(field:Field):Bool {
		return switch (field.kind) {
			case FVar(_, _): true;
			case _: false;
		}
	}

	static function isFuncField(field:Field):Bool {
		return switch (field.kind) {
			case FFun(_): true;
			case _: false;
		}
	}

	static function hasAccess(field:Field, access:Access):Bool {
		return field.access != null && field.access.indexOf(access) >= 0;
	}

	static function isRailsColumn(field:Field):Bool {
		if (field.meta == null) {
			return false;
		}
		for (meta in field.meta) {
			if (meta.name == ":railsColumn") {
				return true;
			}
		}
		return false;
	}

	static function isRailsAssociation(field:Field):Bool {
		if (field.meta == null) {
			return false;
		}
		for (meta in field.meta) {
			switch (meta.name) {
				case ":belongsTo" | ":hasMany" | ":hasOne":
					return true;
				case _:
			}
		}
		return false;
	}

	static function isRailsAttachment(field:Field):Bool {
		if (field.meta == null) {
			return false;
		}
		for (meta in field.meta) {
			switch (meta.name) {
				case ":hasOneAttached" | ":hasManyAttached":
					return true;
				case _:
			}
		}
		return false;
	}

	static function attachmentKind(field:Field):String {
		if (field.meta == null) {
			return "one";
		}
		for (meta in field.meta) {
			switch (meta.name) {
				case ":hasOneAttached":
					return "one";
				case ":hasManyAttached":
					return "many";
				case _:
			}
		}
		return "one";
	}

	static function attachmentComplexType(field:Field, selfType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_storage"],
			name: attachmentKind(field) == "many" ? "Many" : "One",
			params: [TPType(selfType)]
		});
	}

	static function attachmentConstructorExpr(field:Field):Expr {
		return attachmentKind(field) == "many" ? macro rails.active_storage.Many.named($v{field.name}) : macro rails.active_storage.One.named($v{field.name});
	}

	static function validateAttachmentType(field:Field, metaName:String):Void {
		var expected = metaName == ":hasManyAttached" ? "Many" : "One";
		switch (fieldValueType(field)) {
			// The name can be imported or a typedef, so the type decides and not its spelling.
			case TPath(path) if (attachmentTypeName(path) == "rails.active_storage." + expected):
			case _:
				UserCode.fail("@" + metaName + " field " + field.name + " must be typed as rails.ActiveStorage." + expected + "<ThisModel>.", field.pos);
		}
	}

	static function attachmentTypeName(path:TypePath):Null<String> {
		var parts = path.pack.concat([path.name]);
		if (path.sub != null) {
			parts.push(path.sub);
		}
		var type = TypeNames.find(parts.join("."));
		return type == null ? null : switch (Context.follow(type)) {
			case TInst(_.get() => found, _): found.pack.concat([found.name]).join(".");
			case TAbstract(_.get() => found, _): found.pack.concat([found.name]).join(".");
			case _: null;
		};
	}

	static function hasFieldNamed(fields:Array<Field>, name:String):Bool {
		for (field in fields) {
			if (field.name == name) {
				return true;
			}
		}
		return false;
	}

	static function findFieldNamed(fields:Array<Field>, name:String):Null<Field> {
		for (field in fields) {
			if (field.name == name) {
				return field;
			}
		}
		return null;
	}

	static function findRailsColumnByHaxeOrRubyName(fields:Array<Field>, name:String):Null<Field> {
		for (field in fields) {
			if (!isRailsColumn(field)) {
				continue;
			}
			if (field.name == name || RubyNaming.toMethodName(field.name) == RubyNaming.toMethodName(name)) {
				return field;
			}
		}
		return null;
	}

	static function fieldValueType(field:Field):ComplexType {
		return switch (field.kind) {
			case FVar(t, _) | FProp(_, _, t, _):
				t == null ? macro :Dynamic : t;
			case _:
				macro :Dynamic;
		}
	}

	static function validationValueType(field:Field):ComplexType {
		return switch (fieldValueType(field)) {
			case TPath(path) if (path.params != null && path.params.length == 1):
				switch (path.params[0]) {
					case TPType(inner): inner;
					case _: macro :Dynamic;
				}
			case _:
				macro :Dynamic;
		}
	}

	static function associationTargetType(field:Field):ComplexType {
		return switch (fieldValueType(field)) {
			case TPath(path) if (path.params != null && path.params.length == 1):
				switch (path.params[0]) {
					case TPType(inner): inner;
					case _: macro :Dynamic;
				}
			case _:
				macro :Dynamic;
		}
	}

	/**
		Gives a singular association reader the type of its target model.

		`BelongsTo<T>` and `HasOne<T>` are aliases of the target model. This
		macro rewrites the field type to the model itself, so that
		`message.user.name` is ordinary typed field access and a typo is
		reported against the model (`models.User has no field nmae`), not
		against the alias.

		Rails returns `nil` from an `optional: true` `belongs_to` and from any
		`has_one` with no row. The author states that once, in the metadata; the
		reader type becomes `Null<Model>`, so `@:nullSafety` code must check the
		value before it reads a field. A required `belongs_to` (the Rails
		default) is `Model`. A `has_many` field keeps `HasMany<Model>`, which
		resolves to the model's typed relation.
	**/
	static function applyAssociationReaderTypes(fields:Array<Field>):Void {
		for (field in fields) {
			var meta = associationMeta(field);
			if (meta == null || meta.name == ":hasMany") {
				continue;
			}
			var optional = associationOptionExpr(meta, "optional");
			var nullable = meta.name == ":hasOne" || (optional != null && optional.expr.match(EConst(CIdent("true"))));
			switch (field.kind) {
				case FVar(type, expr) if (type != null):
					var target = associationTargetType(field);
					field.kind = FVar(nullable ? TPath({pack: [], name: "Null", params: [TPType(target)]}) : target, expr);
				case _:
			}
		}
	}

	static function associationComplexType(selfType:ComplexType, targetType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Association",
			params: [TPType(selfType), TPType(targetType)]
		});
	}

	/** The query criteria of a model, or null when it has no field to put in them (see `undeclaredCriteriaType`). **/
	static function criteriaComplexType(fields:Array<Field>):Null<ComplexType> {
		var criteria = criteriaComplexTypeForFields(fields, true);
		return criteria.match(TAnonymous(_)) ? criteria : null;
	}

	/** Gives a model without declared columns `UndeclaredCriteria` instead of `Dynamic` criteria (RHX2017). **/
	public static inline final STRICT_MODEL_CRITERIA_DEFINE = "reflaxe_ruby_strict_model_criteria";

	/**
		The criteria type of a model that declares no `@:railsColumn` and no
		association with a column to query.

		Earlier releases used `Dynamic`, so `Post.where({titel: "x"})` compiled
		and Rails reported the column only when the query ran. Code like that
		compiled and may be correct (the column exists in the Rails schema), so
		in major 1 the type stays `Dynamic` and the model gets warning RHX2017.
		`-D reflaxe_ruby_strict_model_criteria` uses
		`rails.active_record.UndeclaredCriteria` instead, which no object
		converts to, so a criteria call is a compile error and there is no
		warning. (The empty structure `{}` would not do: Haxe lets any object
		unify with it.)
	**/
	static function undeclaredCriteriaType(modelName:String, pos:Position):ComplexType {
		if (Context.defined(STRICT_MODEL_CRITERIA_DEFINE)) {
			return macro :rails.active_record.UndeclaredCriteria;
		}
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_CRITERIA_UNDECLARED)
			+ modelName
			+ " declares no @:railsColumn, so its query criteria (where, whereNot, rewhere, findBy, exists) accept any field,"
			+ " and Rails reports a misspelled column only when the query runs. Declare the columns that Haxe code queries."
			+ " Define "
			+ STRICT_MODEL_CRITERIA_DEFINE
			+ " to make a criteria call on such a model a compile error.";
		TypingWarnings.warn(message, pos);
		return macro :Dynamic;
	}

	static function criteriaComplexTypeForFields(fields:Array<Field>, includeAssociations:Bool, includeExternalAttributes:Bool = false):ComplexType {
		var criteriaFields:Array<Field> = [];
		for (field in fields) {
			// Rails accepts the target record itself for a polymorphic association, in
			// criteria and in attributes, and sets or compares the id and the type.
			if (isRailsColumn(field) || isPolymorphicBelongsTo(field) || (includeExternalAttributes && isRailsExternalAttribute(field))) {
				criteriaFields.push({
					name: field.name,
					access: [],
					kind: FVar(isPolymorphicBelongsTo(field) ? associationTargetType(field) : fieldValueType(field), null),
					meta: keywordCarrierFieldMetadata(field),
					pos: EditorRequest.namePosition(field)
				});
			} else if (includeAssociations && isRailsAssociation(field)) {
				var targetCriteria = associationTargetCriteriaType(field);
				if (targetCriteria != null) {
					criteriaFields.push({
						name: field.name,
						access: [],
						kind: FVar(targetCriteria, null),
						meta: keywordCarrierFieldMetadata(field),
						pos: EditorRequest.namePosition(field)
					});
				}
			}
		}
		return criteriaFields.length == 0 ? macro :Dynamic : TAnonymous(criteriaFields);
	}

	static function isRailsExternalAttribute(field:Field):Bool {
		if (field.meta == null) {
			return false;
		}
		for (meta in field.meta) {
			if (meta.name == ":railsExternalAttribute") {
				return true;
			}
		}
		return false;
	}

	static function hasTypedModelAttributes(fields:Array<Field>):Bool {
		for (field in fields) {
			if (isRailsColumn(field) || isRailsExternalAttribute(field)) {
				return true;
			}
		}
		return false;
	}

	static function fieldHasPreciseType(field:Field):Bool {
		return switch (field.kind) {
			case FVar(null, _): false;
			case FVar(TPath({pack: [], name: "Dynamic"}), _): false;
			case FVar(_, _): true;
			case _: false;
		}
	}

	static function associationTargetCriteriaType(field:Field):Null<ComplexType> {
		var columns = associationTargetFields(field, [":railsColumn"]);
		return columns == null ? null : criteriaColumnsComplexType(columns);
	}

	/** `attributes` and the keywords of the associations that accept nested attributes. **/
	static function withNestedAttributes(attributes:ComplexType, fields:Array<Field>, model:String):ComplexType {
		return switch (attributes) {
			case TAnonymous(own):
				TAnonymous(own.concat(NestedAttributes.writeFields(fields, field -> nestedRow(field, [model]))));
			case _: attributes;
		}
	}

	/**
		The columns of the associated model and its own nested attributes.
		`owners` has the models around this row. A model that is already there gets
		its columns only, because two models can accept the attributes of each other.
	**/
	static function nestedRow(field:Field, owners:Array<String>):Array<Field> {
		var target = associationTargetClass(field);
		if (target == null) {
			return [];
		}
		var row = [
			for (column in targetFields(target, [":railsColumn", ":railsExternalAttribute"], field.pos))
				keywordCarrierField(column)
		];
		var model = typePath(target);
		return owners.contains(model) ? row : row.concat(NestedAttributes.writeFields(acceptingAssociations(target, field.pos),
			inner -> nestedRow(inner, owners.concat([model]))));
	}

	/** The associations of another model that accept nested attributes. The type of each field has the associated model as its parameter. **/
	static function acceptingAssociations(model:haxe.macro.Type.ClassType, pos:Position):Array<Field> {
		var open = unfinished.get(typePath(model));
		var fields:Array<Field> = [];
		if (open != null) {
			for (field in open.fields) {
				var target = associationMeta(field) == null ? null : qualifySourceType(associationTargetType(field), open.scope);
				if (target != null) {
					fields.push(associationField(field.name, target, field.meta, field.pos));
				}
			}
			return NestedAttributes.accepting(fields, [for (field in open.fields) field.name]);
		}
		var members = model.fields.get();
		if (members.length == 0) {
			return NestedAttributes.acceptingFromSource(railsColumnFieldsFromSource(model, [NestedAttributes.META], pos), classSource(model));
		}
		for (field in members) {
			// Only these fields: reading the type of a field can start the macro of its model.
			var target = classFieldHasMeta(field, NestedAttributes.META) ? QueryRefs.associationModel(field) : null;
			if (target != null) {
				fields.push(associationField(field.name, baseTypeComplexType(target, []), field.meta.get(), field.pos));
			}
		}
		return NestedAttributes.accepting(fields, [for (field in members) field.name]);
	}

	static function associationField(name:String, target:ComplexType, meta:Metadata, pos:Position):Field {
		return {
			name: name,
			access: [],
			kind: FVar(macro :Array<$target>, null),
			meta: meta,
			pos: pos
		};
	}

	static function associationTargetClass(field:Field):Null<haxe.macro.Type.ClassType> {
		return switch (associationTargetType(field)) {
			case TPath(path) if (path.name != "Dynamic"): TypeNames.findClass(path.pack.concat(path.sub == null ? [path.name] : [path.name, path.sub])
					.join("."));
			case _: null;
		}
	}

	/** The fields of the associated model with one of the metadata names, or null when the target is no class. **/
	static function associationTargetFields(field:Field, metadata:Array<String>):Null<Array<Field>> {
		var target = associationTargetClass(field);
		return target == null ? null : targetFields(target, metadata, field.pos);
	}

	static function targetFields(target:haxe.macro.Type.ClassType, metadata:Array<String>, pos:Position):Array<Field> {
		var typed:Array<Field> = [
			for (field in target.fields.get())
				if (Lambda.exists(metadata, name -> classFieldHasMeta(field, name))) {
					name: field.name,
					access: [],
					kind: FVar(portableComplexType(field.type), null),
					meta: field.meta.extract(":native"),
					pos: field.pos
				}
		];
		if (typed.length > 0) {
			return typed;
		}
		var open = unfinished.get(typePath(target));
		if (open == null) {
			return railsColumnFieldsFromSource(target, metadata, pos);
		}
		return [
			for (field in open.fields)
				if (Lambda.exists(field.meta ?? [], entry -> metadata.contains(entry.name))) {
					var type = fieldValueType(field);
					{
						name: field.name,
						access: [],
						kind: FVar(scopedColumnType(type, new haxe.macro.Printer().printComplexType(type), open.scope, target.name + "." + field.name,
							field.pos),
							null),
						meta: field.meta.filter(entry -> entry.name == ":native"),
						pos: field.pos
					};
				}
		];
	}

	static function criteriaColumnsComplexType(columnFields:Array<Field>):ComplexType {
		if (columnFields.length == 0) {
			// An associated model without columns: RHX2017 is reported at that model.
			return Context.defined(STRICT_MODEL_CRITERIA_DEFINE) ? macro :rails.active_record.UndeclaredCriteria : macro :Dynamic;
		}
		return TAnonymous([for (field in columnFields) keywordCarrierField(field)]);
	}

	static function keywordCarrierField(field:Field):Field {
		return {
			name: field.name,
			access: [],
			kind: FVar(fieldValueType(field), null),
			meta: keywordCarrierFieldMetadata(field),
			pos: field.pos
		};
	}

	/**
		Carries field-level Ruby naming into schema-derived kwargs typedefs.

		The anonymous criteria/attribute type is the `@:rubyKwargs` ABI schema, so
		dropping a model field's `@:native` name here would make typed calls disagree
		with direct model access. Only `@:optional` and the target naming contract are
		copied; unrelated model metadata must not leak into the carrier.
	**/
	static function keywordCarrierFieldMetadata(field:Field):Metadata {
		var metadata:Metadata = [{name: ":optional", pos: field.pos}];
		if (field.meta != null) {
			for (entry in field.meta) {
				if (entry.name == ":native") {
					metadata.push(entry);
				}
			}
		}
		return metadata;
	}

	static function classFieldHasMeta(field:haxe.macro.Type.ClassField, name:String):Bool {
		return field.meta != null
			&& field.meta.has != null
			&& (field.meta.has(name) || (StringTools.startsWith(name, ":") && field.meta.has(name.substr(1))));
	}

	/**
		Reads the fields of an associated model with one of the `metadata` names
		from its source file, for the nested criteria of an association
		(`where({user: {...}})`) and for its nested attributes.

		Why from source: the macro of the associated model may not have started. An
		interface of a model can have a build macro of its own, such as
		`DeviseResource`, which runs first and can lead to this model. Haxe then gives
		the class no fields, and `unfinished` has none. The column types are then source text
		in the scope of that file, so `sourceColumnType` resolves each one the
		way that file sees it before the type is used in this model.
	**/
	static function railsColumnFieldsFromSource(classType:haxe.macro.Type.ClassType, metadata:Array<String>, pos:Position):Array<Field> {
		var source = Context.getPosInfos(classType.pos).file;
		if (source == null || source == "" || !FileSystem.exists(source)) {
			UserCode.fail("RailsHx nested criteria could not inspect target model source for " + classType.name + ".", pos);
			return [];
		}
		var scope = sourceTypeScope(classType, File.getContent(source));
		var out:Array<Field> = [];
		var pendingColumn = false;
		// `@:native` can stand before or after the other metadata of the field.
		var nativePattern = ~/@:native\("([^"]+)"\)/;
		var native:Null<String> = null;
		var varPattern = ~/public\s+var\s+([A-Za-z_][A-Za-z0-9_]*)\s*:\s*([^;]+)\s*;/;
		var lineStart = Context.getPosInfos(classType.pos).min;
		for (line in classSource(classType).split("\n")) {
			var written = Lambda.find(metadata, name -> line.indexOf("@" + name) >= 0);
			var columnMeta = written == null ? -1 : line.indexOf("@" + written);
			// The declaration may follow the metadata on the same line.
			var declarationStart = written == null ? 0 : columnMeta + written.length + 1;
			if (nativePattern.match(line)) {
				native = nativePattern.matched(1);
			}
			if (columnMeta >= 0) {
				pendingColumn = true;
			}
			if (pendingColumn && varPattern.match(line.substr(declarationStart))) {
				var typeStart = lineStart + declarationStart + varPattern.matchedPos().pos;
				var typePos = Context.makePosition({file: source, min: typeStart, max: typeStart + varPattern.matchedPos().len});
				out.push({
					name: varPattern.matched(1),
					access: [],
					kind: FVar(sourceColumnType(varPattern.matched(2), scope, classType.name + "." + varPattern.matched(1), typePos), null),
					meta: native == null ? [] : [
						{
							name: ":native",
							params: [macro $v{native}],
							pos: pos
						}
					],
					pos: pos
				});
				pendingColumn = false;
			} else if (pendingColumn && columnMeta < 0 && line.indexOf("@:") < 0 && StringTools.trim(line) != "") {
				pendingColumn = false;
			}
			if (line.indexOf(";") >= 0 || line.indexOf("{") >= 0 && line.indexOf("@:") < 0) {
				native = null;
			}
			lineStart += line.length + 1;
		}
		return out;
	}

	/** The text of one class. Its file can have other models. **/
	static function classSource(type:haxe.macro.Type.ClassType):String {
		var range = Context.getPosInfos(type.pos);
		return File.getBytes(range.file).getString(range.min, range.max - range.min);
	}

	/** Turns warning RHX2016 (an unresolved column type in nested criteria) into a compile error. **/
	public static inline final STRICT_COLUMN_TYPES_DEFINE = "reflaxe_ruby_strict_model_column_types";

	/**
		The type of one column read from model source, resolved in that file.

		Earlier releases kept only `String`, `Int`, `Float`, `Bool`, and
		`Null<...>` of them, and widened every other column type, such as an
		enum abstract, to `Dynamic`. A wrong value in the nested criteria then
		compiled whenever the build order sent the type through this path.

		Now the text is parsed as a Haxe type and each name is resolved as the
		model file sees it (`resolveSourceTypePath`), then written with its full
		path so that it means the same type in the model that uses it. A type
		that cannot be resolved stays `Dynamic`, the earlier behavior, with
		warning RHX2016 at the column; `-D reflaxe_ruby_strict_model_column_types`
		makes that an error.
	**/
	static function sourceColumnType(raw:String, scope:SourceTypeScope, column:String, pos:Position):ComplexType {
		var text = StringTools.trim(raw);
		var initializer = text.indexOf("=");
		if (initializer >= 0) {
			text = StringTools.trim(text.substr(0, initializer));
		}
		var parsed:Null<ComplexType> = try {
			switch (Context.parse("(null : " + text + ")", pos)) {
				case {expr: EParenthesis({expr: ECheckType(_, type)})}: type;
				case _: null;
			}
		} catch (error:haxe.Exception) {
			null;
		}
		return scopedColumnType(parsed, text, scope, column, pos);
	}

	/** `type` as the model file sees it, or `Dynamic` with warning RHX2016. `text` is the type for the message. **/
	static function scopedColumnType(type:Null<ComplexType>, text:String, scope:SourceTypeScope, column:String, pos:Position):ComplexType {
		var resolved = type == null ? null : qualifySourceType(type, scope);
		if (resolved != null) {
			return resolved;
		}
		var detail = "RailsHx could not resolve the type `" + text + "` of column " + column + " in its model source,";
		detail += " so that column of the nested association criteria accepts any value.";
		reportUntypedColumn(detail + " Import the type in the model file or write its full path.", pos);
		return macro :Dynamic;
	}

	/**
		Gives a `@:railsColumn` field that has no declared type the type of its
		literal initializer.

		Haxe infers `public var nickname = "anon";` as `String`, but a build
		macro sees no type, and earlier releases used `Dynamic` for the field
		refs and the criteria of such a column. A literal gives the type that
		Haxe infers, so the field is rewritten with it before any criteria or
		ref type is built. Any other initializer keeps `Dynamic`, with warning
		RHX2016 at the field.
	**/
	static function inferUntypedColumnTypes(fields:Array<Field>):Void {
		for (field in fields) {
			if (!isRailsColumn(field)) {
				continue;
			}
			switch (field.kind) {
				case FVar(null, init) if (init != null):
					var inferred = switch (init.expr) {
						case EConst(CString(_, _)): macro :String;
						case EConst(CInt(_)): macro :Int;
						case EConst(CFloat(_)): macro :Float;
						case EConst(CIdent("true" | "false")): macro :Bool;
						case _: null;
					}
					if (inferred != null) {
						field.kind = FVar(inferred, init);
					} else {
						var detail = "@:railsColumn " + field.name + " has no declared type and its initializer is not a literal,";
						reportUntypedColumn(detail + " so its field ref and criteria accept any value. Declare the column type.", field.pos);
					}
				case _:
			}
		}
	}

	/** Reports RHX2016: a warning, or an error under `reflaxe_ruby_strict_model_column_types`. **/
	static function reportUntypedColumn(detail:String, pos:Position):Void {
		var message = RailsDiagnosticCodes.tag(RailsDiagnosticCodes.MODEL_COLUMN_TYPE_UNRESOLVED) + detail;
		if (Context.defined(STRICT_COLUMN_TYPES_DEFINE)) {
			UserCode.fail(message, pos);
		} else {
			TypingWarnings.warn(message + " Define " + STRICT_COLUMN_TYPES_DEFINE + " to make this an error.", pos);
		}
	}

	/** The scope of the model whose macro runs now. **/
	static function localTypeScope(cls:haxe.macro.Type.ClassType):SourceTypeScope {
		var imports = new Map<String, String>();
		var wildcards:Array<String> = [];
		for (entry in Context.getLocalImports()) {
			var names = [for (part in entry.path) part.name];
			switch (entry.mode) {
				case INormal:
					imports.set(names[names.length - 1], names.join("."));
				case IAsName(alias):
					imports.set(alias, names.join("."));
				case IAll:
					wildcards.push(names.join("."));
			}
		}
		return {
			pack: cls.pack,
			module: cls.module,
			imports: imports,
			wildcards: wildcards
		};
	}

	/** The source scope that names in a model file resolve against. **/
	static function sourceTypeScope(classType:haxe.macro.Type.ClassType, content:String):SourceTypeScope {
		var imports = new Map<String, String>();
		var wildcards:Array<String> = [];
		var importPattern = ~/^\s*(?:import|using)\s+([A-Za-z_][A-Za-z0-9_.]*?)(\.\*)?(?:\s+(?:as|in)\s+([A-Za-z_][A-Za-z0-9_]*))?\s*;/;
		for (line in content.split("\n")) {
			if (!importPattern.match(line)) {
				continue;
			}
			var path = importPattern.matched(1);
			if (importPattern.matched(2) != null) {
				wildcards.push(path);
			} else {
				var alias = importPattern.matched(3);
				imports.set(alias != null ? alias : path.split(".").pop(), path);
			}
		}
		return {
			pack: classType.pack,
			module: classType.module,
			imports: imports,
			wildcards: wildcards
		};
	}

	static function qualifySourceType(type:ComplexType, scope:SourceTypeScope):Null<ComplexType> {
		return switch (type) {
			case TParent(inner):
				qualifySourceType(inner, scope);
			case TAnonymous(fields):
				// A JSON column may be typed as a structure: qualify each field type.
				var qualifiedFields:Array<Field> = [];
				for (field in fields) {
					switch (field.kind) {
						case FVar(fieldType, null) if (fieldType != null):
							var qualified = qualifySourceType(fieldType, scope);
							if (qualified == null) {
								return null;
							}
							qualifiedFields.push({
								name: field.name,
								meta: field.meta,
								kind: FVar(qualified, null),
								pos: field.pos
							});
						case _:
							return null;
					}
				}
				TAnonymous(qualifiedFields);
			case TPath(path):
				var params:Array<ComplexType> = [];
				if (path.params != null) {
					for (param in path.params) {
						switch (param) {
							case TPType(inner):
								var qualified = qualifySourceType(inner, scope);
								if (qualified == null) {
									return null;
								}
								params.push(qualified);
							case TPExpr(_):
								return null;
						}
					}
				}
				var resolved = resolveSourceTypePath(path, scope);
				resolved == null ? null : baseTypeComplexType(resolved, params);
			case _:
				null;
		}
	}

	/**
		Resolves one type path the way Haxe does in the model file: a written
		package first, else a type of the same module, an explicit import, a
		type of the same package, a wildcard import, and last a top-level type
		such as `Date`. Each candidate is checked with `Context.getType`.

		`Context.getType` refuses a private type outside its own module, so a
		bare name is first looked up among the private types of the model's
		module (`privateModuleType`): only that module can name one, and Haxe
		searches it first. `baseTypeComplexType` then writes it as a
		`privateTypeRef`.
	**/
	static function resolveSourceTypePath(path:TypePath, scope:SourceTypeScope):Null<haxe.macro.Type.BaseType> {
		if (path.pack.length == 0 && path.sub == null) {
			var local = privateModuleType(scope.module, path.name);
			if (local != null) {
				return sourceBaseType(local);
			}
		}
		var candidates:Array<String> = [];
		if (path.pack.length > 0) {
			candidates.push(path.pack.join(".") + "." + path.name);
		} else {
			var moduleName = scope.module.split(".").pop();
			if (moduleName != path.name) {
				candidates.push(scope.module + "." + path.name);
			}
			if (scope.imports.exists(path.name)) {
				candidates.push(scope.imports.get(path.name));
			}
			if (scope.pack.length > 0) {
				candidates.push(scope.pack.join(".") + "." + path.name);
			}
			for (wildcard in scope.wildcards) {
				candidates.push(wildcard + "." + path.name);
			}
			candidates.push(path.name);
		}
		for (candidate in candidates) {
			var found = TypeNames.find(path.sub == null ? candidate : candidate + "." + path.sub);
			var base = found == null ? null : sourceBaseType(found);
			if (base != null && !base.isPrivate) {
				return base;
			}
		}
		return null;
	}

	/** Whether a private type appears in `type`, outside the definitions of the named types in it. **/
	static function containsPrivateType(type:haxe.macro.Type):Bool {
		return switch (type) {
			case TMono(ref): var bound = ref.get(); bound != null && containsPrivateType(bound);
			case TLazy(resolve):
				containsPrivateType(resolve());
			case TInst(ref, params): ref.get().isPrivate || Lambda.exists(params, containsPrivateType);
			case TEnum(ref, params): ref.get().isPrivate || Lambda.exists(params, containsPrivateType);
			case TAbstract(ref, params): ref.get().isPrivate || Lambda.exists(params, containsPrivateType);
			case TType(ref, params): ref.get().isPrivate || Lambda.exists(params, containsPrivateType);
			case TAnonymous(anon):
				Lambda.exists(anon.get().fields, field -> containsPrivateType(field.type));
			case TFun(args, ret): Lambda.exists(args, arg -> containsPrivateType(arg.t)) || containsPrivateType(ret);
			case TDynamic(inner): inner != null && containsPrivateType(inner);
		}
	}

	/**
		A column type read from a built model, written so that the model that
		queries it through an association can load it.

		`TypeTools.toComplexType` writes a private type by its bare name, which
		resolves only in the module that declares the type, so the nested
		criteria of a model with a `private enum abstract` column failed with
		`Type not found`. A type without a private part keeps that plain
		conversion. In the others, each private type becomes a
		`privateTypeRef`, and the rest is written as `TypeTools.toComplexType`
		writes it.
	**/
	static function portableComplexType(type:haxe.macro.Type):ComplexType {
		if (!containsPrivateType(type)) {
			return TypeTools.toComplexType(type);
		}
		return switch (type) {
			case TMono(ref):
				portableComplexType(ref.get());
			case TLazy(resolve):
				portableComplexType(resolve());
			case TInst(ref, params):
				baseTypeComplexType(ref.get(), params.map(portableComplexType));
			case TEnum(ref, params):
				baseTypeComplexType(ref.get(), params.map(portableComplexType));
			case TAbstract(ref, params):
				baseTypeComplexType(ref.get(), params.map(portableComplexType));
			case TType(ref, params):
				baseTypeComplexType(ref.get(), params.map(portableComplexType));
			case TAnonymous(anon):
				// The field metadata carries `@:optional` for a `?field`.
				TAnonymous([
					for (field in anon.get().fields)
						{
							name: field.name,
							meta: field.meta.get(),
							kind: FVar(portableComplexType(field.type), null),
							pos: field.pos
						}
				]);
			case TFun(args, ret):
				var argTypes:Array<ComplexType> = [];
				for (arg in args) {
					var argType = portableComplexType(arg.t);
					if (arg.name != "") {
						argType = TNamed(arg.name, argType);
					}
					argTypes.push(arg.opt ? TOptional(argType) : argType);
				}
				TFunction(argTypes, portableComplexType(ret));
			case TDynamic(inner):
				TPath({pack: [], name: "Dynamic", params: [TPType(portableComplexType(inner))]});
		}
	}

	/** A named type with its type parameters, by its full path, or as a `privateTypeRef` when it is private. **/
	static function baseTypeComplexType(base:haxe.macro.Type.BaseType, params:Array<ComplexType>):ComplexType {
		if (base.isPrivate) {
			return privateTypeRef(base, params);
		}
		var path = canonicalTypePath(base);
		if (params.length > 0) {
			path.params = [for (param in params) TPType(param)];
		}
		return TPath(path);
	}

	/**
		A ComplexType for a private type, valid in any module.

		Haxe gives no type path to a private type outside its module: its name
		resolves only there, and `Context.getType` refuses it elsewhere. A
		model's nested criteria live in the other model of an association, so
		they cannot name a private column type of the associated model.

		`haxe.macro.MacroType<[call]>` is the Haxe 4.3 way around that: when the
		ComplexType is loaded, Haxe runs the macro call and uses the
		`haxe.macro.Type` that it returns, without resolving any name. The call,
		`privateType`, finds the type by module and name. Each type parameter is
		passed as a `(null : T)` expression and resolved there, so
		`Null<Grade>` or a private generic type keeps its parameters. The
		reference holds only strings, so a compilation server that reuses the
		typed model sees the same type.

		The criteria then accept the private type itself: a value read from the
		model (`child.grade`), or a constructor in the model's own module, type-
		checks, and a plain `"top"` does not.
	**/
	static function privateTypeRef(base:haxe.macro.Type.BaseType, params:Array<ComplexType>):ComplexType {
		var pos = Context.currentPos();
		var args:Array<Expr> = [macro $v{base.module}, macro $v{base.name}];
		for (param in params) {
			args.push({expr: ECheckType(macro null, param), pos: pos});
		}
		return TPath({
			pack: ["haxe", "macro"],
			name: "MacroType",
			params: [TPExpr(macro rails.macros.ModelMacro.privateType($a{args}))]
		});
	}

	/**
		Runs inside the `haxe.macro.MacroType` that `privateTypeRef` writes,
		and returns the private type `name` of `module` with the given type
		parameters (`(null : T)` expressions). Only ModelMacro writes calls to
		it; app code has no reason to.
	**/
	@:noCompletion
	public static function privateType(module:String, name:String, params:Array<Expr>):haxe.macro.Type {
		var type = privateModuleType(module, name);
		if (type == null) {
			return UserCode.fail("RailsHx could not find the private type " + name + " of module " + module + ".", Context.currentPos());
		}
		var resolved:Array<haxe.macro.Type> = [];
		for (param in params) {
			switch (param.expr) {
				case ECheckType(_, paramType):
					resolved.push(Context.resolveType(paramType, param.pos));
				case _:
					return UserCode.fail("RailsHx expected a (null : T) type parameter for the private type " + name + ".", param.pos);
			}
		}
		return switch (type) {
			case TInst(ref, _): TInst(ref, resolved);
			case TEnum(ref, _): TEnum(ref, resolved);
			case TAbstract(ref, _): TAbstract(ref, resolved);
			case TType(ref, _): TType(ref, resolved);
			case _: type;
		}
	}

	/**
		The private type `name` of `module`, or null. `Context.getModule` lists
		the private types of a module too, where `Context.getType` cannot reach
		them from another module.
	**/
	static function privateModuleType(module:String, name:String):Null<haxe.macro.Type> {
		var types = try Context.getModule(module) catch (error:haxe.Exception) null;
		if (types == null) {
			return null;
		}
		for (type in types) {
			var base = sourceBaseType(type);
			if (base != null && base.isPrivate && base.name == name) {
				return type;
			}
		}
		return null;
	}

	/** The full path of a resolved type: `pack.Module.Sub`, or a top-level core type such as `Int`. **/
	static function canonicalTypePath(base:haxe.macro.Type.BaseType):TypePath {
		if (base.module == "StdTypes") {
			return {pack: [], name: base.name};
		}
		var moduleName = base.module.split(".").pop();
		return moduleName == base.name ? {pack: base.pack, name: base.name} : {pack: base.pack, name: moduleName, sub: base.name};
	}

	static function sourceBaseType(type:haxe.macro.Type):Null<haxe.macro.Type.BaseType> {
		return switch (type) {
			case TInst(ref, _): ref.get();
			case TEnum(ref, _): ref.get();
			case TAbstract(ref, _): ref.get();
			case TType(ref, _): ref.get();
			case _: null;
		}
	}

	static function primaryKeyComplexType(fields:Array<Field>):ComplexType {
		for (field in fields) {
			if (isRailsColumn(field) && isPrimaryKeyField(field)) {
				return fieldValueType(field);
			}
		}
		for (field in fields) {
			if (isRailsColumn(field) && field.name == "id") {
				return fieldValueType(field);
			}
		}
		return macro :Int;
	}

	static function relationComplexType(selfType:ComplexType, criteriaType:ComplexType, pos:Position):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Relation",
			params: [TPType(selfType), TPType(criteriaType)]
		});
	}

	static function orderComplexType(selfType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Order",
			params: [TPType(selfType)]
		});
	}

	static function predicateComplexType(selfType:ComplexType):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Predicate",
			params: [TPType(selfType)]
		});
	}

	static function sqlComplexType(selfType:ComplexType, kindName:String):ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Sql",
			params: [
				TPType(selfType),
				TPType(TPath({pack: ["rails", "active_record"], name: kindName}))
			]
		});
	}

	static function lockComplexType():ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "Lock"
		});
	}

	static function transactionOptionsComplexType():ComplexType {
		return TPath({
			pack: ["rails", "active_record"],
			name: "TransactionOptions"
		});
	}

	static function arrayComplexType(itemType:ComplexType):ComplexType {
		return TPath({
			pack: [],
			name: "Array",
			params: [TPType(itemType)]
		});
	}

	static function nullableGenericComplexType(name:String):ComplexType {
		return TPath({
			pack: [],
			name: "Null",
			params: [TPType(TPath({pack: [], name: name}))]
		});
	}

	static function isPrimaryKeyField(field:Field):Bool {
		if (field.meta == null) {
			return false;
		}
		for (meta in field.meta) {
			if (meta.name != ":railsColumn" || meta.params == null || meta.params.length == 0) {
				continue;
			}
			switch (meta.params[0].expr) {
				case EObjectDecl(options):
					for (option in options) {
						if (option.field == "primaryKey" && isBoolExpr(option.expr)) {
							return switch (option.expr.expr) {
								case EConst(CIdent("true")): true;
								case _: false;
							}
						}
					}
				case _:
			}
		}
		return false;
	}

	static function hasValidValidationArgs(params:Null<Array<Expr>>):Bool {
		if (params == null || params.length == 0) {
			return false;
		}
		if (params.length == 1) {
			return isObjectExpr(params[0]);
		}
		return isStringExpr(params[0]) && isObjectExpr(params[1]);
	}

	static function validationOptionsExpr(params:Null<Array<Expr>>):Expr {
		if (params == null || params.length == 0) {
			return macro {};
		}
		if (params.length > 1) {
			return params[1];
		}
		return params[0];
	}

	static function stringExprValue(expr:Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)): value;
			case _: "";
		}
	}

	static function isObjectExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EObjectDecl(_): true;
			case _: false;
		}
	}

	static function isStringExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CString(_, _)): true;
			case _: false;
		}
	}

	static function isBoolExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CIdent("true" | "false")): true;
			case _: false;
		}
	}

	static function isTrueExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CIdent("true")): true;
			case _: false;
		}
	}

	static function isIntExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CInt(_, _)): true;
			case _: false;
		}
	}

	static function isPositiveIntExpr(expr:Expr):Bool {
		var value = intExprValue(expr);
		return value != null && value > 0;
	}

	static function isNonNegativeIntExpr(expr:Expr):Bool {
		var value = intExprValue(expr);
		return value != null && value >= 0;
	}

	static function intExprValue(expr:Expr):Null<Int> {
		return switch (expr.expr) {
			case EConst(CInt(value, _)): Std.parseInt(value);
			case _: null;
		}
	}

	static function isFloatExpr(expr:Expr):Bool {
		return switch (expr.expr) {
			case EConst(CFloat(_, _)): true;
			case _: false;
		}
	}

	static function addStub(fields:Array<Field>, name:String, argType:ComplexType, ret:ComplexType, pos:Position, useKwargs:Bool = false,
			permittedModelType:Null<ComplexType> = null):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		var metadata:Metadata = [
			{name: ":native", params: [macro $v{name}], pos: pos},
			{name: ":rubyExternStub", params: [], pos: pos}
		];
		if (useKwargs) {
			metadata.insert(1, {name: ":rubyKwargs", params: [], pos: pos});
		}
		if (permittedModelType != null) {
			metadata.push(permittedParamsOverload("attrs", permittedModelType, ret, pos));
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: "attrs", type: argType}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: metadata,
			pos: pos
		});
	}

	/** `find` takes the type of the primary key, or a required route segment (`params().route("id")`), which Rails converts. **/
	static function addFindStub(fields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		if (findFieldNamed(fields, "find") != null) {
			return;
		}
		addPlainStub(fields, "find", primaryKeyComplexType(fields), selfType, "id", pos);
		findFieldNamed(fields, "find").meta.push(overloadMeta("id", macro :rails.routing.PathParam, selfType, pos));
	}

	static function addCriteriaOrPredicateStub(fields:Array<Field>, name:String, criteriaType:ComplexType, selfType:ComplexType, ret:ComplexType,
			pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: "attrs", type: criteriaType}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyKwargs", params: [], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos},
				{
					name: ":overload",
					params: [
						{
							expr: EFunction(null, {
								args: [{name: "predicate", type: predicateComplexType(selfType)}],
								ret: ret,
								expr: macro {}
							}),
							pos: pos
						}
					],
					pos: pos
				}
			],
			pos: pos
		});
	}

	static function addNoArgStub(fields:Array<Field>, name:String, ret:ComplexType, pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [{name: ":rubyExternStub", params: [], pos: pos}],
			pos: pos
		});
	}

	static function addTypedColumnCount(fields:Array<Field>, pos:Position):Void {
		for (field in fields) {
			if (field.name == "typedColumnCount") {
				return;
			}
		}
		var count = [for (field in fields) if (isRailsColumn(field)) field].length;
		fields.push({
			name: "typedColumnCount",
			access: [APublic, AStatic, AInline],
			kind: FFun({
				args: [],
				ret: macro :Int,
				expr: macro return $v{count}
			}),
			meta: [{name: ":rubyExternStub", params: [], pos: pos}],
			pos: pos
		});
	}

	static function addNoArgNativeStub(fields:Array<Field>, name:String, nativeName:String, ret:ComplexType, pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{nativeName}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	// ActiveRecord instance APIs such as `update` and `destroy` are provided as
	// Haxe-visible stubs so app code gets completion/type-checking. The
	// `@:rubyExternStub` metadata makes the Ruby compiler skip emitting these
	// placeholder bodies; calls still lower to ordinary receiver dispatch.
	static function addInstanceStub(fields:Array<Field>, name:String, argType:ComplexType, ret:ComplexType, argName:String, pos:Position,
			useKwargs:Bool = false, permittedModelType:Null<ComplexType> = null):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		var metadata:Metadata = [
			{name: ":native", params: [macro $v{name}], pos: pos},
			{name: ":rubyExternStub", params: [], pos: pos}
		];
		if (useKwargs) {
			metadata.insert(1, {name: ":rubyKwargs", params: [], pos: pos});
		}
		if (permittedModelType != null) {
			metadata.push(permittedParamsOverload(argName, permittedModelType, ret, pos));
		}
		fields.push({
			name: name,
			access: [APublic],
			kind: FFun({
				args: [{name: argName, type: argType}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: metadata,
			pos: pos
		});
	}

	/**
		Adds the Rails-owned strong-params path beside the typed Haxe attribute object.

		The primary anonymous carrier keeps inline writes completed and type-checked,
		then lowers to keywords. `PermittedParams<TModel>` is a nominal Rails runtime
		object and must stay one positional argument. The shared generated-stub ABI
		resolver selects between those shapes from the typed invocation.
	**/
	static function permittedParamsOverload(argName:String, modelType:ComplexType, ret:ComplexType, pos:Position):MetadataEntry {
		var permittedType:ComplexType = TPath({
			pack: ["rails", "action_controller"],
			name: "PermittedParams",
			// The alias, because the class can already have its Ruby name.
			sub: "PermittedModelParams",
			params: [TPType(modelType)]
		});
		return overloadMeta(argName, permittedType, ret, pos);
	}

	static function overloadMeta(argName:String, argType:ComplexType, ret:ComplexType, pos:Position):MetadataEntry {
		return {
			name: ":overload",
			params: [
				{
					expr: EFunction(null, {
						args: [{name: argName, type: argType}],
						ret: ret,
						expr: macro {}
					}),
					pos: pos
				}
			],
			pos: pos
		};
	}

	static function addNoArgInstanceStub(fields:Array<Field>, name:String, nativeName:String, ret:ComplexType, pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic],
			kind: FFun({
				args: [],
				ret: ret,
				expr: ret.match(TPath({name: "Void"})) ? macro {} : macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{nativeName}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addLockStub(fields:Array<Field>, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, "lock")) {
			return;
		}
		fields.push({
			name: "lock",
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: "strength", type: lockComplexType(), opt: true}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro "lock"], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addPluckStub(fields:Array<Field>, selfType:ComplexType, pos:Position):Void {
		var valueType:ComplexType = TPath({pack: [], name: "TValue"});
		addFieldProjectionStub(fields, "pluck", selfType, arrayComplexType(valueType), pos);
	}

	static function addFieldProjectionStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		addFieldRefStub(fields, name, selfType, ret, pos);
	}

	static function addNumericFieldProjectionStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, floatRet:ComplexType,
			pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: "field", type: typedFieldComplexType(selfType, macro :Int)}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos},
				// A Float column has a Float sum.
				{
					name: ":overload",
					params: [
						{
							expr: EFunction(null, {
								args: [{name: "field", type: typedFieldComplexType(selfType, macro :Float)}],
								ret: floatRet,
								expr: macro {}
							}),
							pos: pos
						}
					],
					pos: pos
				}
			],
			pos: pos
		});
	}

	static function addFieldRelationStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		addFieldRefStub(fields, name, selfType, ret, pos);
	}

	static function addFieldRefStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var valueType:ComplexType = TPath({pack: [], name: "TValue"});
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TValue",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [{name: "field", type: typedFieldComplexType(selfType, valueType)}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addFieldArrayPredicateStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var valueType:ComplexType = TPath({pack: [], name: "TValue"});
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TValue",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "field", type: typedFieldComplexType(selfType, valueType)},
					{name: "values", type: arrayComplexType(valueType)}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addFieldValuePredicateStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var valueType:ComplexType = TPath({pack: [], name: "TValue"});
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TValue",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "field", type: typedFieldComplexType(selfType, valueType)},
					{name: "value", type: valueType}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addFieldRangePredicateStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		var valueType:ComplexType = TPath({pack: [], name: "TValue"});
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TValue",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "field", type: typedFieldComplexType(selfType, valueType)},
					{name: "min", type: valueType},
					{name: "max", type: valueType}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addNullableFieldPredicateStub(fields:Array<Field>, name:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TValue",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "field", type: nullableFieldComplexType(selfType, TPath({pack: [], name: "TValue"}))}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{name}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function nullableInnerComplexType(type:ComplexType):Null<ComplexType> {
		return switch (type) {
			case TPath(path) if (path.name == "Null" && path.params != null && path.params.length == 1):
				switch (path.params[0]) {
					case TPType(inner): inner;
					case _: null;
				}
			case _:
				null;
		}
	}

	static function addTransactionStub(fields:Array<Field>, pos:Position):Void {
		if (hasFieldNamed(fields, "transaction")) {
			return;
		}
		var resultType:ComplexType = TPath({pack: [], name: "TResult"});
		fields.push({
			name: "transaction",
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TResult",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "block", type: TFunction([], resultType)},
					{name: "options", type: transactionOptionsComplexType(), opt: true}
				],
				ret: resultType,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro "transaction"], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	static function addOptionalStub(fields:Array<Field>, name:String, argType:ComplexType, ret:ComplexType, argName:String, nativeName:String,
			pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: argName, type: argType, opt: true}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{nativeName}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	/**
		Adds a static `includes`/`preload`/`joins`/`eagerLoad` stub that takes
		an association of this model to any target.

		Earlier releases typed the argument `Association<Self, Dynamic>`, so
		app code saw `Dynamic` for "any target". The stub now has a type
		parameter, `TTarget`, as the same methods of `Relation` do: the call
		infers it from the association ref (`Todo.associations.user`), and the
		owner type still rejects an association of another model. Every
		argument that `Association<Self, Dynamic>` took still unifies, and the
		compiler lowers the call by its name and the ref expression, so the
		Ruby (`includes(:user)`) is unchanged.
	**/
	static function addAssociationStub(fields:Array<Field>, name:String, nativeName:String, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, name)) {
			return;
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				params: [
					{
						name: "TTarget",
						constraints: [],
						params: [],
						meta: []
					}
				],
				args: [
					{name: "association", type: associationComplexType(selfType, TPath({pack: [], name: "TTarget"}))}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{nativeName}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}

	/** The static form of `Relation.whereAssociationIn`. **/
	static function addAssociationInStub(fields:Array<Field>, selfType:ComplexType, ret:ComplexType, pos:Position):Void {
		if (hasFieldNamed(fields, "whereAssociationIn")) {
			return;
		}
		var target:ComplexType = TPath({pack: [], name: "TTarget"});
		var related:ComplexType = TPath({
			pack: ["rails", "active_record"],
			name: "Relation",
			params: [TPType(target), TPType(TPath({pack: [], name: "TTargetCriteria"}))]
		});
		fields.push({
			name: "whereAssociationIn",
			access: [APublic, AStatic],
			kind: FFun({
				params: [{name: "TTarget"}, {name: "TTargetCriteria"}],
				args: [
					{name: "association", type: associationComplexType(selfType, target)},
					{name: "related", type: related}
				],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [{name: ":rubyExternStub", params: [], pos: pos}],
			pos: pos
		});
	}

	static function addPlainStub(fields:Array<Field>, name:String, argType:ComplexType, ret:ComplexType, argName:String, pos:Position):Void {
		addPlainNativeStub(fields, name, name, argType, ret, argName, pos);
	}

	static function addPlainNativeStub(fields:Array<Field>, name:String, nativeName:String, argType:ComplexType, ret:ComplexType, argName:String,
			pos:Position):Void {
		for (field in fields) {
			if (field.name == name) {
				return;
			}
		}
		fields.push({
			name: name,
			access: [APublic, AStatic],
			kind: FFun({
				args: [{name: argName, type: argType}],
				ret: ret,
				expr: macro return cast null
			}),
			meta: [
				{name: ":native", params: [macro $v{nativeName}], pos: pos},
				{name: ":rubyExternStub", params: [], pos: pos}
			],
			pos: pos
		});
	}
}

/** What names in a model source file resolve against (`ModelMacro.sourceTypeScope`). **/
/** A model whose build macro runs now: its fields as written, and the scope of their types. **/
private typedef UnfinishedModel = {
	final fields:Array<Field>;
	final scope:SourceTypeScope;
}

private typedef SourceTypeScope = {
	var pack:Array<String>;
	var module:String;
	var imports:Map<String, String>;
	var wildcards:Array<String>;
}
#else
class ModelMacro {}
#end
