package reflaxe.ruby.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Expr;
import haxe.macro.Expr.Field;
import haxe.macro.Expr.Metadata;
import haxe.macro.Expr.MetadataEntry;
import haxe.macro.Expr.Position;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.MetaAccess;
import reflaxe.macros.EditorRequest;
import reflaxe.macros.TypeNames;
import reflaxe.macros.UserCode;
import reflaxe.ruby.compiler.RubyBuildContextResolver;
import reflaxe.ruby.compiler.RubyStageTimes;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.rails.RailsArtifactNamespace;

class RubyExtensionMacro {
	/** `-D reflaxe_ruby_stage_times` times this macro as its own section; without the define this is a plain call. **/
	public static function build():Null<Array<Field>> {
		return RubyStageTimes.measure(RubyStageSection.RubyExtensionBuild, () -> EditorRequest.declare(buildFields));
	}

	/** The metadata that this macro reads. A type without any of it keeps its fields. **/
	static final CONTRACT_METADATA = [":rubyInclude", ":rubyPrepend", ":rubyExtend", ":rubyPatch"];

	/**
		The metadata that names a class for the compiler to read later. This
		macro runs while the imports of the file apply, so it writes the full path.
	**/
	static final CLASS_NAME_METADATA = [
		":rubyInclude",
		":rubyPrepend",
		":rubyExtend",
		":railsChannelTest",
		":railsConnectionTest"
	];

	/**
		Null keeps the fields of the type as they are. The macro runs on every
		type, and reading the fields and returning them would convert every
		declaration and body of the program twice for nothing.
	**/
	static function buildFields():Null<Array<Field>> {
		var localClass = Context.getLocalClass();
		if (localClass == null) {
			switch (Context.getLocalType()) {
				case TEnum(ref, _):
					RubyNativePath.apply(ref.get(), () -> null);
				case _:
			}
			return null;
		}
		var cls = localClass.get();
		RubyNativePath.apply(cls, () -> railsRoot(cls));
		for (name in CLASS_NAME_METADATA) {
			if (hasTypeMeta(cls.meta, name)) {
				TypeNames.qualify(cls, name);
			}
		}
		if (!Lambda.exists(CONTRACT_METADATA, name -> hasTypeMeta(cls.meta, name))) {
			return null;
		}
		var fields = Context.getBuildFields();
		var pos = Context.currentPos();
		applyContracts(fields, cls, extractMeta(cls.meta, ":rubyInclude"), false, cls.isExtern, pos);
		applyContracts(fields, cls, extractMeta(cls.meta, ":rubyPrepend"), false, cls.isExtern, pos);
		applyContracts(fields, cls, extractMeta(cls.meta, ":rubyExtend"), true, cls.isExtern, pos);
		validateRubyPatch(fields, cls);
		return fields;
	}

	/** The preview is not in `rootOf`, because its file goes to `test/`. **/
	static function railsRoot(cls:ClassType):Null<String> {
		return cls.meta.has(":railsMailerPreview") ? "previews" : RubyBuildContextResolver.resolve()
			.usesRailsNativeLayout() ? RailsArtifactNamespace.rootOf(cls, isMailer) : null;
	}

	static function isMailer(cls:ClassType):Bool {
		return cls.meta.has(":railsMailer")
			|| cls.meta.has(":railsMailerSuperclass")
			|| (cls.superClass != null && isMailer(cls.superClass.t.get()));
	}

	static function validateRubyPatch(fields:Array<Field>, cls:ClassType):Void {
		if (!hasTypeMeta(cls.meta, ":rubyPatch")) {
			return;
		}
		if (!cls.isExtern) {
			UserCode.fail("@:rubyPatch is a typed contract for existing Ruby receiver methods and must be used on an extern class.", cls.pos);
		}
		for (field in fields) {
			if (!isPublic(field.access) || field.name == "new") {
				continue;
			}
			if (!isStatic(field.access)) {
				UserCode.fail("@:rubyPatch contract field " + field.name + " must be static so Haxe `using` can type-check it as an extension method.",
					field.pos);
				continue;
			}
			switch (field.kind) {
				case FFun(fn):
					if (fn.args.length == 0) {
						UserCode.fail("@:rubyPatch contract method " + field.name + " must declare the patched receiver as its first argument.", field.pos);
					}
				case _:
					UserCode.fail("@:rubyPatch contract field " + field.name + " must be a static function.", field.pos);
			}
		}
	}

	static function applyContracts(fields:Array<Field>, owner:ClassType, entries:Array<MetadataEntry>, staticOnly:Bool, targetIsExtern:Bool,
			pos:Position):Void {
		for (entry in entries) {
			if (entry.params == null || entry.params.length == 0) {
				UserCode.fail(entry.name + " expects an extension contract type.", entry.pos);
				continue;
			}
			var contract = contractType(entry.params[0], owner, entry.name);
			if (contract == null) {
				continue;
			}
			var sourceFields = staticOnly && !isRubyModuleContract(contract) ? contract.statics.get() : contract.fields.get();
			for (source in sourceFields) {
				if (!source.isPublic || source.name == "new") {
					continue;
				}
				injectField(fields, source, staticOnly, targetIsExtern, entry.name, pos);
			}
		}
	}

	static function contractType(expr:Expr, owner:ClassType, metaName:String):Null<ClassType> {
		var path = TypeNames.pathOf(expr);
		if (path == null) {
			UserCode.fail(metaName + " expects a type path such as SluggableMethods.", expr.pos);
			return null;
		}
		var resolved = TypeNames.metadataType(path, owner);
		if (resolved == null) {
			UserCode.fail(metaName + " contract " + path + " could not be resolved.", expr.pos);
			return null;
		}
		return switch (Context.follow(resolved)) {
			case TInst(ref, _): ref.get();
			case _:
				UserCode.fail(metaName + " contract " + path + " must resolve to a class or interface.", expr.pos);
				null;
		}
	}

	static function injectField(fields:Array<Field>, source:ClassField, isStatic:Bool, targetIsExtern:Bool, metaName:String, pos:Position):Void {
		var existing = findField(fields, source.name);
		if (existing != null) {
			if (!hasMeta(existing.meta, ":rubyExtensionOverride") && !hasMeta(existing.meta, ":rubyInjectedExtension")) {
				UserCode.fail(metaName
					+ " cannot inject "
					+ source.name
					+ " because the target already defines it. Add @:rubyExtensionOverride to the target field if this is intentional.",
					existing.pos);
			}
			return;
		}
		switch (resolvedFieldType(source.type)) {
			case TFun(args, ret):
				fields.push({
					name: source.name,
					access: isStatic ? [APublic, AStatic] : [APublic],
					kind: FFun({
						args: [
							for (arg in args)
								{name: arg.name, opt: arg.opt, type: Context.toComplexType(arg.t)}
						],
						ret: Context.toComplexType(ret),
						expr: targetIsExtern ? null : macro return cast null
					}),
					meta: copiedMetadata(source.meta, pos),
					pos: pos
				});
			case _:
				fields.push({
					name: source.name,
					access: isStatic ? [APublic, AStatic] : [APublic],
					kind: FVar(Context.toComplexType(source.type), null),
					meta: copiedMetadata(source.meta, pos),
					pos: pos
				});
		}
	}

	static function copiedMetadata(meta:MetaAccess, pos:Position):Metadata {
		var out:Metadata = [
			{name: ":rubyExternStub", params: [], pos: pos},
			{name: ":rubyInjectedExtension", params: [], pos: pos}
		];
		for (name in [":native", ":rubyKwargs", ":rubyBlockArg"]) {
			for (entry in meta.extract(name)) {
				out.push({name: entry.name, params: entry.params, pos: entry.pos});
			}
		}
		return out;
	}

	static function resolvedFieldType(type:haxe.macro.Type):haxe.macro.Type {
		return try {
			Context.follow(type);
		} catch (_:Dynamic) {
			type;
		}
	}

	static function findField(fields:Array<Field>, name:String):Null<Field> {
		for (field in fields) {
			if (field.name == name) {
				return field;
			}
		}
		return null;
	}

	static function isPublic(access:Array<haxe.macro.Expr.Access>):Bool {
		for (item in access) {
			if (item == APublic) {
				return true;
			}
		}
		return false;
	}

	static function isStatic(access:Array<haxe.macro.Expr.Access>):Bool {
		for (item in access) {
			if (item == AStatic) {
				return true;
			}
		}
		return false;
	}

	static function hasMeta(meta:Null<Metadata>, name:String):Bool {
		if (meta == null) {
			return false;
		}
		for (entry in meta) {
			if (entry.name == name) {
				return true;
			}
		}
		return false;
	}

	static function isRubyModuleContract(contract:ClassType):Bool {
		return hasTypeMeta(contract.meta, ":rubyModule") || hasTypeMeta(contract.meta, ":rubyConcern");
	}

	static function hasTypeMeta(meta:Null<MetaAccess>, name:String):Bool {
		return meta != null && meta.has != null && meta.has(name);
	}

	static function extractMeta(meta:Null<MetaAccess>, name:String):Array<MetadataEntry> {
		if (meta == null || meta.extract == null) {
			return [];
		}
		return meta.extract(name);
	}
}
#else
class RubyExtensionMacro {}
#end
