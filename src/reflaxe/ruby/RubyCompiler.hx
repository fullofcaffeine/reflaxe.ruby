package reflaxe.ruby;

#if (macro || reflaxe_runtime)
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type.AbstractType;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.DefType;
import haxe.macro.Type.EnumType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.ModuleType;
import haxe.macro.Type;
import haxe.macro.Type.TypedExpr;
import haxe.macro.Type.TVar;
import haxe.macro.TypedExprTools;
import haxe.macro.TypeTools;
import reflaxe.GenericCompiler;
import reflaxe.data.ClassFuncArg;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.data.EnumOptionData;
import reflaxe.output.DataAndFileInfo;
import reflaxe.output.OutputPath;
import reflaxe.output.StringOrBytes;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyFile;
import reflaxe.ruby.ast.RubyAST.RubyBlock;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyMethodParameter;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTPrinter;
import reflaxe.ruby.ast.RubyStringLiteral;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;
import reflaxe.ruby.compiler.RubyBuildContext;
import reflaxe.ruby.compiler.RubyBuildContextResolver;
import reflaxe.ruby.compiler.RubyBlockSemantics;
import reflaxe.ruby.compiler.RubyErasedTypes;
import reflaxe.ruby.compiler.RubyCallableShape;
import reflaxe.ruby.compiler.RubyCallableShape.RubyCallableContract;
import reflaxe.ruby.compiler.RubyCallableShape.RubyKeywordFieldContract;
import reflaxe.ruby.compiler.RubyCallableHierarchy;
import reflaxe.ruby.compiler.RubyCallablePlan;
import reflaxe.ruby.compiler.RubyCallablePlan.RubyCallableLoweringPlan;
import reflaxe.ruby.compiler.RubyDefaultArguments;
import reflaxe.ruby.compiler.RubyDynamicValueSemantics;
import reflaxe.ruby.compiler.RubyEqualityLowering;
import reflaxe.ruby.compiler.RubyExceptionLowering;
import reflaxe.ruby.compiler.RubyExceptionLowering.RubyExceptionLoweringResult;
import reflaxe.ruby.compiler.RubyInt32Lowering;
import reflaxe.ruby.compiler.RubyKernelCallLowering;
import reflaxe.ruby.compiler.RubyKeywordSemantics;
import reflaxe.ruby.compiler.RubyLoopLowering;
import reflaxe.ruby.compiler.RubyNumericLowering;
import reflaxe.ruby.compiler.RubyPlaceLowering;
import reflaxe.ruby.compiler.RubyOutputLayout;
import reflaxe.ruby.compiler.RubyStaticInitOrder;
import reflaxe.ruby.compiler.RubyReferenceLowering;
import reflaxe.ruby.compiler.RubyStringConcatSemantics;
import reflaxe.ruby.compiler.RubyStringLowering;
import reflaxe.ruby.compiler.RubySuperCallLowering;
import reflaxe.ruby.compiler.RubyValueTailLowering;
import reflaxe.ruby.compiler.RubyReflectiveFieldSemantics;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.naming.RubyNaming;
import reflaxe.ruby.rails.RailsActiveRecordResultLowering;
import reflaxe.ruby.rails.RailsRouteDecl;
import reflaxe.ruby.rails.RailsRouteTarget;
import reflaxe.ruby.rails.RailsRuntimeConstants;
import reflaxe.ruby.rails.RailsStaticReferenceLowering;
import reflaxe.ruby.rails.RailsStdSupport;
import reflaxe.ruby.rails.RailsTemplateExpressionLowering;
import reflaxe.ruby.rails.RailsRouteManifest;
import reflaxe.ruby.rails.RailsRoutesExtractor;
import reflaxe.ruby.rails.RailsRoutesEmitter;
import reflaxe.ruby.rails.RailsArtifactNamespace;
import reflaxe.ruby.rails.RailsArtifactPaths;
import reflaxe.ruby.rails.RailsCallArgumentPlan;
import reflaxe.ruby.rails.RailsCallArgumentPlan.RailsLocalsArgumentPlan;
import reflaxe.ruby.rails.RailsCallArgumentPlan.RailsStatusArgumentPlan;
import reflaxe.ruby.rails.RailsMailerPreviewArtifacts;
import reflaxe.ruby.rails.RailsMigrationSafety;
import reflaxe.ruby.rails.RailsOutputOwnership;
import reflaxe.ruby.rails.RailsOutputOwnership.RailsPlannedOutput;
import reflaxe.ruby.rails.RailsMigrationSyntax;
import reflaxe.ruby.rails.RailsMigrationSyntax.RailsMigrationForeignKeyRef;
import reflaxe.ruby.rails.RailsMigrationSyntax.RailsMigrationOperationInfo;
import reflaxe.ruby.rails.RailsTestAdapter;
import reflaxe.ruby.rails.RailsTestArtifacts;
import reflaxe.ruby.rails.RailsTestAssertionLowering;
import reflaxe.ruby.RequireRegistry;
import sys.FileSystem;
import sys.io.File;

using reflaxe.helpers.ClassFieldHelper;

typedef RailsColumnInfo = {
	haxeName:String,
	rubyName:String,
	haxeType:String,
	railsType:String,
	nullable:Bool,
	defaultValue:Null<String>,
	primaryKey:Bool,
	index:Bool,
	unique:Bool,
	dbType:Null<String>,
	precision:Null<Int>,
	scale:Null<Int>
}

typedef RailsBelongsToInfo = {
	rubyName:String,
	columnName:String,
	referencedTable:String
}

typedef RailsMigrationConfig = {
	timestamp:String,
	className:String,
	version:String,
	disableDdlTransaction:Bool,
	models:Array<ClassType>,
	knownModels:Array<ClassType>,
	externalTables:Array<String>,
	operations:Array<RailsMigrationOperationInfo>
}

typedef RailsMigrationValidationContext = {
	columnsByTable:Map<String, Map<String, Bool>>,
	snapshotColumnsByTable:Map<String, Map<String, Bool>>,
	externalTables:Map<String, Bool>,
	strictTables:Bool
}

typedef RailsEmittedMigration = {
	timestamp:String,
	className:String,
	source:String,
	pos:Position,
	createdTables:Array<String>,
	foreignKeys:Array<RailsMigrationForeignKeyRef>
}

typedef RailsTestDecl = {
	kind:String,
	description:Null<String>,
	body:TypedExpr,
	pos:Position
}

/** Position and manifest labels recorded when a Rails extra file is planned. **/
typedef RailsOutputDetail = {
	pos:Position,
	kind:Null<String>,
	source:Null<String>
}

typedef RubyMetadataField = {
	field:String,
	expr:haxe.macro.Expr
}

typedef RailsTemplateScope = {
	localNames:Map<Int, String>,
	localObjectNames:Map<Int, String>,
	viewHelpers:Map<String, RailsTemplateHelper>,
	?formBuilderName:String,
	// Model of the enclosing typed `<form_with scope=...>`; null when untyped.
	?formScopeModel:reflaxe.ruby.rails.RailsFormScopePolicy.RailsFormScopeModel
}

typedef RailsTemplateHelper = {
	owner:String,
	field:ClassField,
	args:Array<ClassFuncArg>,
	body:TypedExpr,
	// First helper statement that `body` does not include; an error at a call.
	droppedStatement:Null<Position>,
	ret:Type
}

typedef RailsComponentRef = {
	path:String,
	slotName:String
}

typedef LocalNameScope = {
	names:Map<Int, String>,
	nextByBase:Map<String, Int>,
	capturedSelfAliases:Map<Int, Bool>
}

/**
	Definition-side binding for one erased `@:rubyKwargs` carrier.

	Known reads bind directly to Ruby keyword locals. `materialized` methods also
	have a reconstructed Haxe string-key hash because their body uses the carrier
	as a first-class value.
**/
typedef ActiveRubyKeywordCarrier = {
	var variableId:Int;
	var materialized:Bool;
	var carrierLocalName:String;
	var optionalBucketName:Null<String>;
	var fields:Array<RubyKeywordFieldContract>;
}

/** One scoped owned-method plan plus its allocation-dependent keyword names. **/
typedef ActiveRubyCallableContext = {
	var plan:RubyCallableLoweringPlan;
	var keywordBinding:Null<ActiveRubyKeywordCarrier>;
}

class RubyCompiler extends GenericCompiler<RubyFile, RubyFile, RubyExpr, RubyFile, RubyFile> {
	public var currentCompilationContext:Null<CompilationContext>;

	var emittedRubyPaths:Array<String> = [];
	var emittedAppRubyPaths:Array<String> = [];
	var emittedRailsMigrationPaths:Map<String, String> = [];
	var emittedRailsRoutePaths:Map<String, String> = [];
	var emittedRailsMigrations:Array<RailsEmittedMigration> = [];
	var railsOutputDetails:Map<String, RailsOutputDetail> = [];
	var railsTestArtifacts:RailsTestArtifacts = new RailsTestArtifacts();
	var railsMailerPreviewArtifacts:RailsMailerPreviewArtifacts = new RailsMailerPreviewArtifacts();
	var requireRegistry:RequireRegistry = new RequireRegistry();
	var buildContext:RubyBuildContext;
	var didEmitMain:Bool = false;

	static inline final RAILS_GENERATED_SUPPORT_ROOT = "app/lib/railshx/generated";
	static inline final RAILS_VENDOR_RUNTIME_ROOT = "app/lib/railshx/runtime";
	static var activeBuildContext:RubyBuildContext = RubyBuildContext.legacyDefaults();
	static var needsCoreRuntime:Bool = false;
	static var needsDataDefine:Bool = false;
	static var needsHxException:Bool = false;
	static var needsActiveRecordMaps:Bool = false;
	static final railsStdSupport = new RailsStdSupport();
	static var hxrubyCallCount:Int = 0;
	static var localNameScope:Null<LocalNameScope> = null;
	static var activeRubyCallableContext:Null<ActiveRubyCallableContext> = null;
	static var activeRubyMethodName:Null<String> = null;
	static var shadowedKernelNames:Array<String> = [];
	static var currentRailsTestAdapter:RailsTestAdapter = RailsMinitest;

	public function new() {
		super();
		buildContext = RubyBuildContextResolver.resolve();
		activeBuildContext = buildContext;
	}

	public function createCompilationContext():CompilationContext {
		return CompilationContext.fromBuildContext(RubyBuildContextResolver.resolve());
	}

	public function generateOutputIterator():Iterator<DataAndFileInfo<StringOrBytes>> {
		// Every class file is printed first, so the output boundary sees the
		// whole write plan before Reflaxe writes anything.
		var printed = [for (output in new RubyOutputIterator(this)) output];
		if (buildContext.railsMode) {
			printed = finalizeRailsStdSupport(printed);
		}
		applyOutputBoundary(printed);
		return printed.iterator();
	}

	// Reflaxe calls this once per build, before any type is compiled.
	override public function filterTypes(moduleTypes:Array<haxe.macro.Type.ModuleType>):Array<haxe.macro.Type.ModuleType> {
		RubyStaticInitOrder.reset(moduleTypes);
		RailsRuntimeConstants.reset(moduleTypes);
		return moduleTypes;
	}

	override public function onCompileStart():Void {
		buildContext = RubyBuildContextResolver.resolve();
		activeBuildContext = buildContext;
		emittedRubyPaths = [];
		emittedAppRubyPaths = [];
		emittedRailsMigrationPaths = [];
		emittedRailsRoutePaths = [];
		emittedRailsMigrations = [];
		railsOutputDetails = [];
		railsTestArtifacts.reset();
		railsMailerPreviewArtifacts.reset();
		railsStdSupport.reset();
		requireRegistry = new RequireRegistry();
		didEmitMain = false;
		needsCoreRuntime = false;
		needsDataDefine = false;
		needsHxException = false;
		needsActiveRecordMaps = false;
		hxrubyCallCount = 0;
		localNameScope = null;
		RubyStringConcatSemantics.reset();
		RubyDynamicValueSemantics.reset();
		RubyMemberNames.reset();
		RubyNaming.resetMemo();
		RubyOutputLayout.reset();
		activeRubyCallableContext = null;
		activeRubyMethodName = null;
		currentRailsTestAdapter = RailsMinitest;
	}

	/**
		Reflaxe tracks the types that a module uses here, for every module.
		Only `collectModuleRequires` reads the result, so `getTypeUsage` computes
		it on first use: an erased or deferred type, a typedef and an abstract
		never pay for the walk. The walk reads typed fields that no longer
		change, so the later moment gives the same map.
	**/
	override public function setupModule(module:Null<haxe.macro.Type.ModuleType>):Void {
		currentModule = module;
		typeUsage = null;
	}

	override public function getTypeUsage():Null<reflaxe.compiler.TypeUsageTracker.TypeUsageMap> {
		if (typeUsage == null && currentModule != null) {
			typeUsage = reflaxe.compiler.TypeUsageTracker.trackTypesInModuleType(currentModule);
		}
		return typeUsage;
	}

	// Rails mode compiles a std candidate only when the output refers to it: see `RailsStdSupport`.
	override public function shouldGenerateClass(classType:ClassType):Bool {
		if (!super.shouldGenerateClass(classType)) {
			return false;
		}
		if (buildContext.railsMode
			&& currentModule != null
			&& railsStdSupport.isCandidate(classType.pack, classType.name, true)
			&& !isRailsArtifactType(classType)) {
			railsStdSupport.defer(rubyPathOf(classType.pack, classType.name), rubyClassConstantPath(classType), currentModule, false, classes.length);
			return false;
		}
		return true;
	}

	override public function shouldGenerateEnum(enumType:EnumType):Bool {
		if (!super.shouldGenerateEnum(enumType)) {
			return false;
		}
		if (buildContext.railsMode && currentModule != null && railsStdSupport.isCandidate(enumType.pack, enumType.name, false)) {
			railsStdSupport.defer(rubyPathOf(enumType.pack, enumType.name), enumRubyConstantPath(enumType), currentModule, true, enums.length);
			return false;
		}
		return true;
	}

	/**
		Compiles and prints one deferred std type for `RailsStdSupport.resolve`.

		`transpileClass` and `transpileEnum` are the private Reflaxe steps that
		collect the fields of a type and call `compileClass`/`compileEnum`, so
		a late type takes the same path as a type compiled in its turn.
		`@:privateAccess` keeps the vendored Reflaxe unpatched. Reflaxe appends
		the result to `classes` or `enums`; those lists were printed already,
		so the new entries are taken out and printed here.
	**/
	function realizeRailsStdType(module:haxe.macro.Type.ModuleType):Array<DataAndFileInfo<StringOrBytes>> {
		var classCount = classes.length;
		var enumCount = enums.length;
		setupModule(module);
		switch (module) {
			case TClassDecl(ref):
				@:privateAccess reflaxe.ReflectCompiler.transpileClass(ref.get(), this);
			case TEnumDecl(ref):
				@:privateAccess reflaxe.ReflectCompiler.transpileEnum(ref.get(), this);
			case _:
		}
		setupModule(null);
		var files = classes.splice(classCount, classes.length - classCount).concat(enums.splice(enumCount, enums.length - enumCount));
		return [for (file in files) RubyOutputIterator.print(currentCompilationContext, file)];
	}

	override public function onCompileEnd():Void {
		if (!buildContext.railsMode) {
			writeRuntimeAndRunner([]);
			return;
		}
		// Rails mode prints the class files before `finalizeRailsStdSupport`
		// runs, so the typed requires of the application classes are written here.
		RubyStaticInitOrder.finishPreludes(emittedRubyPaths, requirePreludeStatements, rubyRequireRelativePathFrom, {
			enumPath: (pack, name) -> RailsStdSupport.isStdRubyType(pack, name) ? null : rubyPathOf(pack, name),
			relative: relativeRequirePath
		});
	}

	/** Rails mode calls this after std pruning, which settles the runtime needs and the std load order. **/
	function writeRuntimeAndRunner(railsStdPaths:Array<String>):Void {
		if (buildContext.railsMode && !buildContext.usesRailsNativeLayout()) {
			setRailsAutoloadInitializer();
		}
		if (needsCoreRuntime) {
			setRuntimeExtraFile("core.rb");
		}
		if (needsDataDefine) {
			setRuntimeExtraFile("data_define.rb");
		}
		if (needsHxException) {
			setRuntimeExtraFile("hx_exception.rb");
		}
		if (needsActiveRecordMaps) {
			setRuntimeExtraFile("maps.rb");
			setRailsExtraFile("config/initializers/hxruby_active_record_maps.rb",
				RailsActiveRecordResultLowering.runtimeInitializer(outputRelativePath("hxruby/core.rb", true), outputRelativePath("hxruby/maps.rb", true),
					quoteRubyStringForCode),
				Context.currentPos());
		}
		RubyStaticInitOrder.finishPreludes(emittedRubyPaths, requirePreludeStatements, rubyRequireRelativePathFrom);
		if (buildContext.railsMode && !didEmitMain) {
			return;
		}
		var paths = [];
		if (needsCoreRuntime) {
			paths.push(outputRelativePath("hxruby/core.rb", true));
		}
		if (needsDataDefine) {
			paths.push(outputRelativePath("hxruby/data_define.rb", true));
		}
		if (needsHxException) {
			paths.push(outputRelativePath("hxruby/hx_exception.rb", true));
		}
		if (needsActiveRecordMaps) {
			paths.push(outputRelativePath("hxruby/maps.rb", true));
		}
		// Std files load before the app files; RubyStaticInitOrder orders the app files below.
		paths = paths.concat(railsStdPaths);
		var lines = RubyOutputLayout.runnerPrelude(requireRegistry.requireValues(), quoteRubyStringForCode);
		for (value in requireRegistry.requireRelativeValues().concat([for (path in paths) path.substr(0, path.length - 3)])) {
			lines.push("require_relative " + quoteRubyStringForCode(value));
		}
		for (file in RubyStaticInitOrder.entryFiles(lines, emittedRubyPaths, !buildContext.railsMode, didEmitMain, quoteRubyStringForCode)) {
			setExtraFile(OutputPath.fromStr(file.path), file.content);
		}
	}

	public function compileClassImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Null<RubyFile> {
		shadowedKernelNames = RubyKernelCallLowering.shadowedNames(classType);
		if (buildContext.railsMode
			&& railsStdSupport.isCandidate(classType.pack, classType.name, true)
			&& !isRailsArtifactType(classType)) {
			return compileRailsStdType(classType.pack, classType.name, rubyClassConstantPath(classType),
				() -> compileClassImpl(classType, varFields, funcFields));
		}
		reflaxe.ruby.compiler.RubyArrayIndexLowering.observeClass(varFields, funcFields, allocateSyntheticLocalName);
		if (isMacroOnlyRuntimeType(classType.pack)) {
			return null;
		}
		if (hasRubyNoEmit(classType.meta)) {
			if (isRailsArtifactType(classType)) {
				Context.error("@:rubyNoEmit marks a type as compile-time-only, so it cannot also declare a Rails artifact metadata such as @:railsModel, @:railsController, @:railsTemplate, or @:railsMigration.",
					classType.pos);
			}
			return null;
		}
		if (RubyErasedTypes.isErasedSysStdType(classType.pack, classType.name)) {
			collectModuleRequires(classType.meta);
			return null;
		}
		if (buildContext.railsMode && shouldSuppressRailsRubyType(classType, varFields, funcFields)) {
			return null;
		}
		if (hasMeta(classType.meta, ":railsTest")) {
			emitRailsTestArtifact(classType, funcFields);
			return null;
		}
		if (hasMeta(classType.meta, ":railsMailerPreview")) {
			emitRailsMailerPreviewArtifact(classType, funcFields);
			return null;
		}
		if (hasMeta(classType.meta, ":railsRoutes")) {
			emitRailsRoutesArtifact(classType, varFields);
			return null;
		}
		var moduleRequires = collectModuleRequires(classType.meta);
		if (hasMeta(classType.meta, ":railsMigration")) {
			emitRailsMigrationArtifact(classType, varFields);
			return null;
		}
		if (hasMeta(classType.meta, ":railsTemplate")) {
			emitRailsTemplateArtifact(classType, varFields, funcFields);
			return null;
		}
		setRubyOutputPathForClass(classType);
		RubyMemberNames.validate(classType);
		if (hasMeta(classType.meta, ":railsModel")) {
			requireRegistry.addRequire("active_record");
			moduleRequires.addRequire("active_record");
			if (railsModelHasAttachments(classType)) {
				requireRegistry.addRequire("active_storage/engine");
				moduleRequires.addRequire("active_storage/engine");
			}
			return compileRailsModelImpl(classType, varFields, funcFields, moduleRequires);
		}
		if (isRailsControllerType(classType)) {
			requireRegistry.addRequire("action_controller/railtie");
			moduleRequires.addRequire("action_controller/railtie");
			return compileRailsControllerImpl(classType, varFields, funcFields, moduleRequires);
		}
		if (isRailsMailerType(classType)) {
			requireRegistry.addRequire("action_mailer/railtie");
			moduleRequires.addRequire("action_mailer/railtie");
			return compileRailsMailerImpl(classType, varFields, funcFields, moduleRequires);
		}
		if (hasMeta(classType.meta, ":railsJob")) {
			requireRegistry.addRequire("active_job/railtie");
			moduleRequires.addRequire("active_job/railtie");
			return compileRailsJobImpl(classType, varFields, funcFields, moduleRequires);
		}
		if (hasMeta(classType.meta, ":railsChannel")) {
			requireRegistry.addRequire("action_cable/engine");
			moduleRequires.addRequire("action_cable/engine");
			return compileRailsChannelImpl(classType, varFields, funcFields, moduleRequires);
		}
		if (hasMeta(classType.meta, ":railsCableConnection")) {
			requireRegistry.addRequire("action_cable/engine");
			moduleRequires.addRequire("action_cable/engine");
			return compileRailsCableConnectionImpl(classType, varFields, funcFields, moduleRequires);
		}
		var isRubyModule = hasMeta(classType.meta, ":rubyModule");
		var isRubyConcern = hasMeta(classType.meta, ":rubyConcern");
		if (isRubyConcern) {
			requireRegistry.addRequire("active_support/concern");
			moduleRequires.addRequire("active_support/concern");
		}
		var typedRequires = RubyStaticInitOrder.usesTypedRequires(classType, !buildContext.railsMode);
		// A Rails application class gets its hierarchy requires from the recorded output paths.
		if (!buildContext.railsMode || !typedRequires) {
			addHaxeHierarchyRequires(moduleRequires, classType);
		} else {
			RubyStaticInitOrder.checkRailsLoadCycle(classType);
		}
		addStaticVarInitializerRequires(moduleRequires, classType, varFields, typedRequires);
		var staticInit = RubyStaticInitOrder.placement(classType, !buildContext.railsMode);
		var lateInits:Null<Array<String>> = staticInit == Inline ? null : [];
		var hxrubyCallsBefore = hxrubyCallCount;
		var classBody:Array<RubyStatement> = [];
		classBody.push(typeNameMetadata(fullTypeName(classType.pack, classType.name)));
		classBody.push(typeFieldsMetadata(classType, haxeClassFieldNames(varFields, funcFields, false), haxeClassFieldNames(varFields, funcFields, true)));
		if (isRubyConcern) {
			classBody.push(RubyRawStatement("extend ActiveSupport::Concern"));
		}
		classBody = classBody.concat(haxeInterfaceIncludeStatements(classType));
		classBody = classBody.concat(rubyExtensionStatements(classType.meta, classType));
		for (field in varFields) {
			var mathConstant = RubyReferenceLowering.mathConstant(fullTypeName(classType.pack, classType.name), field.field.name);
			classBody.push(mathConstant == null ? compileVarField(field, lateInits) : compileMathConstantField(field.field.name, mathConstant.declarationCode));
		}
		var concernClassMethods:Array<RubyStatement> = [];
		for (field in funcFields) {
			if (field.expr == null) {
				continue;
			}
			if (hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			if ((isRubyModule || isRubyConcern) && !field.isStatic && field.field.name == "new") {
				Context.error("@:rubyModule/@:rubyConcern types cannot define constructors; Ruby modules are included or extended, not instantiated.",
					field.field.pos);
				continue;
			}
			if (isRubyConcern && field.isStatic) {
				concernClassMethods.push(compileMethodAs(field, false, classType));
				if (isDynamicMethod(field)) {
					concernClassMethods.push(compileDynamicMethodSetter(field, false));
				}
			} else {
				classBody.push(compileMethod(field, classType));
				if (isDynamicMethod(field)) {
					classBody.push(compileDynamicMethodSetter(field, field.isStatic));
				}
			}
		}
		if (concernClassMethods.length > 0) {
			classBody.push(RubyRawStatement("class_methods do\n" + indentLines(renderStatements(concernClassMethods), 1).join("\n") + "\nend"));
		}
		if (lateInits != null) {
			classBody = classBody.concat(RubyStaticInitOrder.lateStatements(classType, rubyClassConstantPath(classType), staticInit, lateInits));
		}
		if (classBody.length == 0) {
			classBody.push(RubyComment("No Ruby members emitted for " + fullTypeName(classType.pack, classType.name)));
		}

		var isMain = classType.pack.length == 0 && classType.name == "Main" && hasStaticMain(funcFields);
		didEmitMain = didEmitMain || isMain;
		var statements = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Generated type shell for Ruby output.")
		].concat(RubyStaticInitOrder.mainScriptStatements(isMain, !buildContext.railsMode, true));
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		if (!RubyStaticInitOrder.deferPrelude(statements, classBody, moduleRequires, classType, !buildContext.railsMode)) {
			statements = statements.concat(requirePreludeStatements(moduleRequires));
		}
		statements.push(wrapInModules(classType.pack, rubyClassDeclaration(classType, classBody)));

		for (tail in RubyStaticInitOrder.mainScriptStatements(isMain, !buildContext.railsMode, false)) {
			statements.push(tail);
		}

		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	public function compileEnumImpl(enumType:EnumType, options:Array<EnumOptionData>):Null<RubyFile> {
		if (buildContext.railsMode && railsStdSupport.isCandidate(enumType.pack, enumType.name, false)) {
			return compileRailsStdType(enumType.pack, enumType.name, enumRubyConstantPath(enumType), () -> compileEnumImpl(enumType, options));
		}
		// Haxe permits haxe.macro enums such as ExprDef in target runtime code, and
		// Type reflection requires their constructors and metadata to exist there.
		// Rails macro marker enums remain compiler-only and are still erased.
		if (isMacroOnlyRuntimeType(enumType.pack) && !isHaxeMacroPack(enumType.pack)) {
			return null;
		}
		if (hasRubyNoEmit(enumType.meta)) {
			return null;
		}
		if (RubyErasedTypes.isErasedSysStdType(enumType.pack, enumType.name)) {
			requireRegistry.collectMeta(enumType.meta);
			return null;
		}
		if (buildContext.railsMode && RailsStdSupport.isCompilerInternalType(enumType.pack)) {
			railsStdSupport.registerCompilerInternal(enumRubyConstantPath(enumType), fullTypeName(enumType.pack, enumType.name));
			return null;
		}
		setRubyOutputPath(enumType.pack, enumType.name, enumRubyConstantPath(enumType), enumType.pos);
		var moduleRequires = collectModuleRequires(enumType.meta);
		needsDataDefine = true;
		var statements = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Enum constructors use hxruby/data_define.rb for Data.define compatibility.")
		];
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(wrapInModules(enumType.pack, RubyModuleDecl(RubyNaming.toConstantName(enumType.name), compileEnumBody(enumType, options))));
		return {
			modulePath: enumType.pack == null ? [] : enumType.pack.copy(),
			statements: statements
		};
	}

	public function compileExpressionImpl(expr:TypedExpr, topLevel:Bool):Null<RubyExpr> {
		return withLocalNameScope([], () -> compileExpr(expr));
	}

	override public function compileTypedefImpl(typedefType:DefType):Null<RubyFile> {
		// Haxe typedefs are compile-time aliases. Emitting an empty Ruby constant
		// makes generated output look less like handwritten Ruby and can collide
		// with real runtime carriers, for example haxe._Int64.___Int64.
		return null;
	}

	override public function compileAbstractImpl(abstractType:AbstractType):Null<RubyFile> {
		if (isMacroOnlyRuntimeType(abstractType.pack)) {
			return null;
		}
		if (hasRubyNoEmit(abstractType.meta)) {
			return null;
		}
		if (RubyErasedTypes.isErasedSysStdType(abstractType.pack, abstractType.name)) {
			requireRegistry.collectMeta(abstractType.meta);
			return null;
		}
		if (buildContext.railsMode) {
			return null;
		}
		setRubyOutputPath(abstractType.pack, abstractType.name, rubyConstantPath(abstractType.pack, abstractType.name), abstractType.pos);
		return typeShell(abstractType.pack, abstractType.name, RubyModuleDecl(RubyNaming.toConstantName(abstractType.name), [
			RubyComment("Haxe abstract " + fullTypeName(abstractType.pack, abstractType.name) + " has no Ruby runtime body.")
		]), collectModuleRequires(abstractType.meta));
	}

	static function typeShell(pack:Array<String>, name:String, declaration:RubyStatement, ?moduleRequires:RequireRegistry):RubyFile {
		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Generated type shell for Ruby output.")
		];
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(wrapInModules(pack, declaration));
		return {
			modulePath: pack == null ? [] : pack.copy(),
			statements: statements
		};
	}

	static function rubyClassDeclaration(classType:ClassType, body:Array<RubyStatement>):RubyStatement {
		var constant = RubyOutputLayout.ownedClassConstant(classType.pack, classType.name);
		if (classType.isInterface) {
			return RubyModuleDecl(constant, body);
		}
		if (isRubyModuleType(classType) || fullTypeName(classType.pack, classType.name) == "Math") {
			return RubyModuleDecl(isRubyModuleType(classType) ? rubyModuleDeclarationName(classType) : constant, body);
		}
		var superclass = rubySuperclassName(classType);
		return superclass == null ? RubyClassDecl(constant, body) : RubyClassDeclWithSuper(constant, superclass, body);
	}

	static function haxeInterfaceIncludeStatements(classType:ClassType):Array<RubyStatement> {
		if (classType.interfaces == null || classType.interfaces.length == 0) {
			return [];
		}
		return [
			for (implemented in classType.interfaces) {
				var interfaceType = implemented.t.get();
				RubyRawStatement("include " + rubyClassConstantPath(interfaceType));
			}
		];
	}

	static function addHaxeHierarchyRequires(moduleRequires:RequireRegistry, classType:ClassType):Void {
		if (classType.superClass != null) {
			var superclass = classType.superClass.t.get();
			if (!superclass.isExtern) {
				moduleRequires.addRequireRelative(rubyRequireRelativePathFrom(classType.pack, superclass.pack, superclass.name));
			}
		}
		if (classType.interfaces == null) {
			return;
		}
		for (implemented in classType.interfaces) {
			var interfaceType = implemented.t.get();
			if (!interfaceType.isExtern) {
				moduleRequires.addRequireRelative(rubyRequireRelativePathFrom(classType.pack, interfaceType.pack, interfaceType.name));
			}
		}
	}

	// The untyped guess remains for a compiled std type in Rails output and for
	// an initializer that has no typed expression; RubyStaticInitOrder owns the
	// typed requires.
	static function addStaticVarInitializerRequires(moduleRequires:RequireRegistry, classType:ClassType, varFields:Array<ClassVarData>, typed:Bool):Void {
		for (field in varFields) {
			if (field.isStatic && !(typed && field.field.expr() != null)) {
				addUntypedInitializerRequires(moduleRequires, classType, field.field.type, field.getDefaultUntypedExpr());
			}
		}
	}

	static function addUntypedInitializerRequires(moduleRequires:RequireRegistry, classType:ClassType, expectedType:Null<haxe.macro.Type>,
			expr:Null<haxe.macro.Expr>):Void {
		if (expr == null) {
			return;
		}
		switch (expr.expr) {
			case ECall(callee, params):
				var segments = untypedPathSegments(callee);
				if (segments != null && segments.length > 1) {
					addUntypedPathRequire(moduleRequires, classType, expectedType, segments.slice(0, segments.length - 1));
				}
				for (param in params) {
					addUntypedInitializerRequires(moduleRequires, classType, null, param);
				}
			case EField(_, _):
				var segments = untypedPathSegments(expr);
				if (segments != null && segments.length > 1) {
					addUntypedPathRequire(moduleRequires, classType, expectedType, segments.slice(0, segments.length - 1));
				}
			case EArrayDecl(values):
				for (value in values) {
					addUntypedInitializerRequires(moduleRequires, classType, null, value);
				}
			case EObjectDecl(fields):
				for (field in fields) {
					addUntypedInitializerRequires(moduleRequires, classType, null, field.expr);
				}
			case EConst(CRegexp(_, _)):
				addUntypedPathRequire(moduleRequires, classType, expectedType, ["EReg"]);
			case EBinop(_, left, right):
				addUntypedInitializerRequires(moduleRequires, classType, null, left);
				addUntypedInitializerRequires(moduleRequires, classType, null, right);
			case EUnop(_, _, inner) | EParenthesis(inner) | EMeta(_, inner) | ECheckType(inner, _):
				addUntypedInitializerRequires(moduleRequires, classType, expectedType, inner);
			case _:
		}
	}

	static function addUntypedPathRequire(moduleRequires:RequireRegistry, fromClassType:ClassType, expectedType:Null<haxe.macro.Type>,
			segments:Array<String>):Void {
		var type = resolveUntypedTypePath(segments, expectedType);
		if (type != null) {
			addRequireForType(moduleRequires, fromClassType, type);
		}
	}

	static function addRequireForType(moduleRequires:RequireRegistry, fromClassType:ClassType, type:haxe.macro.Type):Void {
		switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				var target = classRef.get();
				if (!target.isExtern && !sameClassType(fromClassType, target) && coreRubyTypeName(target.pack, target.name) == null) {
					moduleRequires.addRequireRelative(rubyRequireRelativePathFrom(fromClassType.pack, target.pack, target.name));
				}
			case TEnum(enumRef, _):
				var target = enumRef.get();
				moduleRequires.addRequireRelative(rubyRequireRelativePathFrom(fromClassType.pack, target.pack, target.name));
			case TLazy(lazy):
				addRequireForType(moduleRequires, fromClassType, lazy());
			case _:
		}
	}

	static function rubyRequireRelativePathFrom(fromPack:Array<String>, targetPack:Array<String>, targetName:String):Null<String> {
		// Rails mode loads std files first from their own root; a pack-relative path across it would be wrong.
		if (activeBuildContext.railsMode && railsStdSupport.isolating != RailsStdSupport.isStdRubyType(targetPack, targetName)) {
			return null;
		}
		var fromParts = rubyFileDirParts(fromPack);
		var targetParts = rubyFileDirParts(targetPack);
		targetParts.push(RubyOutputLayout.outputFileName(targetPack, targetName));
		var common = 0;
		while (common < fromParts.length && common < targetParts.length && fromParts[common] == targetParts[common]) {
			common++;
		}
		var out:Array<String> = [];
		for (_ in common...fromParts.length) {
			out.push("..");
		}
		for (i in common...targetParts.length) {
			out.push(targetParts[i]);
		}
		return out.length == 0 ? "." : out.join("/");
	}

	static function rubyFileDirParts(pack:Array<String>):Array<String> {
		var dir = RubyNaming.fileDir(pack);
		return dir == null || dir == "" ? [] : dir.split("/");
	}

	static function rubySuperclassName(classType:ClassType):Null<String> {
		var native = nativeExternSuperclassName(classType);
		if (native != null) {
			return native;
		}
		if (classType.superClass == null) {
			return null;
		}
		var superclass = classType.superClass.t.get();
		if (superclass.isExtern) {
			return null;
		}
		return rubyClassConstantPath(superclass);
	}

	static function nativeExternSuperclassName(classType:ClassType):Null<String> {
		if (classType.superClass == null) {
			return null;
		}
		var superclass = classType.superClass.t.get();
		if (!superclass.isExtern) {
			return null;
		}
		var native = rubyNativeName(superclass.meta);
		if (native == null) {
			return null;
		}
		needsHxException = needsHxException || RubyExceptionLowering.isHaxeExceptionClass(superclass);
		if (!isSafeRubyConstantPath(native)) {
			Context.error('@:native superclass "$native" is not a safe Ruby constant path for ${fullTypeName(classType.pack, classType.name)}.', classType.pos);
			return null;
		}
		return native;
	}

	static function isRubyModuleType(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":rubyModule") || hasMeta(classType.meta, ":rubyConcern");
	}

	static function rubyModuleDeclarationName(classType:ClassType):String {
		return rubyMixinModuleName(classType.meta) ?? RubyNaming.toConstantName(classType.name);
	}

	function collectModuleRequires(meta:Null<haxe.macro.Type.MetaAccess>):RequireRegistry {
		var moduleRequires = new RequireRegistry();
		moduleRequires.collectMeta(meta);
		moduleRequires.collectTypeUsage(getTypeUsage());
		requireRegistry.addAll(moduleRequires);
		return moduleRequires;
	}

	static function requirePreludeStatements(registry:Null<RequireRegistry>):Array<RubyStatement> {
		if (registry == null) {
			return [];
		}
		var out:Array<RubyStatement> = [];
		for (value in registry.requireValues()) {
			out.push(RubyRawStatement("require " + quoteRubyStringForCode(value)));
		}
		for (value in registry.requireRelativeValues()) {
			out.push(RubyRawStatement("require_relative " + quoteRubyStringForCode(value)));
		}
		return out;
	}

	static function rubyExtensionStatements(meta:Null<haxe.macro.Type.MetaAccess>, ?owner:ClassType):Array<RubyStatement> {
		return [for (line in rubyExtensionLines(meta, owner)) RubyRawStatement(line)];
	}

	static function rubyExtensionLines(meta:Null<haxe.macro.Type.MetaAccess>, ?owner:ClassType):Array<String> {
		var lines:Array<String> = [];
		appendRubyExtensionLines(lines, meta, ":rubyInclude", "include", owner);
		appendRubyExtensionLines(lines, meta, ":rubyPrepend", "prepend", owner);
		appendRubyExtensionLines(lines, meta, ":rubyExtend", "extend", owner);
		return lines;
	}

	static function appendRubyExtensionLines(lines:Array<String>, meta:Null<haxe.macro.Type.MetaAccess>, metaName:String, rubyKeyword:String,
			?owner:ClassType):Void {
		if (meta == null || meta.extract == null) {
			return;
		}
		for (entry in meta.extract(metaName)) {
			if (entry.params == null || entry.params.length == 0) {
				continue;
			}
			var moduleName = rubyExtensionModuleName(entry.params[0], owner);
			if (moduleName != null && moduleName != "") {
				lines.push(rubyKeyword + " " + moduleName);
			}
		}
	}

	static function rubyExtensionModuleName(expr:haxe.macro.Expr, ?owner:ClassType):Null<String> {
		var path = metadataTypePath(expr);
		if (path == null) {
			return null;
		}
		return switch (rubyExtensionContractType(path, owner)) {
			case TInst(ref, _):
				var contract = ref.get();
				rubyMixinModuleName(contract.meta) ?? rubyNativeName(contract.meta) ?? rubyConstantPath(contract.pack, contract.name);
			case _:
				null;
		}
	}

	static function rubyExtensionContractType(path:String, ?owner:ClassType):Null<haxe.macro.Type> {
		var resolved = tryGetType(path);
		if (resolved != null || owner == null || path.indexOf(".") != -1 || owner.module == null || owner.module == "") {
			return resolved;
		}
		return tryGetType(owner.module + "." + path);
	}

	static function tryGetType(path:String):Null<haxe.macro.Type> {
		try {
			return Context.getType(path);
		} catch (_:Dynamic) {
			return null;
		}
	}

	static function rubyMixinModuleName(meta:Null<haxe.macro.Type.MetaAccess>):Null<String> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(":rubyMixin");
		if (entries.length == 0) {
			entries = meta.extract(":rubyModule");
		}
		if (entries.length == 0) {
			entries = meta.extract(":rubyConcern");
		}
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return null;
		}
		return rubyMixinModuleParam(entries[0].params[0]);
	}

	static function rubyMixinModuleParam(expr:haxe.macro.Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CString(value, _)) if (value.length > 0):
				value;
			case EObjectDecl(fields):
				var moduleName:Null<String> = null;
				for (field in (fields : Array<RubyMetadataField>)) {
					if (field.field == "module") {
						moduleName = metadataStringLiteral(field.expr);
					}
				}
				moduleName;
			case _:
				null;
		}
	}

	static function metadataTypePath(expr:haxe.macro.Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CIdent(name)): name;
			case EField(target, field):
				var parent = metadataTypePath(target);
				parent == null ? null : parent + "." + field;
			case _:
				null;
		}
	}

	static function wrapInModules(pack:Array<String>, statement:RubyStatement):RubyStatement {
		if (pack == null || pack.length == 0) {
			return statement;
		}
		var wrapped = statement;
		var i = pack.length - 1;
		while (i >= 0) {
			var constant = rubyConstantName(pack[i]);
			wrapped = i == 0
				&& pack[i] == "sys" ? RubyClassDecl(constant,
					[wrapped]) : isPrivateImplementationPackPart(pack[i]) ? wrapInPrivateImplementationOwner(pack, i, constant,
					wrapped) : RubyModuleDecl(constant, [wrapped]);
			i -= 1;
		}
		return wrapped;
	}

	static function isPrivateImplementationPackPart(part:String):Bool {
		return part != null && part.length > 1 && part.charAt(0) == "_";
	}

	static function wrapInPrivateImplementationOwner(pack:Array<String>, index:Int, constant:String, wrapped:RubyStatement):RubyStatement {
		// Haxe stores private module implementation types in packages named
		// after the owner, such as haxe.ds._List.ListIterator or _Any.Any_Impl_.
		// Ruby constants care about the owner's runtime kind: classes reopen
		// with `class`, while abstracts/enums/interfaces reopen with `module`.
		return privateImplementationOwnerIsClass(pack, index) ? RubyClassDecl(constant, [wrapped]) : RubyModuleDecl(constant, [wrapped]);
	}

	static function privateImplementationOwnerIsClass(pack:Array<String>, index:Int):Bool {
		var ownerPack = pack.slice(0, index);
		ownerPack.push(pack[index].substr(1));
		try {
			return switch (Context.getType(ownerPack.join("."))) {
				case TInst(t, _): var classType = t.get(); !classType.isInterface && !isRubyModuleType(classType) && fullTypeName(classType.pack,
						classType.name) != "Math";
				case _:
					false;
			}
		} catch (_:Dynamic) {
			return false;
		}
	}

	static function fullTypeName(pack:Array<String>, name:String):String {
		if (pack == null || pack.length == 0) {
			return name;
		}
		return pack.concat([name]).join(".");
	}

	static function rubyConstantName(raw:String):String {
		return RubyNaming.toConstantName(raw);
	}

	static function compileMethod(field:ClassFuncData, ?owner:ClassType):RubyStatement {
		return compileMethodAs(field, field.isStatic, owner);
	}

	static function compileMethodAs(field:ClassFuncData, emitStatic:Bool, ?owner:ClassType):RubyStatement {
		var effective = owner == null
			|| field.isStatic ? null : RubyCallableHierarchy.resolveDefinition(owner, field.field, field.field.pos);
		var contract = effective == null ? RubyCallableShape.resolve(field.field, field.field.pos) : effective.contract;
		var callablePlan = RubyCallablePlan.resolve(field, contract);
		var directYieldVariableId = RubyCallablePlan.directYieldVariableId(callablePlan);
		var keywordArg = contract.hasKwargs ? field.args[contract.kwargsIndex] : null;
		var keywordVariable = keywordArg == null ? null : keywordArg.tvar;
		var materializeKeywordCarrier = RubyCallablePlan.materializesKeywords(callablePlan);

		return withLocalNameScope([], () -> {
			// Required Ruby keyword labels also become local variables. Reserve those
			// exact names before assigning Haxe locals so a positional/local collision
			// receives the compiler's normal deterministic suffix instead of producing
			// an invalid duplicate Ruby parameter.
			for (keyword in contract.keywordFields) {
				if (!keyword.optional) {
					reserveLocalName(keyword.rubyName);
				}
			}
			for (index => arg in field.args) {
				if (arg.tvar == null) {
					continue;
				}
				if (contract.hasKwargs && index == contract.kwargsIndex && !materializeKeywordCarrier) {
					continue;
				}
				if (directYieldVariableId != null && arg.tvar.id == directYieldVariableId) {
					continue;
				}
				localName(arg.tvar);
			}

			var name = effective == null ? rubyFieldName(field.field.name, field.field.meta, field.classType) : effective.rubyName;
			if (!emitStatic && field.field.name == "new") {
				name = "initialize";
			}
			if (emitStatic) {
				name = "self." + name;
			}
			var args:Array<RubyMethodParameter> = [];
			var capturedBlockName:Null<String> = null;
			var optionalKeywordFields = [for (keyword in contract.keywordFields) if (keyword.optional) keyword];
			var optionalBucketName:Null<String> = optionalKeywordFields.length == 0 ? null : allocateSyntheticLocalName("optional_keywords");
			for (index => arg in field.args) {
				if (contract.hasKwargs && index == contract.kwargsIndex) {
					for (keyword in contract.keywordFields) {
						if (!keyword.optional) {
							args.push(RubyRequiredKeywordParameter(keyword.rubyName));
						}
					}
					if (optionalBucketName != null) {
						args.push(RubyKeywordRestParameter(optionalBucketName));
					}
					continue;
				}
				if (contract.hasBlockArg && index == contract.blockIndex) {
					if (RubyCallablePlan.capturesBlock(callablePlan)) {
						capturedBlockName = methodArgName(arg);
						args.push(RubyBlockParameter(capturedBlockName));
					}
					continue;
				}
				args.push(methodArgParameter(arg));
			}
			var keywordBinding:Null<ActiveRubyKeywordCarrier> = null;
			if (keywordVariable != null) {
				keywordBinding = {
					variableId: keywordVariable.id,
					materialized: materializeKeywordCarrier,
					carrierLocalName: materializeKeywordCarrier ? localName(keywordVariable) : "",
					optionalBucketName: optionalBucketName,
					fields: contract.keywordFields
				};
			}
			// The active variable ID lets ordinary Haxe `block(value)` expressions
			// lower to `yield(value)` without exposing yield as a second authoring
			// API. Captured/optional blocks keep their local and compile to `.call`.
			var callableContext:ActiveRubyCallableContext = {
				plan: callablePlan,
				keywordBinding: keywordBinding
			};
			var body = withActiveRubyMethodName(field.field.name, () -> withActiveRubyCallableContext(callableContext, () -> compileFunctionBody(field.expr)));
			var entry:Array<RubyStatement> = [];
			if (keywordBinding != null) {
				entry = compileOwnedKeywordEntry(name, keywordBinding, optionalKeywordFields);
			}
			if (capturedBlockName != null && !contract.blockOptional) {
				// Ruby permits an omitted `&block`, but the Haxe parameter is required.
				// Fail at the public Ruby boundary before nil can be stored/returned or
				// forwarded somewhere that obscures the declaration responsible.
				entry.push(RubyIfStmt(RubyBinary("==", RubyLocal(capturedBlockName), RubyNil), [
					RubyKernelCallLowering.raiseArgumentError(RubyString("required block missing for " + name), shadowedKernelNames)
				], null));
			}
			return RubyMethodDecl(name, args, entry.concat(RubyDefaultArguments.nilGuards(args)).concat(body));
		});
	}

	/**
		Haxe `dynamic function` fields remain assignable after declaration. Ruby
		methods are not fields, so expose receiver-local callback storage plus a
		writer that installs a dispatch wrapper while retaining the default method.
	**/
	static function compileDynamicMethodSetter(field:ClassFuncData, emitStatic:Bool):RubyStatement {
		var name = rubyFieldName(field.field.name, null, field.classType);
		var storageName = "@__hx_dynamic_" + name;
		var valueMethodName = (emitStatic ? "self." : "") + dynamicMethodValueName(name);
		var methodName = (emitStatic ? "self." : "") + name + "=";
		return
			RubyRawStatement('def ${valueMethodName}()\n  return ${storageName} if instance_variable_defined?(:${storageName})\n  method(:${name})\nend\ndef ${methodName}(callable)\n  ${storageName} = callable\n  define_singleton_method(:${name}) do |*args|\n    callable.call(*args)\n  end\nend');
	}

	static function isDynamicMethod(field:ClassFuncData):Bool {
		return switch (field.kind) {
			case MethDynamic: true;
			case _: false;
		}
	}

	static function dynamicMethodValueName(methodName:String):String {
		return "__hx_dynamic_" + methodName + "_value";
	}

	static function methodArgParameter(arg:ClassFuncArg):RubyMethodParameter {
		var argName = methodArgName(arg);
		if (RubyCallableShape.isRestType(arg.type)) {
			return RubyRestParameter(argName);
		}
		if (!arg.opt) {
			return RubyRequiredParameter(argName);
		}
		var defaultValue = arg.expr == null ? RubyNil : compileExpr(arg.expr);
		return RubyOptionalParameter(argName, defaultValue);
	}

	static function methodArgName(arg:ClassFuncArg):String {
		return arg.tvar == null ? RubyNaming.toLocalName(arg.getName()) : localName(arg.tvar);
	}

	/**
		Builds the definition-side entry contract for optional and materialized kwargs.

		Ruby itself rejects unknown keys when every keyword is explicit. Optional
		fields instead live in `**optional_keywords` so the Haxe body can distinguish
		an omitted field from an explicitly supplied `nil`; that bucket therefore
		needs a small allow-list check. The string-key carrier is rebuilt only when
		the body uses the anonymous object as a value or mutates it.
	**/
	static function compileOwnedKeywordEntry(methodName:String, binding:ActiveRubyKeywordCarrier,
			optionalFields:Array<RubyKeywordFieldContract>):Array<RubyStatement> {
		var entry:Array<RubyStatement> = [];
		if (optionalFields.length > 0 && binding.optionalBucketName != null) {
			entry.push(RubyComment("Preserve optional keyword presence separately from explicit nil and reject undeclared keys."));
			var unknownName = allocateSyntheticLocalName("unknown_keywords");
			entry.push(RubyAssign(RubyLocal(unknownName),
				RubyBinary("-", RubyCall(RubyLocal(binding.optionalBucketName), "keys", []),
					RubyArray([for (field in optionalFields) RubySymbol(field.rubyName)]))));
			entry.push(RubyIfStmt(RubyUnary("!", RubyCall(RubyLocal(unknownName), "empty?", [])), [
				RubyKernelCallLowering.raiseArgumentError(RubyBinary("+", RubyString("unknown keyword(s) for " + methodName + ": "),
					RubyCall(RubyLocal(unknownName), "inspect", [])),
					shadowedKernelNames)
			], null));
		}
		if (!binding.materialized) {
			return entry;
		}

		// This comment is emitted with the otherwise avoidable carrier local. It
		// tells Ruby readers why the compiler cannot keep the method as direct
		// keyword-local code at this particular source method.
		entry.push(RubyComment("Rebuild the typed Haxe keyword carrier because this method uses it as a value."));
		entry.push(RubyAssign(RubyLocal(binding.carrierLocalName), RubyHash([
			for (field in binding.fields)
				if (!field.optional) {key: field.haxeName, value: RubyLocal(field.rubyName)}
		])));
		if (binding.optionalBucketName != null) {
			for (field in optionalFields) {
				entry.push(RubyIfStmt(RubyCall(RubyLocal(binding.optionalBucketName), "key?", [RubySymbol(field.rubyName)]), [
					RubyAssign(RubyIndex(RubyLocal(binding.carrierLocalName), RubyString(field.haxeName)),
						RubyIndex(RubyLocal(binding.optionalBucketName), RubySymbol(field.rubyName)))
				], null));
			}
		}
		return entry;
	}

	static function compileRailsModelMethod(field:ClassFuncData, classType:ClassType):RubyStatement {
		if (!field.isStatic && field.field.name == "new") {
			return RubyRawStatement("def initialize(*args, **kwargs)\n  args = args + [kwargs] unless kwargs.empty?\n  super(*args)\nend");
		}
		return compileMethod(field, classType);
	}

	static function compileRailsTestMethod(field:ClassFuncData, adapter:RailsTestAdapter):RubyStatement {
		return withLocalNameScope([for (arg in field.args) if (arg.tvar != null) arg.tvar], () -> {
			return withRailsTestAdapter(adapter, () -> RubyRawStatement(renderRailsTestBlock("test", railsTestDescription(field), field.expr, adapter)));
		});
	}

	static function railsTestDescription(field:ClassFuncData):String {
		var label = metaStringValue(field.field.meta, ":test");
		if (label != null) {
			return label;
		}
		var name = RubyNaming.toMethodName(field.field.name);
		if (StringTools.startsWith(name, "test_")) {
			name = name.substr("test_".length);
		}
		return StringTools.replace(name, "_", " ");
	}

	static function compileRailsModelScope(field:ClassFuncData, classType:ClassType):String {
		validateRailsModelScope(field, false);
		var name = railsScopeName(field, ":railsScope");
		var lambda = railsScopeLambda(field, classType);
		return "scope :" + RubyNaming.toMethodName(name) + ", " + lambda;
	}

	static function compileRailsModelDefaultScope(field:ClassFuncData, classType:ClassType):String {
		validateRailsModelScope(field, true);
		return "default_scope " + railsScopeLambda(field, classType);
	}

	static function validateRailsModelScope(field:ClassFuncData, defaultScope:Bool):Void {
		var label = defaultScope ? "@:railsDefaultScope" : "@:railsScope";
		if (!field.isStatic) {
			Context.error(label + " must annotate a static model method.", field.field.pos);
		}
		if (field.field.name == "new") {
			Context.error(label + " cannot annotate a constructor.", field.field.pos);
		}
		if (field.expr == null) {
			Context.error(label + " requires a typed method body.", field.field.pos);
		}
		if (defaultScope && field.args.length > 0) {
			Context.error("@:railsDefaultScope methods cannot take arguments.", field.field.pos);
		}
	}

	static function railsScopeName(field:ClassFuncData, metaName:String):String {
		var explicit = metaStringValue(field.field.meta, metaName);
		if (explicit != null) {
			return explicit;
		}
		return field.field.name;
	}

	static function railsScopeLambda(field:ClassFuncData, classType:ClassType):String {
		return withLocalNameScope([for (arg in field.args) if (arg.tvar != null) arg.tvar], () -> {
			var args = [
				for (arg in field.args)
					arg.tvar == null ? RubyNaming.toLocalName(arg.getName()) : localName(arg.tvar)
			];
			var body = [
				for (line in renderStatements(compileRubyBlockBody(field.expr)))
					normalizeRailsScopeBody(line, classType)
			];
			if (canRenderInlineBlock(body)) {
				var prefix = args.length == 0 ? " " : "(" + args.join(", ") + ") ";
				return "->" + prefix + "{ " + body[0] + " }";
			}
			var lines = [args.length == 0 ? "lambda do" : "lambda do |" + args.join(", ") + "|"];
			appendIndentedLines(lines, body, 1);
			lines.push("end");
			return lines.join("\n");
		});
	}

	static function normalizeRailsScopeBody(line:String, classType:ClassType):String {
		var prefix = rubyClassConstantPath(classType) + ".";
		return StringTools.startsWith(line, prefix) ? line.substr(prefix.length) : line;
	}

	static function compileVarField(field:ClassVarData, ?lateInits:Array<String>):RubyStatement {
		return withLocalNameScope([], () -> {
			var name = RubyMemberNames.lookup(field.classType, field.field.name) ?? RubyNaming.toLocalName(field.field.name);
			if (!field.isStatic) {
				return RubyRawStatement("attr_accessor :" + name);
			}
			// Static fields can retain their typed initializer directly on the class
			// field (notably enum-abstract constants such as XmlType.Element). Prefer
			// that lossless expression before falling back to Reflaxe's recovered
			// constructor assignment or the untyped `@:value` metadata.
			var init = field.field.expr() ?? field.findDefaultExpr();
			var initExpr = init == null ? compileUntypedDefaultExpr(field.classType, field.field.type, field.getDefaultUntypedExpr()) : compileExpr(init);
			var assignment = "@" + name + " = " + reflaxe.ruby.ast.RubyASTPrinter.printExpr(initExpr);
			if (lateInits == null || init == null) {
				return RubyRawStatement("class << self\n  attr_accessor :" + name + "\nend\n" + assignment);
			}
			// RubyStaticInitOrder places the assignment; only the accessor stays
			// here. A field without an initializer keeps its inline `nil`, which
			// must not overwrite a value that another class stored earlier.
			lateInits.push(assignment);
			return RubyRawStatement("class << self\n  attr_accessor :" + name + "\nend");
		});
	}

	static function compileMathConstantField(name:String, value:String):RubyStatement {
		// A reader over a class-level variable, like any static var: `HXRuby.reflect_field` reads the variable, where a method would come back as a Method.
		var reader = RubyNaming.toMethodName(name);
		return RubyRawStatement("class << self\n  attr_reader :" + reader + "\nend\n@" + reader + " = " + value);
	}

	static function typeNameMetadata(name:String):RubyStatement {
		return RubyRawStatement("def self.__hx_name()\n  " + quoteRubyStringForCode(name) + "\nend");
	}

	static function typeFieldsMetadata(classType:ClassType, instanceNames:Array<String>, staticNames:Array<String>):RubyStatement {
		var instanceFields = [for (name in instanceNames) quoteRubyStringForCode(name)].join(", ");
		var staticFields = [for (name in staticNames) quoteRubyStringForCode(name)].join(", ");
		return RubyRawStatement("def self.__hx_fields()\n  {instance: ["
			+ instanceFields
			+ "], static: ["
			+ staticFields
			+ "]}\nend"
			+ RubyMemberNames.reflectionMetadata(classType, quoteRubyStringForCode));
	}

	static function haxeClassFieldNames(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>, isStatic:Bool):Array<String> {
		var names:Array<String> = [];
		for (field in varFields) {
			if (field.isStatic == isStatic) {
				addHaxeClassFieldName(names, field.field.getHaxeName());
			}
		}
		for (field in funcFields) {
			var name = field.field.getHaxeName();
			if (field.isStatic == isStatic && name != "new" && name != "__init__" && field.property == null) {
				addHaxeClassFieldName(names, name);
			}
		}
		names.sort(Reflect.compare);
		return names;
	}

	static function addHaxeClassFieldName(names:Array<String>, name:String):Void {
		if (names.indexOf(name) == -1) {
			names.push(name);
		}
	}

	static function compileEnumBody(enumType:EnumType, options:Array<EnumOptionData>):Array<RubyStatement> {
		var out:Array<RubyStatement> = [typeNameMetadata(fullTypeName(enumType.pack, enumType.name))];
		var index = 0;
		var metadata:Array<String> = [];
		for (option in options) {
			var ctorName = RubyNaming.toConstantName(option.name);
			var methodName = RubyNaming.toMethodName(option.name);
			var argNames = [for (arg in option.args) RubyNaming.toLocalName(arg.name)];
			// Haxe optional enum payloads may be omitted; Ruby defaults preserve that
			// call shape while the generated Data record still stores the resulting nil.
			var argSignatures = [
				for (index => arg in option.args)
					arg.opt ? argNames[index] + " = nil" : argNames[index]
			];
			metadata.push("{name: " + quoteRubyStringForCode(option.name) + ", index: " + Std.string(index) + ", method: " + rubySymbolLiteral(methodName)
				+ ", arity: " + Std.string(argNames.length) + "}");
			var dataFields = argNames.concat(["__hx_tag", "__hx_index"]);
			out.push(RubyRawStatement(ctorName + " = Data.define(" + [for (name in dataFields) ":" + name].join(", ") + ")"));
			var ctorArgs = argNames.concat([quoteRubyStringForCode(option.name), Std.string(index)]);
			out.push(RubyRawStatement("def self." + methodName + "(" + argSignatures.join(", ") + ")\n  " + ctorName + ".new(" + ctorArgs.join(", ") +
				")\nend"));
			index++;
		}
		out.insert(1, RubyRawStatement("def self.__hx_constructs()\n  [" + metadata.join(", ") + "]\nend"));
		if (out.length == 0) {
			out.push(RubyComment("empty enum"));
		}
		return out;
	}

	static function isMacroOnlyRuntimeType(pack:Array<String>):Bool {
		return isHaxeMacroPack(pack) || (pack.length >= 2 && pack[0] == "rails" && pack[1] == "macros");
	}

	static function isHaxeMacroPack(pack:Array<String>):Bool {
		return pack.length >= 2 && pack[0] == "haxe" && pack[1] == "macro";
	}

	static function shouldSuppressRailsRubyType(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Bool {
		if (isRailsArtifactType(classType)) {
			return false;
		}
		if (classType.isExtern) {
			return true;
		}
		if (RailsStdSupport.isCompilerInternalType(classType.pack)) {
			railsStdSupport.registerCompilerInternal(rubyClassConstantPath(classType), fullTypeName(classType.pack, classType.name));
			return true;
		}
		// Std candidates are pruned by reference instead, so an interface such as
		// haxe.IMap survives. Other std classes here are the erased `rails.*` facades.
		var std = RailsStdSupport.isStdRubyType(classType.pack, classType.name);
		// An inline-only class that code still names keeps its constant.
		return !railsStdSupport.isolating
			&& (std
				|| (RubyErasedTypes.isInlineOnlySupportType(varFields, funcFields) && !RailsRuntimeConstants.isNamedByCode(classType)));
	}

	static function isRailsArtifactType(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":railsTest")
			|| hasMeta(classType.meta, ":railsMailerPreview")
			|| hasMeta(classType.meta, ":railsRoutes")
			|| hasMeta(classType.meta, ":railsMigration")
			|| hasMeta(classType.meta, ":railsTemplate")
			|| hasMeta(classType.meta, ":railsModel")
			|| isRailsControllerType(classType)
			|| isRailsMailerType(classType)
			|| hasMeta(classType.meta, ":railsJob")
			|| hasMeta(classType.meta, ":railsChannel")
			|| hasMeta(classType.meta, ":railsCableConnection");
	}

	static function isRailsControllerType(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":railsController") || hasMeta(classType.meta, ":railsApplicationController");
	}

	static function isRailsMailerType(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":railsMailer") || inheritedRailsMailerSuperclass(classType) != null;
	}

	static function inheritedRailsMailerSuperclass(classType:ClassType):Null<String> {
		var superClass = classType.superClass;
		while (superClass != null) {
			var superType = superClass.t.get();
			var superclass = metaStringParam(superType.meta, ":railsMailerSuperclass", 0);
			if (superclass != null) {
				return superclass;
			}
			superClass = superType.superClass;
		}
		return null;
	}

	/**
		Compiles one Haxe std type for Rails output as a candidate. Its runtime
		needs stay out of the build until `finalizeRailsStdSupport` learns that
		the output refers to the type; an unused std type must not add files.
	**/
	function compileRailsStdType(pack:Array<String>, name:String, constantPath:String, compile:() -> Null<RubyFile>):Null<RubyFile> {
		var saved = RailsStdSupport.needs(needsCoreRuntime, needsDataDefine, needsHxException, requireRegistry);
		needsCoreRuntime = needsDataDefine = needsHxException = false;
		requireRegistry = new RequireRegistry();
		var file = railsStdSupport.isolate(compile);
		if (file != null) {
			var needs = RailsStdSupport.needs(needsCoreRuntime, needsDataDefine, needsHxException, requireRegistry);
			railsStdSupport.register(rememberRubyPath(pack, name), constantPath, fullTypeName(pack, name), needs);
		}
		needsCoreRuntime = saved.core;
		needsDataDefine = saved.dataDefine;
		needsHxException = saved.hxException;
		requireRegistry = saved.requires;
		return file;
	}

	/**
		Drops the printed std candidates that no Rails output refers to, fails
		the compile for a reference Ruby could not resolve, and writes the
		initializer that loads the kept files. Returns the files to write.
	**/
	function finalizeRailsStdSupport(printed:Array<DataAndFileInfo<StringOrBytes>>):Array<DataAndFileInfo<StringOrBytes>> {
		var plan = railsStdSupport.resolve(printed, options.fileOutputExtension, extraFiles, needsActiveRecordMaps, classes.length, realizeRailsStdType);
		if (Context.defined("reflaxe_ruby_stats")) {
			Context.info(railsStdSupport.statsLine(plan), Context.currentPos());
		}
		emittedRubyPaths = emittedRubyPaths.filter(path -> !railsStdSupport.owns(path));
		needsCoreRuntime = needsCoreRuntime || plan.needs.core;
		needsDataDefine = needsDataDefine || plan.needs.dataDefine;
		needsHxException = needsHxException || plan.needs.hxException;
		requireRegistry.addAll(plan.needs.requires);
		if (plan.kept.length > 0) {
			var runtime = RailsStdSupport.runtimeFiles(needsCoreRuntime, needsDataDefine, needsHxException);
			setRailsExtraFile(RailsStdSupport.INITIALIZER_PATH,
				RailsStdSupport.initializer(outputRelativeDir(null, false), [for (file in runtime) outputRelativePath(file, true)].concat(plan.kept),
					quoteRubyStringForCode),
				Context.currentPos());
		}
		writeRuntimeAndRunner(plan.kept);
		return plan.outputs;
	}

	function setRubyOutputPath(pack:Array<String>, typeName:String, constantPath:String, pos:haxe.macro.Expr.Position):String {
		setOutputFileName(RubyOutputLayout.outputFileName(pack, typeName));
		setOutputFileDir(outputRelativeDir(RubyNaming.fileDir(pack), !RailsStdSupport.isStdRubyType(pack, typeName)));
		var path = rememberRubyPath(pack, typeName);
		RubyOutputLayout.claim(path, constantPath, fullTypeName(pack, typeName), pos);
		return path;
	}

	function setRubyOutputPathForClass(classType:ClassType):Void {
		var railsNativePath = railsNativeRubyPath(classType);
		if (railsNativePath != null) {
			setRubyOutputFilePath(railsNativePath, true);
			RubyOutputLayout.claim(railsNativePath, rubyClassConstantPath(classType), fullTypeName(classType.pack, classType.name), classType.pos,
				RailsArtifactNamespace.collisionWayOut(railsNativeRoot(classType) ?? "channels"));
		}
		var path = railsNativePath ?? setRubyOutputPath(classType.pack, classType.name, rubyClassConstantPath(classType), classType.pos);
		// A compiled std type is not recorded: std files load first, from their own root.
		if (buildContext.railsMode && !railsStdSupport.isolating) {
			RubyStaticInitOrder.recordOutput(classType, path, railsNativePath != null);
		}
	}

	function setRubyOutputFilePath(path:String, appOwned:Bool):Void {
		var normalized = normalizeRubyOutputFilePath(path);
		var withoutExt = StringTools.endsWith(normalized, ".rb") ? normalized.substr(0, normalized.length - 3) : normalized;
		var slash = withoutExt.lastIndexOf("/");
		if (slash < 0) {
			setOutputFileName(withoutExt);
			setOutputFileDir(null);
		} else {
			setOutputFileName(withoutExt.substr(slash + 1));
			setOutputFileDir(withoutExt.substr(0, slash));
		}
		rememberRubyPathFromPath(StringTools.endsWith(normalized, ".rb") ? normalized : normalized + ".rb", appOwned);
	}

	function rememberRubyPath(pack:Array<String>, typeName:String):String {
		var path = rubyPathOf(pack, typeName);
		rememberRubyPathFromPath(path, !RailsStdSupport.isStdRubyType(pack, typeName));
		return path;
	}

	function rubyPathOf(pack:Array<String>, typeName:String):String {
		var path = RubyOutputLayout.outputFileName(pack, typeName) + ".rb";
		var dir = outputRelativeDir(RubyNaming.fileDir(pack), !RailsStdSupport.isStdRubyType(pack, typeName));
		return dir != null && dir != "" ? dir + "/" + path : path;
	}

	/**
		The list for the late static initializers of a Rails artifact class, or
		null when they stay inline. An initializer that calls a method of its
		own class runs below the methods (`RubyStaticInitOrder.placement`).
	**/
	static function railsArtifactLateInits(classType:ClassType):Null<Array<String>> {
		return RubyStaticInitOrder.placement(classType, false) == Inline ? null : [];
	}

	static function railsArtifactLateInitLines(classType:ClassType, lateInits:Null<Array<String>>):Array<String> {
		return lateInits == null ? [] : renderStatements(RubyStaticInitOrder.lateStatements(classType, rubyClassConstantPath(classType),
			RubyStaticInitOrder.placement(classType, false), lateInits));
	}

	function rememberRubyPathFromPath(path:String, appOwned:Bool):Void {
		if (emittedRubyPaths.indexOf(path) == -1) {
			emittedRubyPaths.push(path);
		}
		if (appOwned && emittedAppRubyPaths.indexOf(path) == -1) {
			emittedAppRubyPaths.push(path);
		}
	}

	function railsNativeRubyPath(classType:ClassType):Null<String> {
		if (!buildContext.usesRailsNativeLayout()) {
			return null;
		}
		if (hasMeta(classType.meta, ":railsCableConnection")) {
			return "app/channels/application_cable/connection.rb";
		}
		var root = railsNativeRoot(classType);
		return root == null ? null : RailsArtifactNamespace.outputPath(classType.pack, root, classType.name);
	}

	static function normalizeRubyOutputFilePath(path:String):String {
		var normalized = StringTools.trim(path == null ? "" : path).split("\\").join("/");
		while (StringTools.startsWith(normalized, "/")) {
			normalized = normalized.substr(1);
		}
		while (normalized.indexOf("//") != -1) {
			normalized = StringTools.replace(normalized, "//", "/");
		}
		return normalized;
	}

	/**
		Rails-native output declares `class Admin::PostsController`, the compact form
		of the Rails generators: Zeitwerk defines `Admin` from the directory, and a
		nested `module Admin` would raise when `Admin` is a class (a Devise model).
	**/
	function railsArtifactClassName(classType:ClassType):String {
		return buildContext.usesRailsNativeLayout() ? rubyClassConstantPath(classType) : RubyNaming.toConstantName(classType.name);
	}

	function railsArtifactStatement(classType:ClassType, statement:RubyStatement):RubyStatement {
		return buildContext.usesRailsNativeLayout() ? statement : wrapInModules(classType.pack, statement);
	}

	function addRuntimeCoreRequireIfNeeded(moduleRequires:RequireRegistry, classType:ClassType, callsBefore:Int):Void {
		if (hxrubyCallCount <= callsBefore) {
			return;
		}
		if (buildContext.usesRailsNativeLayout()) {
			var sourcePath = railsNativeRubyPath(classType);
			if (sourcePath == null) {
				return;
			}
			moduleRequires.addRequireRelative(relativeRequirePath(sourcePath, outputRelativePath("hxruby/core.rb", true)));
			return;
		}
		moduleRequires.addRequireRelative(rubyRequireRelativePathFrom(classType.pack, ["hxruby"], "core"));
	}

	static function relativeRequirePath(fromFile:String, toFile:String):String {
		var fromDir = pathDir(normalizeRubyOutputFilePath(fromFile));
		var toPath = normalizeRubyOutputFilePath(StringTools.endsWith(toFile, ".rb") ? toFile.substr(0, toFile.length - 3) : toFile);
		var fromParts = splitPath(fromDir);
		var toParts = splitPath(toPath);
		var common = 0;
		while (common < fromParts.length && common < toParts.length && fromParts[common] == toParts[common]) {
			common++;
		}
		var out = new Array<String>();
		for (_ in common...fromParts.length) {
			out.push("..");
		}
		for (i in common...toParts.length) {
			out.push(toParts[i]);
		}
		return out.length == 0 ? "." : out.join("/");
	}

	static function pathDir(path:String):String {
		var slash = path.lastIndexOf("/");
		return slash < 0 ? "" : path.substr(0, slash);
	}

	static function splitPath(path:String):Array<String> {
		return [for (part in path.split("/")) if (part != "") part];
	}

	function railsControllerSuperclass(classType:ClassType):String {
		if (isRailsApplicationController(classType)) {
			return "ActionController::Base";
		}
		if (classType.superClass != null) {
			var superclass = classType.superClass.t.get();
			if (fullTypeName(superclass.pack, superclass.name) != "rails.action_controller.Base") {
				return rubyNativeName(superclass.meta) ?? rubyClassConstantPath(superclass);
			}
		}
		return buildContext.usesRailsNativeLayout() ? "ApplicationController" : "ActionController::Base";
	}

	static function isRailsApplicationController(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":railsApplicationController")
			|| (classType.pack.length == 1 && classType.pack[0] == "controllers" && classType.name == "ApplicationController");
	}

	function compileRailsControllerImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			moduleRequires:RequireRegistry):RubyFile {
		var hxrubyCallsBefore = hxrubyCallCount;
		validateRequiredControllerFilters(varFields, funcFields);
		var body:Array<String> = [];
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		body = body.concat(railsControllerLifecycleLines(classType, varFields));
		body = body.concat(railsControllerFilterLines(funcFields));
		var lateInits = railsArtifactLateInits(classType);
		for (field in varFields) {
			if (isRailsControllerLifecycleField(field)) {
				continue;
			}
			body = body.concat(renderStatements([compileVarField(field, lateInits)]));
		}
		for (field in funcFields) {
			if (field.field.name == "new" || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileMethod(field, classType)]));
		}
		body = body.concat(railsArtifactLateInitLines(classType, lateInits));
		if (body.length == 0) {
			body.push("# Rails controller generated by reflaxe.ruby");
		}

		var lines = [
			"class " + railsArtifactClassName(classType) + " < " + railsControllerSuperclass(classType)
		];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails controller output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	function compileRailsMailerImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			moduleRequires:RequireRegistry):RubyFile {
		var hxrubyCallsBefore = hxrubyCallCount;
		var body:Array<String> = [];
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		var lateInits = railsArtifactLateInits(classType);
		for (field in varFields) {
			if (hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileVarField(field, lateInits)]));
		}
		for (field in funcFields) {
			if (field.field.name == "new" || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileMethod(field, classType)]));
		}
		body = body.concat(railsArtifactLateInitLines(classType, lateInits));
		if (body.length == 0) {
			body.push("# Rails mailer generated by reflaxe.ruby");
		}

		var superclass = inheritedRailsMailerSuperclass(classType) ?? "ActionMailer::Base";
		var lines = ["class " + railsArtifactClassName(classType) + " < " + superclass];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails mailer output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	function compileRailsJobImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>, moduleRequires:RequireRegistry):RubyFile {
		var hxrubyCallsBefore = hxrubyCallCount;
		var body:Array<String> = [];
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		body = body.concat(railsJobLifecycleLines(varFields));
		body = body.concat(railsJobMetadataLines(classType));
		var lateInits = railsArtifactLateInits(classType);
		for (field in varFields) {
			if (isRailsJobLifecycleField(field)) {
				continue;
			}
			body = body.concat(renderStatements([compileVarField(field, lateInits)]));
		}
		for (field in funcFields) {
			if (field.field.name == "new" || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileMethod(field, classType)]));
		}
		body = body.concat(railsArtifactLateInitLines(classType, lateInits));
		if (body.length == 0) {
			body.push("# Rails job generated by reflaxe.ruby");
		}

		var lines = ["class " + railsArtifactClassName(classType) + " < ActiveJob::Base"];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails job output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	function compileRailsChannelImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			moduleRequires:RequireRegistry):RubyFile {
		var hxrubyCallsBefore = hxrubyCallCount;
		var body:Array<String> = [];
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		var lateInits = railsArtifactLateInits(classType);
		for (field in varFields) {
			body = body.concat(renderStatements([compileVarField(field, lateInits)]));
		}
		for (field in funcFields) {
			if (field.field.name == "new" || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileMethod(field, classType)]));
		}
		body = body.concat(railsArtifactLateInitLines(classType, lateInits));
		if (body.length == 0) {
			body.push("# Rails ActionCable channel generated by reflaxe.ruby");
		}

		var lines = ["class " + railsArtifactClassName(classType) + " < ActionCable::Channel::Base"];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails ActionCable channel output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	function compileRailsCableConnectionImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			moduleRequires:RequireRegistry):RubyFile {
		var hxrubyCallsBefore = hxrubyCallCount;
		var body:Array<String> = [];
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		body = body.concat(railsCableConnectionIdentifierLines(classType, varFields));
		var lateInits = railsArtifactLateInits(classType);
		for (field in varFields) {
			if (isRailsCableConnectionInternalField(field)) {
				continue;
			}
			body = body.concat(renderStatements([compileVarField(field, lateInits)]));
		}
		for (field in funcFields) {
			if (field.field.name == "new" || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			body = body.concat(renderStatements([compileMethod(field, classType)]));
		}
		body = body.concat(railsArtifactLateInitLines(classType, lateInits));
		if (body.length == 0) {
			body.push("# Rails ActionCable connection generated by reflaxe.ruby");
		}

		var lines = new Array<String>();
		if (buildContext.usesRailsNativeLayout()) {
			lines.push("module ApplicationCable");
			lines.push("  class Connection < ActionCable::Connection::Base");
			for (line in body) {
				lines.push("    " + line);
			}
			lines.push("  end");
			lines.push("end");
		} else {
			lines.push("class " + RubyNaming.toConstantName(classType.name) + " < ActionCable::Connection::Base");
			for (line in body) {
				lines.push("  " + line);
			}
			lines.push("end");
		}

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails ActionCable connection output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	static function railsCableConnectionIdentifierLines(classType:ClassType, varFields:Array<ClassVarData>):Array<String> {
		var identifiers = railsCableConnectionIdentifiersField(varFields);
		if (identifiers == null) {
			Context.error('@:railsCableConnection class ${classType.name} must declare `static final identifiers = { identifiedBy(...); }`. Use `[]` when no identifiers are needed.',
				classType.pos);
			return [];
		}
		if (!identifiers.isStatic) {
			Context.error("Rails ActionCable connection identifiers must be static: `static final identifiers = { identifiedBy(...); }`.",
				identifiers.field.pos);
			return [];
		}
		var expr = identifiers.field.expr();
		if (expr == null) {
			Context.error("Rails ActionCable connection identifiers must have a block initializer: `static final identifiers = { identifiedBy(...); }`.",
				identifiers.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		for (entry in railsCableConnectionIdentifierEntries(expr)) {
			var name = railsCableConnectionIdentifierDecl(entry);
			if (name.length > 0) {
				lines.push("identified_by " + rubySymbolLiteral(RubyNaming.toMethodName(name)));
			}
		}
		return lines;
	}

	static function railsCableConnectionIdentifiersField(varFields:Array<ClassVarData>):Null<ClassVarData> {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "identifiers") {
				found = field;
			}
		}
		return found;
	}

	static function isRailsCableConnectionInternalField(field:ClassVarData):Bool {
		return field.field.name == "identifiers" || isActionCableConnectionIdentifierType(field.field.type);
	}

	static function railsCableConnectionIdentifierEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			case TCall(_, _):
				[unwrapped];
			case _:
				Context.error("Rails ActionCable connection identifiers must be a Haxe block: `static final identifiers = { identifiedBy(...); }`.",
					unwrapped.pos);
				[];
		}
	}

	static function railsCableConnectionIdentifierDecl(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (isRailsCableConnectionDeclMarker(callee, "identifiedBy") && params.length == 1):
				actionCableConnectionIdentifierName(params[0]);
			case _:
				Context.error("Rails ActionCable connection identifier entries must be produced by rails.macros.CableConnectionDsl.identifiedBy(...).",
					expr.pos);
				"";
		}
	}

	static function isRailsCableConnectionDeclMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(classRef.get().pack,
					classRef.get().name) == "rails.action_cable.ConnectionDecl" && fieldRef.get().name == name;
			case _:
				false;
		}
	}

	static function railsJobMetadataLines(classType:ClassType):Array<String> {
		var lines:Array<String> = [];
		var queue = metaStringValue(classType.meta, ":queueAs");
		if (queue != null) {
			lines.push("queue_as " + rubySymbolLiteral(RubyNaming.toMethodName(queue)));
		}
		if (classType.meta != null && classType.meta.extract != null) {
			for (entry in classType.meta.extract(":retryOn")) {
				lines.push("retry_on " + railsJobExceptionConstant(entry.params, 0, "@:retryOn") + railsJobOptionsSuffix(entry.params, 1, "@:retryOn"));
			}
			for (entry in classType.meta.extract(":discardOn")) {
				lines.push("discard_on " + railsJobExceptionConstant(entry.params, 0, "@:discardOn"));
			}
		}
		return lines;
	}

	static function railsJobLifecycleLines(varFields:Array<ClassVarData>):Array<String> {
		var lifecycle = railsJobLifecycleField(varFields);
		if (lifecycle == null) {
			return [];
		}
		if (!lifecycle.isStatic) {
			Context.error("Rails job lifecycle must be static: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var expr = lifecycle.field.expr();
		if (expr == null) {
			Context.error("Rails job lifecycle must have a block initializer: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		for (entry in railsJobLifecycleEntries(expr)) {
			var decl = railsJobLifecycleDecl(entry);
			switch (decl.kind) {
				case "queue_as":
					lines.push("queue_as " + rubySymbolLiteral(RubyNaming.toMethodName(decl.queue)));
				case "retry_on":
					lines.push("retry_on " + decl.exception + railsJobLifecycleOptions(decl));
				case "discard_on":
					lines.push("discard_on " + decl.exception);
				case other:
					Context.error('Unsupported Rails job lifecycle declaration "$other". Use queueAs, retryOn, or discardOn.', entry.pos);
			}
		}
		return lines;
	}

	static function railsJobLifecycleField(varFields:Array<ClassVarData>):Null<ClassVarData> {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "lifecycle") {
				found = field;
			}
		}
		return found;
	}

	static function isRailsJobLifecycleField(field:ClassVarData):Bool {
		return field.field.name == "lifecycle";
	}

	static function railsJobLifecycleEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			case _:
				Context.error("Rails job lifecycle must be a Haxe block: `static final lifecycle = { queueAs(...); retryOn(...); }`.", unwrapped.pos);
				[];
		}
	}

	static function railsJobLifecycleDecl(expr:TypedExpr):{
		kind:String,
		queue:String,
		exception:String,
		waitSeconds:Int,
		attempts:Int,
		retryQueue:String
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (isRailsJobLifecycleMarker(callee, "queue") && params.length == 1):
				{
					kind: "queue_as",
					queue: railsJobLifecycleStringValue(params[0], "queue"),
					exception: "",
					waitSeconds: -1,
					attempts: -1,
					retryQueue: ""
				};
			case TCall(callee, params) if (isRailsJobLifecycleMarker(callee, "retry") && params.length == 4):
				{
					kind: "retry_on",
					queue: "",
					exception: railsJobLifecycleStringValue(params[0], "retry exception"),
					waitSeconds: railsJobLifecycleIntValue(params[1], "retry waitSeconds"),
					attempts: railsJobLifecycleIntValue(params[2], "retry attempts"),
					retryQueue: railsJobLifecycleStringValue(params[3], "retry queue")
				};
			case TCall(callee, params) if (isRailsJobLifecycleMarker(callee, "discard") && params.length == 1):
				{
					kind: "discard_on",
					queue: "",
					exception: railsJobLifecycleStringValue(params[0], "discard exception"),
					waitSeconds: -1,
					attempts: -1,
					retryQueue: ""
				};
			case _:
				Context.error("Rails job lifecycle entries must be produced by rails.macros.JobDsl declarations.", expr.pos);
				{
					kind: "",
					queue: "",
					exception: "",
					waitSeconds: -1,
					attempts: -1,
					retryQueue: ""
				};
		}
	}

	static function isRailsJobLifecycleMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(classRef.get().pack,
					classRef.get().name) == "rails.active_job.LifecycleDecl" && fieldRef.get().name == name;
			case _:
				false;
		}
	}

	static function railsJobLifecycleOptions(decl:{
		kind:String,
		queue:String,
		exception:String,
		waitSeconds:Int,
		attempts:Int,
		retryQueue:String
	}):String {
		var options:Array<String> = [];
		if (decl.waitSeconds >= 0) {
			options.push("wait: " + decl.waitSeconds + ".seconds");
		}
		if (decl.attempts >= 0) {
			options.push("attempts: " + decl.attempts);
		}
		if (decl.retryQueue.length > 0) {
			options.push("queue: " + rubySymbolLiteral(RubyNaming.toMethodName(decl.retryQueue)));
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsJobLifecycleStringValue(expr:TypedExpr, name:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error('Rails job lifecycle "$name" must be a string marker value.', expr.pos);
				"";
		}
	}

	static function railsJobLifecycleIntValue(expr:TypedExpr, name:String):Int {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TInt(value)): value;
			case _:
				Context.error('Rails job lifecycle "$name" must be an int marker value.', expr.pos);
				-1;
		}
	}

	static function railsJobExceptionConstant(params:Null<Array<haxe.macro.Expr>>, index:Int, metaName:String):String {
		if (params == null || params.length <= index) {
			Context.error(metaName + " expects a Ruby exception constant string.", Context.currentPos());
			return "StandardError";
		}
		return switch (params[index].expr) {
			case EConst(CString(value, _)) if (isSafeRubyConstantPath(value)):
				value;
			case EConst(CString(value, _)):
				Context.error(metaName + ' exception constant "$value" is not a safe Ruby constant path.', params[index].pos);
				"StandardError";
			case _:
				Context.error(metaName + " expects a Ruby exception constant string.", params[index].pos);
				"StandardError";
		}
	}

	static function railsJobOptionsSuffix(params:Null<Array<haxe.macro.Expr>>, index:Int, metaName:String):String {
		if (params == null || params.length <= index) {
			return "";
		}
		return switch (params[index].expr) {
			case EObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.field) {
						case "waitSeconds":
							options.push("wait: " + railsJobIntOption(field.expr, metaName + " waitSeconds") + ".seconds");
						case "attempts":
							options.push("attempts: " + railsJobIntOption(field.expr, metaName + " attempts"));
						case "queue":
							options.push("queue: " + rubySymbolLiteral(RubyNaming.toMethodName(railsJobStringOption(field.expr, metaName + " queue"))));
						case other:
							Context.error(metaName + ' unsupported option "$other". Use waitSeconds, attempts, or queue.', field.expr.pos);
					}
				}
				options.length == 0 ? "" : ", " + options.join(", ");
			case _:
				Context.error(metaName + " options must be an object literal.", params[index].pos);
				"";
		}
	}

	static function railsJobIntOption(expr:haxe.macro.Expr, label:String):String {
		return switch (expr.expr) {
			case EConst(CInt(value, _)): value;
			case _:
				Context.error(label + " must be an integer literal.", expr.pos);
				"0";
		}
	}

	static function railsJobStringOption(expr:haxe.macro.Expr, label:String):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _:
				Context.error(label + " must be a non-empty string literal.", expr.pos);
				"";
		}
	}

	static function isSafeRubyConstantPath(value:String):Bool {
		return ~/^[A-Z][A-Za-z0-9_]*(::[A-Z][A-Za-z0-9_]*)*$/.match(value);
	}

	static function isSafeRubyIdentifier(value:String):Bool {
		return ~/^[a-z][a-z0-9_]*$/.match(value);
	}

	static function railsControllerLifecycleLines(classType:ClassType, varFields:Array<ClassVarData>):Array<String> {
		var lifecycle = railsControllerLifecycleField(varFields);
		if (lifecycle == null) {
			Context.error('@:railsController class ${classType.name} must declare `static final lifecycle = { ... }`. Use `[]` when the controller has no filters or rescues.',
				classType.pos);
			return [];
		}
		if (!lifecycle.isStatic) {
			Context.error("Rails controller lifecycle must be static: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var expr = lifecycle.field.expr();
		if (expr == null) {
			Context.error("Rails controller lifecycle must have a block initializer: `static final lifecycle = { ... }`.", lifecycle.field.pos);
			return [];
		}
		var lines:Array<String> = [];
		for (entry in railsControllerLifecycleEntries(expr)) {
			var decl = railsControllerLifecycleDecl(entry);
			switch (decl.kind) {
				case "before_action" | "after_action" | "around_action" | "skip_before_action" | "skip_after_action" | "skip_around_action":
					lines.push(decl.kind + " " + railsControllerLifecycleMethodSymbol(decl.method) + railsControllerLifecycleOptions(decl));
				case "protect_from_forgery":
					lines.push("protect_from_forgery " + railsControllerForgeryProtectionOptions(decl));
				case "rescue_from":
					if (decl.exceptions.length == 0) {
						Context.error("rescueFrom lifecycle declaration must include at least one exception.", entry.pos);
					} else {
						lines.push("rescue_from " + decl.exceptions.join(", ") + ", with: " + rubySymbolLiteral(RubyNaming.toMethodName(decl.method)));
					}
				case other:
					Context.error('Unsupported Rails controller lifecycle declaration "$other". Use beforeAction, afterAction, aroundAction, skipBeforeAction, skipAfterAction, skipAroundAction, protectFromForgery, or rescueFrom.',
						entry.pos);
			}
		}
		return lines;
	}

	static function railsControllerLifecycleMethodSymbol(method:String):String {
		return isRubyBangOrPredicateMethodName(method) ? rubySymbolLiteral(method) : rubySymbolLiteral(RubyNaming.toMethodName(method));
	}

	static function railsControllerLifecycleField(varFields:Array<ClassVarData>):Null<ClassVarData> {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "lifecycle") {
				found = field;
			}
		}
		return found;
	}

	static function isRailsControllerLifecycleField(field:ClassVarData):Bool {
		return field.field.name == "lifecycle";
	}

	static function railsControllerLifecycleEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			case TCall(_, _):
				[unwrapped];
			case _:
				Context.error("Rails controller lifecycle must be a Haxe block: `static final lifecycle = { beforeAction(...); rescueFrom(...); }`.",
					unwrapped.pos);
				[];
		}
	}

	static function railsControllerLifecycleDecl(expr:TypedExpr):{
		kind:String,
		method:String,
		only:Array<String>,
		except:Array<String>,
		exceptions:Array<String>,
		strategy:String,
		prepend:Bool
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "filter") && params.length == 4):
				var kind = railsControllerLifecycleStringValue(params[0], "filter kind");
				var method = railsControllerLifecycleStringValue(params[1], "filter method");
				{
					kind: kind,
					method: method,
					only: railsControllerLifecycleStringArray(params[2], "only"),
					except: railsControllerLifecycleStringArray(params[3], "except"),
					exceptions: [],
					strategy: "",
					prepend: false
				};
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "rescue") && params.length == 2):
				{
					kind: "rescue_from",
					method: railsControllerLifecycleStringValue(params[0], "rescue method"),
					only: [],
					except: [],
					exceptions: railsControllerLifecycleStringArray(params[1], "exceptions"),
					strategy: "",
					prepend: false
				};
			case TCall(callee, params) if (isRailsControllerLifecycleMarker(callee, "protectFromForgery") && params.length == 4):
				{
					kind: "protect_from_forgery",
					method: "",
					only: railsControllerLifecycleStringArray(params[2], "only"),
					except: railsControllerLifecycleStringArray(params[3], "except"),
					exceptions: [],
					strategy: railsControllerLifecycleStringValue(params[0], "forgery protection strategy"),
					prepend: railsControllerLifecycleBoolValue(params[1], "forgery protection prepend")
				};
			case _:
				Context.error("Rails controller lifecycle entries must be produced by rails.macros.ControllerDsl declarations.", expr.pos);
				{
					kind: "",
					method: "",
					only: [],
					except: [],
					exceptions: [],
					strategy: "",
					prepend: false
				};
		}
	}

	static function isRailsControllerLifecycleMarker(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)): fullTypeName(classRef.get().pack,
					classRef.get().name) == "rails.action_controller.LifecycleDecl" && fieldRef.get().name == name;
			case _:
				false;
		}
	}

	static function railsControllerLifecycleOptions(decl:{
		kind:String,
		method:String,
		only:Array<String>,
		except:Array<String>,
		exceptions:Array<String>
	}):String {
		var options:Array<String> = [];
		if (decl.only.length > 0) {
			options.push("only: [" + [for (action in decl.only) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		if (decl.except.length > 0) {
			options.push("except: [" + [for (action in decl.except) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsControllerForgeryProtectionOptions(decl:{
		kind:String,
		method:String,
		only:Array<String>,
		except:Array<String>,
		exceptions:Array<String>,
		strategy:String,
		prepend:Bool
	}):String {
		var options:Array<String> = ["with: " + rubySymbolLiteral(decl.strategy)];
		if (decl.prepend) {
			options.push("prepend: true");
		}
		if (decl.only.length > 0) {
			options.push("only: [" + [for (action in decl.only) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		if (decl.except.length > 0) {
			options.push("except: [" + [for (action in decl.except) rubySymbolLiteral(RubyNaming.toMethodName(action))].join(", ") + "]");
		}
		return options.join(", ");
	}

	static function validateRequiredControllerFilters(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Void {
		if (!Context.defined("railshx_strict_required_filters")) {
			return;
		}
		var protectedFiltersByAction = protectedControllerFiltersByAction(varFields, funcFields);
		for (field in funcFields) {
			if (field.isStatic || field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			var action = field.field.name;
			var filters = protectedFiltersByAction.get(action);
			if (filters == null) {
				filters = new Map();
			}
			iterTypedExprRecursive(field.expr, function(expr:TypedExpr) {
				var requiredFilter = requiredControllerFilter(expr);
				if (requiredFilter == null) {
					return;
				}
				if (!filters.exists(requiredFilter)) {
					Context.error('Controller action "$action" calls a value requiring filter "$requiredFilter" and requires a matching beforeAction guard, but none covers the action. Add the guard, narrow the lifecycle only/except options, or use the nullable companion API.',
						expr.pos);
				}
			});
		}
	}

	static function iterTypedExprRecursive(expr:TypedExpr, visit:TypedExpr->Void):Void {
		visit(expr);
		TypedExprTools.iter(expr, function(child:TypedExpr) {
			iterTypedExprRecursive(child, visit);
		});
	}

	static function protectedControllerFiltersByAction(varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Map<String, Map<String, Bool>> {
		var out:Map<String, Map<String, Bool>> = new Map();
		var actions = [
			for (field in funcFields)
				if (!field.isStatic && field.expr != null && !hasMeta(field.field.meta, ":rubyExternStub")) field.field.name
		];
		var lifecycle = railsControllerLifecycleField(varFields);
		if (lifecycle == null || lifecycle.field.expr() == null) {
			return out;
		}
		for (entry in railsControllerLifecycleEntries(lifecycle.field.expr())) {
			var decl = railsControllerLifecycleDecl(entry);
			switch (decl.kind) {
				case "before_action":
					for (action in actions) {
						if (!railsLifecycleCoversAction(decl.only, decl.except, action)) {
							continue;
						}
						var filters = out.get(action);
						if (filters == null) {
							filters = new Map();
							out.set(action, filters);
						}
						filters.set(decl.method, true);
					}
				case "skip_before_action":
					for (action in actions) {
						if (!railsLifecycleCoversAction(decl.only, decl.except, action)) {
							continue;
						}
						var filters = out.get(action);
						if (filters != null) {
							filters.remove(decl.method);
						}
					}
				case _:
					continue;
			}
		}
		return out;
	}

	static function railsLifecycleCoversAction(only:Array<String>, except:Array<String>, action:String):Bool {
		if (only.length > 0 && only.indexOf(action) == -1) {
			return false;
		}
		if (except.indexOf(action) != -1) {
			return false;
		}
		return true;
	}

	static function requiredControllerFilter(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params):
				var info = staticFieldInfo(callee);
				if (info == null) {
					null;
				} else {
					var direct = metaStringParam(info.field.meta, ":railsRequiresFilter", 0);
					if (direct != null) {
						validateRubyMethodName(direct, info.field.pos, "@:railsRequiresFilter");
						direct;
					} else {
						var argIndex = metaIntParam(info.field.meta, ":railsRequiresFilterArg", 0);
						if (argIndex == null) {
							null;
						} else if (argIndex < 0 || argIndex >= params.length) {
							Context.error("@:railsRequiresFilterArg points outside the call arguments.", info.field.pos);
							null;
						} else {
							var value = extensionStringLiteral(params[argIndex], "Required controller filter must be a constant String.");
							validateRubyMethodName(value, params[argIndex].pos, "required controller filter");
							value;
						}
					}
				}
			case _:
				null;
		}
	}

	static function validateRubyMethodName(value:String, pos:Position, context:String):Void {
		if (!~/^[a-z_][A-Za-z0-9_]*[!?=]?$/.match(value)) {
			Context.error('$context must be a safe Ruby method name.', pos);
		}
	}

	static function railsControllerLifecycleStringValue(expr:TypedExpr, name:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error('Rails controller lifecycle "$name" must be a string marker value.', expr.pos);
				"";
		}
	}

	static function railsControllerLifecycleBoolValue(expr:TypedExpr, name:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TBool(value)): value;
			case _:
				Context.error('Rails controller lifecycle "$name" must be a boolean marker value.', expr.pos);
				false;
		}
	}

	static function railsControllerLifecycleStringArray(expr:TypedExpr, name:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				[for (value in values) railsControllerLifecycleStringArrayValue(value, name)];
			case _:
				Context.error('Rails controller lifecycle "$name" must be an array marker value.', expr.pos);
				[];
		}
	}

	static function railsControllerLifecycleStringArrayValue(expr:TypedExpr, name:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error('Rails controller lifecycle field "$name" must contain only string carrier values.', expr.pos);
				"";
		}
	}

	static function railsControllerFilterLines(funcFields:Array<ClassFuncData>):Array<String> {
		var lines:Array<String> = [];
		for (field in funcFields) {
			for (filter in railsControllerFilters(field)) {
				lines.push(filter.kind + " " + rubySymbolLiteral(filter.method) + filter.options);
			}
		}
		return lines;
	}

	static function railsControllerFilters(field:ClassFuncData):Array<{kind:String, method:String, options:String}> {
		var filters:Array<{kind:String, method:String, options:String}> = [];
		var meta = field.field.meta;
		if (meta == null || meta.extract == null) {
			return filters;
		}
		var pairs:Array<{metaName:String, rubyName:String}> = [
			{metaName: ":beforeAction", rubyName: "before_action"},
			{metaName: ":afterAction", rubyName: "after_action"},
			{metaName: ":aroundAction", rubyName: "around_action"}
		];
		for (pair in pairs) {
			for (entry in meta.extract(pair.metaName)) {
				railsControllerValidateFilter(field, pair.metaName);
				filters.push({
					kind: pair.rubyName,
					method: RubyNaming.toMethodName(field.field.name),
					options: railsControllerFilterOptions(entry.params)
				});
			}
		}
		for (entry in meta.extract(":railsFilter")) {
			railsControllerValidateFilter(field, ":railsFilter");
			if (entry.params == null || entry.params.length == 0) {
				Context.error("@:railsFilter expects a Rails filter name such as \"before_action\".", field.field.pos);
				continue;
			}
			var kind = switch (entry.params[0].expr) {
				case EConst(CString(value, _)) if (isSupportedRailsControllerFilter(value)):
					RubyNaming.toMethodName(value);
				case EConst(CString(value, _)):
					Context.error('@:railsFilter unsupported filter "$value". Use before_action, after_action, or around_action.', entry.params[0].pos);
					"before_action";
				case _:
					Context.error("@:railsFilter first argument must be a string literal.", entry.params[0].pos);
					"before_action";
			}
			filters.push({
				kind: kind,
				method: RubyNaming.toMethodName(field.field.name),
				options: railsControllerFilterOptions(entry.params.slice(1))
			});
		}
		return filters;
	}

	static function railsControllerValidateFilter(field:ClassFuncData, metaName:String):Void {
		if (field.isStatic) {
			Context.error(metaName + " must annotate an instance method.", field.field.pos);
		}
		if (field.field.name == "new") {
			Context.error(metaName + " cannot annotate a constructor.", field.field.pos);
		}
		if (field.args.length > 0) {
			Context.error(metaName + " callback method must not declare Haxe arguments; Rails calls controller filters without Haxe parameters.",
				field.field.pos);
		}
	}

	static function isSupportedRailsControllerFilter(value:String):Bool {
		var normalized = RubyNaming.toMethodName(value);
		return normalized == "before_action" || normalized == "after_action" || normalized == "around_action";
	}

	static function railsControllerFilterOptions(params:Null<Array<haxe.macro.Expr>>):String {
		if (params == null || params.length == 0) {
			return "";
		}
		var options = switch (params[0].expr) {
			case EObjectDecl(fields):
				[for (field in fields) railsControllerFilterOption(field.field, field.expr)];
			case _:
				Context.error("@:beforeAction/@:afterAction/@:aroundAction filter options must be an object literal.", params[0].pos);
				[];
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsControllerFilterOption(name:String, expr:haxe.macro.Expr):String {
		var rubyName = RubyNaming.toMethodName(name);
		var value = switch (name) {
			case "only" | "except":
				railsControllerActionListOption(expr);
			case _:
				metadataValueCode(expr);
		}
		return rubyName + ": " + value;
	}

	static function railsControllerActionListOption(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EArrayDecl(values):
				"[" + [for (value in values) railsControllerActionSymbolOption(value)].join(", ") + "]";
			case EConst(CString(value, _)):
				rubySymbolLiteral(RubyNaming.toMethodName(value));
			case _:
				metadataValueCode(expr);
		}
	}

	static function railsControllerActionSymbolOption(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)):
				rubySymbolLiteral(RubyNaming.toMethodName(value));
			case _:
				metadataValueCode(expr);
		}
	}

	function compileRailsModelImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>,
			moduleRequires:RequireRegistry):RubyFile {
		reflaxe.ruby.rails.RailsAssociationValidator.validateModel(classType);
		var hxrubyCallsBefore = hxrubyCallCount;
		var body:Array<String> = [];
		var tableName = railsModelTableName(classType);
		if (tableName != null) {
			body.push("self.table_name = " + quoteRubyStringForCode(tableName));
		}
		body = body.concat(rubyExtensionLines(classType.meta, classType));
		body = body.concat(railsClassMacroLines(classType));
		for (field in varFields) {
			if (hasMeta(field.field.meta, ":belongsTo")) {
				body.push("belongs_to :"
					+ RubyNaming.toMethodName(field.field.name)
					+ railsAssociationOptionsSuffix(field.field.meta, ":belongsTo", field.field.type));
			}
			if (hasMeta(field.field.meta, ":hasMany")) {
				body.push("has_many :"
					+ RubyNaming.toMethodName(field.field.name)
					+ railsAssociationOptionsSuffix(field.field.meta, ":hasMany", field.field.type));
			}
			if (hasMeta(field.field.meta, ":hasOne")) {
				body.push("has_one :"
					+ RubyNaming.toMethodName(field.field.name)
					+ railsAssociationOptionsSuffix(field.field.meta, ":hasOne", field.field.type));
			}
			if (hasMeta(field.field.meta, ":hasOneAttached")) {
				body.push("has_one_attached :" + RubyNaming.toMethodName(field.field.name));
			}
			if (hasMeta(field.field.meta, ":hasManyAttached")) {
				body.push("has_many_attached :" + RubyNaming.toMethodName(field.field.name));
			}
		}
		for (field in varFields) {
			if (hasMeta(field.field.meta, ":railsEnum")) {
				body.push("enum :" + RubyNaming.toMethodName(field.field.name) + ", " + railsEnumOptions(field.field.meta));
			}
		}
		for (field in funcFields) {
			if (hasMeta(field.field.meta, ":railsScope")) {
				body.push(compileRailsModelScope(field, classType));
			}
			if (hasMeta(field.field.meta, ":railsDefaultScope")) {
				body.push(compileRailsModelDefaultScope(field, classType));
			}
		}
		for (field in varFields) {
			if (hasMeta(field.field.meta, ":railsColumn")) {
				body.push("# haxe column " + RubyNaming.toMethodName(field.field.name) + ": " + typeLabel(field.field.type));
			}
		}
		for (field in varFields) {
			if (hasMeta(field.field.meta, ":validates")) {
				var options = validationOptions(field.field.meta);
				var suffix = options.length == 0 ? "" : ", " + options.join(", ");
				body.push("validates :" + validationTargetName(field) + suffix);
			}
		}
		for (field in funcFields) {
			var callbacks = railsCallbackNames(field.field.meta);
			for (callback in callbacks) {
				body.push(callback + " :" + RubyNaming.toMethodName(field.field.name));
			}
		}
		for (field in funcFields) {
			if (field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			if (hasMeta(field.field.meta, ":railsScope") || hasMeta(field.field.meta, ":railsDefaultScope")) {
				continue;
			}
			body = body.concat(renderStatements([compileRailsModelMethod(field, classType)]));
		}
		if (body.length == 0) {
			body.push("# Rails model generated by reflaxe.ruby");
		}

		var modelSuperclass = buildContext.usesRailsNativeLayout() ? "ApplicationRecord" : "::ApplicationRecord";
		var lines = ["class " + railsArtifactClassName(classType) + " < " + modelSuperclass];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");

		var statements:Array<RubyStatement> = [
			RubyComment("Generated by reflaxe.ruby"),
			RubyComment("Rails model output; Zeitwerk path should match the Ruby constant.")
		];
		addRuntimeCoreRequireIfNeeded(moduleRequires, classType, hxrubyCallsBefore);
		statements = statements.concat(requirePreludeStatements(moduleRequires));
		statements.push(railsArtifactStatement(classType, RubyRawStatement(lines.join("\n"))));
		return {
			modulePath: classType.pack == null ? [] : classType.pack.copy(),
			statements: statements
		};
	}

	static function railsClassMacroLines(classType:ClassType):Array<String> {
		var lines:Array<String> = [];
		for (entry in classType.meta.extract(":railsClassMacro")) {
			if (entry.params == null || entry.params.length != 2) {
				Context.error("@:railsClassMacro expects a Ruby method name and an array of symbol names.", entry.pos);
				continue;
			}
			var method = switch (entry.params[0].expr) {
				case EConst(CString(value, _)):
					validateRubyMethodName(value, entry.params[0].pos, "@:railsClassMacro method");
					value;
				case _:
					Context.error("@:railsClassMacro method must be a String literal.", entry.params[0].pos);
					"";
			}
			var symbols = switch (entry.params[1].expr) {
				case EArrayDecl(values):
					[
						for (value in values)
							switch (value.expr) {
								case EConst(CString(name, _)):
									if (!isSafeRubyIdentifier(name)) {
										Context.error("@:railsClassMacro symbol names must be safe Ruby identifiers.", value.pos);
									}
									name;
								case _:
									Context.error("@:railsClassMacro symbols must be String literals.", value.pos);
									"";
							}
					];
				case _:
					Context.error("@:railsClassMacro second argument must be an Array<String> literal.", entry.params[1].pos);
					[];
			}
			if (method != "" && symbols.length > 0) {
				lines.push(method + " " + [for (symbol in symbols) rubySymbolLiteral(symbol)].join(", "));
			}
		}
		return lines;
	}

	static function railsColumnInfo(field:ClassVarData):RailsColumnInfo {
		return railsColumnInfoFromField(field.field);
	}

	static function railsColumnInfoFromField(field:haxe.macro.Type.ClassField):RailsColumnInfo {
		var haxeType = railsColumnTypeLabel(field.type);
		var explicitDbType = railsColumnStringOption(field.meta, "dbType");
		return {
			haxeName: field.name,
			rubyName: RubyNaming.toMethodName(field.name),
			haxeType: haxeType,
			railsType: explicitDbType != null ? explicitDbType : railsTypeName(haxeType),
			nullable: railsColumnBoolOption(field.meta, "nullable", isNullableType(field.type)),
			defaultValue: railsColumnValueOption(field.meta, "defaultValue"),
			primaryKey: railsColumnBoolOption(field.meta, "primaryKey", false),
			index: railsColumnBoolOption(field.meta, "index", false),
			unique: railsColumnBoolOption(field.meta, "unique", false),
			dbType: explicitDbType,
			precision: railsColumnIntOption(field.meta, "precision"),
			scale: railsColumnIntOption(field.meta, "scale")
		};
	}

	static function railsColumnInfoCode(info:RailsColumnInfo):String {
		var parts = [
			"name: " + rubySymbolLiteral(info.rubyName),
			"haxe_name: " + quoteRubyStringForCode(info.haxeName),
			"ruby_name: " + quoteRubyStringForCode(info.rubyName),
			"haxe_type: " + quoteRubyStringForCode(info.haxeType),
			"rails_type: " + rubySymbolLiteral(info.railsType),
			"nullable: " + (info.nullable ? "true" : "false"),
			"default: " + (info.defaultValue == null ? "nil" : info.defaultValue),
			"primary_key: " + (info.primaryKey ? "true" : "false"),
			"index: " + (info.index ? "true" : "false"),
			"unique: " + (info.unique ? "true" : "false"),
			"db_type: " + (info.dbType == null ? "nil" : rubySymbolLiteral(info.dbType))
		];
		if (info.precision != null) {
			parts.push("precision: " + Std.string(info.precision));
		}
		if (info.scale != null) {
			parts.push("scale: " + Std.string(info.scale));
		}
		return "{" + parts.join(", ") + "}";
	}

	static function hasStaticMain(funcFields:Array<ClassFuncData>):Bool {
		for (field in funcFields) {
			if (field.isStatic && field.field.name == "main") {
				return true;
			}
		}
		return false;
	}

	static function compileFunctionBody(expr:TypedExpr):Array<RubyStatement> {
		return switch (expr.expr) {
			case TBlock(exprs):
				compileStatementList(exprs);
			case _:
				normalizeRubyStatements([compileStatement(expr)]);
		}
	}

	/** The entry points RubyValueTailLowering calls back; the last one lowers a try (tried body, catch arms, body lowering). **/
	static final valueTail = RubyValueTailLowering.lowerer(compileExpr, compileStatement, compileFunctionBody, compileSwitch,
		(t, c, b) -> applyExceptionLowering(RubyExceptionLowering.compileTry(t, c, b, localName, allocateSyntheticLocalName, rubyTypeNameFromType)));

	/** Lowers a used block; a postfix step that gives the block its value keeps its value form (see RubyValueTailLowering). **/
	static function compileBlockValue(exprs:Array<TypedExpr>):Array<RubyStatement> {
		return RubyValueTailLowering.block(exprs, valueTail, compileStatementList);
	}

	static function compileStatementList(exprs:Array<TypedExpr>):Array<RubyStatement> {
		var out = new Array<RubyStatement>();
		for (index in 0...exprs.length) {
			RubyStringConcatSemantics.declare(exprs, index);
			RubyDynamicValueSemantics.declare(exprs[index]);
			out.push(compileStatement(exprs[index]));
		}
		return normalizeRubyStatements(out);
	}

	static function normalizeRubyStatements(statements:Array<RubyStatement>):Array<RubyStatement> {
		var out = [for (statement in statements) if (!isRubyNoopStatement(statement)) statement];
		if (out.length == 0) {
			out.push(RubyNilStatement());
		}
		return out;
	}

	static function isRubyNoopStatement(statement:RubyStatement):Bool {
		return switch (statement) {
			case RubyNoop: true;
			case _: false;
		}
	}

	static function compileStatement(expr:TypedExpr):RubyStatement {
		if (expr == null) {
			return RubyExprStatement(RubyNil);
		}
		var special = compileSpecialStatement(expr);
		if (special != null) {
			return special;
		}
		switch (expr.expr) {
			case TBlock(exprs):
				return RubyStatementSequence(compileStatementList(exprs));
			// Haxe wraps a loop in `@:loopLabel` when a `switch` in its body uses
			// `break`/`continue`. A wrapper must not move a statement to value lowering.
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null):
				return compileStatement(inner);
			case TVar(v, init):
				if (isCapturedSelfAliasDeclaration(v, init)) {
					markCapturedSelfAlias(v);
					return RubyNoop;
				}
				return RubyAssign(RubyLocal(localName(v)), init == null ? RubyNil : compileExpr(init));
			// Portable haxe.ds.Vector grows its Array-backed storage with an
			// intentionally untyped `array.length = size`. Haxe permits that internal
			// fallback operation, but Ruby exposes no Array#length= method. Reuse the
			// existing Array.resize semantic helper so Vector keeps its initial null
			// fill, zero-copy fromData representation, and ordinary Ruby Array storage
			// without a target override, cast, or boxed compatibility object.
			case TBinop(OpAssign, {expr: TField(target, access)}, rhs) if (fieldAccessRawName(access) == "length" && isArrayExpr(target)):
				return RubyExprStatement(hxrubyCall(RubyRuntimeHelper.ArrayResize, [compileExpr(target), compileExpr(rhs)]));
			case TBinop(OpAssign, lhs, rhs):
				return RubyPlaceLowering.assign(compilePlace(lhs), compileExpr(rhs), hxrubyCall);
			case TBinop(OpAssignOp(op), lhs, rhs):
				return RubyPlaceLowering.assign(compilePlace(lhs), compileBinaryOp(op, lhs, rhs, lhs.t), hxrubyCall);
			case TUnop(op = (OpIncrement | OpDecrement), _, inner):
				return RubyPlaceLowering.stepStatement(compilePlace(inner), op == OpIncrement ? 1 : -1, clampInt32Result.bind(inner.t),
					allocateSyntheticLocalName, hxrubyCall);
			case TIf(cond, eThen, eElse):
				return RubyIfStmt(compileExpr(cond), compileFunctionBody(eThen), eElse == null ? null : compileFunctionBody(eElse));
			case TWhile(cond, body, normalWhile):
				return RubyLoopLowering.compileWhile(compileExpr(cond), compileFunctionBody(body), normalWhile,
					RubyBlockSemantics.loopPassCaptures(body, null, localName), allocateSyntheticLocalName);
			case TFor(v, iterable, body):
				// Haxe normalizes many source loops to `TWhile` before Reflaxe runs,
				// but macro-produced and otherwise unnormalized typed trees can retain
				// `TFor`. Keep that remaining path structural and allocate its iterator
				// through the same request-local collision domain as authored locals.
				var variableName = localName(v);
				var iteratorName = allocateLoopIteratorName(variableName, iterable);
				return RubyLoopLowering.compileFor(iteratorName, variableName, compileExpr(iterable), compileFunctionBody(body),
					RubyBlockSemantics.loopPassCaptures(body, v, localName));
			case TSwitch(switchExpr, cases, edef):
				return RubyExprStatement(compileSwitch(switchExpr, cases, edef, compileFunctionBody));
			case TTry(tryExpr, catches):
				return RubyExprStatement(applyExceptionLowering(RubyExceptionLowering.compileTry(tryExpr, catches, compileFunctionBody, localName,
					allocateSyntheticLocalName, rubyTypeNameFromType)));
			case TThrow(thrown):
				return RubyExprStatement(applyExceptionLowering(RubyExceptionLowering.compileThrow(thrown, compileExpr)));
			case TBreak:
				return RubyExprStatement(RubyBreak);
			case TContinue:
				return RubyExprStatement(RubyNext);
			case TReturn(value):
				return RubyReturn(value == null ? null : compileExpr(value));
			case _:
				return RubyExprStatement(compileExpr(expr));
		}
	}

	static function compileExpr(expr:TypedExpr):RubyExpr {
		if (expr == null) {
			return RubyNil;
		}
		var keywordCarrierExpr = compileActiveRubyKeywordCarrierExpr(expr);
		if (keywordCarrierExpr != null) {
			return keywordCarrierExpr;
		}
		var directYieldVariableId = activeRubyCallableContext == null ? null : RubyCallablePlan.directYieldVariableId(activeRubyCallableContext.plan);
		// A direct-only owned block parameter is represented by Ruby's implicit
		// block. Match it before generic/special call lowering so no Proc wrapper
		// or synthetic local leaks into the generated method.
		switch (expr.expr) {
			case TCall(callee, params) if (directYieldVariableId != null
				&& RubyBlockSemantics.isDirectParameterCall(callee, directYieldVariableId)):
				return RubyYield([for (param in params) compileExpr(param)]);
			case _:
		}
		var special = compileSpecialExpr(expr);
		if (special != null) {
			return special;
		}
		return switch (expr.expr) {
			case TConst(TNull): RubyNil;
			case TConst(TBool(value)): RubyBool(value);
			case TConst(TInt(value)): RubyInt(Std.string(value));
			case TConst(TFloat(value)): RubyFloat(value);
			case TConst(TString(value)): RubyString(value);
			case TConst(TThis): RubyLocal("self");
			case TConst(TSuper): RubyLocal("super");
			case TLocal(v): RubyLocal(isCapturedSelfAlias(v) ? "self" : localName(v));
			case TArray(target, index): reflaxe.ruby.compiler.RubyArrayIndexLowering.read(target, index, compileExpr, hxrubyCall);
			case TArrayDecl(values): RubyArray([for (value in values) compileExpr(value)]);
			case TObjectDecl(fields): RubyHash([for (field in fields) {key: field.name, value: compileExpr(field.expr)}]);
			case TBinop(OpAssign, lhs = {expr: TField(target, access)}, rhs) if (access.match(FAnon(_)) || isReflectiveFieldAccess(target, access)):
				RubyPlaceLowering.assignedValue(compilePlace(lhs), compileExpr(rhs), hxrubyCall);
			// An indexed target is lowered as a place, so its index keeps the write guard.
			case TBinop(OpAssign, lhs = {expr: TArray(_, _)}, rhs): RubyBinary("=", RubyPlaceLowering.read(compilePlace(lhs), hxrubyCall), compileExpr(rhs));
			case TBinop(OpAssignOp(op), lhs, rhs):
				RubyPlaceLowering.assignedValue(compilePlace(lhs), compileBinaryOp(op, lhs, rhs, lhs.t), hxrubyCall);
			case TBinop(op, lhs, rhs) if (isStringComparison(op, lhs, rhs)):
				RubyBinary(binopToRuby(op), hxrubyCall(RubyRuntimeHelper.StringCompare, [compileExpr(lhs), compileExpr(rhs)]), RubyInt("0"));
			case TBinop(op, lhs, rhs): compileBinaryOp(op, lhs, rhs, expr.t);
			case TUnop(OpIncrement, postFix, inner):
				compileIncrementExpr(inner, 1, postFix);
			case TUnop(OpDecrement, postFix, inner):
				compileIncrementExpr(inner, -1, postFix);
			case TUnop(op, _, inner): RubyUnary(unopToRuby(op), compileExpr(inner));
			case TCast(inner, target) if (target != null):
				reflaxe.ruby.compiler.RubyCastLowering.checked(inner, target, compileExpr(inner),
					() -> RubyReferenceLowering.resolvedOwner(moduleTypeName(target)), hxrubyRaisingCall);
			case TCast(inner, _) if (isInt32Type(expr.t)):
				var value = compileExpr(inner);
				isNormalizedInt32Expr(inner) ? value : RubyInt32Lowering.clamp(value);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): compileExpr(inner);
			case TFunction(fn):
				RubyDefaultArguments.functionValue(fn, expr.t, [for (arg in fn.args) localName(arg.v)], compileExpr, compileRubyBlockBody(fn.expr));
			case TNew(classRef, _, params):
				var classType = classRef.get();
				var receiver = RubyReferenceLowering.resolvedOwner(coreRubyTypeName(classType.pack,
					classType.name) ?? rubyNativeName(classType.meta) ?? rubyClassConstantPath(classType));
				var constructor = classType.constructor == null ? null : classType.constructor.get();
				needsHxException = needsHxException || RubyExceptionLowering.isHaxeExceptionClass(classType);
				// Haxe represents construction as TNew rather than a normal field call,
				// so constructor metadata must enter the callable-ABI path explicitly.
				// This turns `new Type(value, callback)` into the handwritten Ruby
				// shape `Type.new(value) { ... }` without a wrapper constructor.
				if (constructor != null && RubyCallableShape.hasRubyCallableShape(constructor)) {
					var contract = RubyCallableShape.resolve(constructor, constructor.pos, [for (param in params) param.t]);
					compileRubyCallableCall(receiver, "new", params, contract);
				} else {
					RubyCall(receiver, "new", [for (param in params) compileExpr(param)]);
				}
			case TBlock(exprs):
				RubyBegin(compileBlockValue(exprs));
			case TIf(cond, eThen, eElse):
				RubyConditional(compileExpr(cond), compileExpr(eThen), eElse == null ? RubyNil : compileExpr(eElse));
			case TSwitch(switchExpr, cases, edef):
				RubyValueTailLowering.switchValue(switchExpr, cases, edef, valueTail);
			case TTry(tryExpr, catches):
				RubyValueTailLowering.tryValue(tryExpr, catches, valueTail);
			case TThrow(thrown):
				applyExceptionLowering(RubyExceptionLowering.compileThrow(thrown, compileExpr));
			case TBreak:
				RubyBreak;
			case TContinue:
				RubyNext;
			case TEnumParameter(enumExpr, field, index):
				var paramName = enumParameterFieldName(field, index);
				paramName == null ? RubyNil : RubyMember(compileExpr(enumExpr), paramName);
			case TEnumIndex(enumExpr):
				RubyMember(compileExpr(enumExpr), "__hx_index");
			case TCall({expr: TField(_, FEnum(enumRef, field))}, params):
				RubyCall(RubyReferenceLowering.constant(enumRubyConstantPath(enumRef.get())), RubyNaming.toMethodName(field.name),
					[for (param in params) compileExpr(param)]);
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, [])
				if (RailsStaticReferenceLowering.token(fullTypeName(classRef.get().pack, classRef.get().name), fieldRef.get().name) != null):
				RailsStaticReferenceLowering.token(fullTypeName(classRef.get().pack, classRef.get().name), fieldRef.get().name);
			case TCall({expr: TField(target, access)}, []) if (fieldAccessRawName(access) == "iterator"):
				// Reflaxe expands Haxe `for` loops into `.iterator()` calls before
				// Ruby lowering. Route those through the compact runtime bridge so
				// native Ruby arrays and Haxe iterator-bearing objects both work.
				hxrubyCall(RubyRuntimeHelper.Iterator, [compileExpr(target)]);
			case TCall({expr: TField(target, access)}, params) if (isSuperExpr(target)):
				compileRubySuperMethodCall(access, params, expr.pos);
			case TCall({expr: TField(target, access)}, params) if (isRubyInteropCall(access, expr.pos)):
				compileRubyInteropCall(target, access, params);
			case TCall(callee = {expr: TField(target, access)}, params) if (isReflectiveFieldAccess(target, access)):
				// A field reached through Dynamic is a value lookup, even when Haxe
				// immediately calls the result. Anonymous objects are Ruby Hash values,
				// so direct `receiver.field(...)` dispatch both misses the stored Proc and
				// changes which operation fails first. Compile the field value through the
				// existing reflective owner, then use the ordinary function-value call path;
				// Ruby evaluates that receiver before arguments, preserving Haxe order.
				compileFunctionValueCall(callee, params);
			case TCall(callee = {expr: TField(target, access)}, params):
				var special = compileSpecialCall({expr: TField(target, access), t: expr.t, pos: expr.pos}, params);
				special != null ? special : RubyReflectiveFieldSemantics.holdsFunctionValue(access) ? compileFunctionValueCall(callee,
					params) : RubyCall(compileExpr(target), fieldAccessName(access), [for (param in params) compileExpr(param)]);
			case TCall({expr: TConst(TSuper)}, params):
				RubyCall(null, "super", [for (param in params) compileExpr(param)]);
			case TCall(callee, params):
				compileFunctionValueCall(callee, params);
			case TField(_, FEnum(enumRef, field)):
				RubyCall(RubyReferenceLowering.constant(enumRubyConstantPath(enumRef.get())), RubyNaming.toMethodName(field.name), []);
			case TField(_, FStatic(classRef, fieldRef)):
				var classType = classRef.get();
				var field = fieldRef.get();
				var owner = coreRubyTypeName(classType.pack, classType.name) ?? rubyNativeName(classType.meta) ?? rubyClassConstantPath(classType);
				var ownerExpr = RubyReferenceLowering.resolvedOwner(owner);
				var methodValueContract = isMethodField(field) ? RubyCallableShape.resolve(field, expr.pos, functionArgumentTypes(expr.t)) : null;
				if (isDynamicMethodClassField(field)) {
					RubyCall(ownerExpr, dynamicMethodValueName(rubyFieldName(field.name, field.meta, classType)), []);
				} else if (methodValueContract != null && methodValueNeedsCallableAdapter(methodValueContract)) {
					compileRubyMethodValueAdapter(ownerExpr, methodValueContract,
						RubyMemberNames.lookup(classType, field.name) ?? RubyCallableShape.rubyMethodName(field, expr.pos), null);
				} else {
					var constant = RailsStaticReferenceLowering.token(fullTypeName(classType.pack, classType.name),
						field.name) ?? RubyReferenceLowering.knownStaticValue(fullTypeName(classType.pack, classType.name), field.name);
					if (constant != null) {
						constant;
					} else if (isMethodField(field)) {
						RubyReferenceLowering.staticMethodValue(owner, rubyFieldName(field.name, field.meta, classType));
					} else {
						RubyReferenceLowering.member(ownerExpr, rubyFieldName(field.name, field.meta, classType));
					}
				}
			case TField(target, access) if (fieldAccessRawName(access) == "keyValueIterator"
				&& isArrayReceiverFieldAccess(target, access)):
				var iteratorExpr = hxrubyCall(RubyRuntimeHelper.KeyValueIterator, [compileExpr(target)]);
				RubyReferenceLowering.iteratorFactory(iteratorExpr);
			case TField(target, access) if (dynamicMethodFieldValueName(access) != null):
				RubyCall(compileExpr(target), dynamicMethodFieldValueName(access), []);
			case TField(target, access) if (methodFieldValueName(access) != null):
				compileRubyInstanceMethodValue(target, access, expr.t, expr.pos);
			case TField(target, access) if (isReflectiveFieldAccess(target, access)):
				hxrubyCall(RubyRuntimeHelper.ReflectField, [compileExpr(target), RubyString(fieldAccessRawName(access))]);
			case TField(target, FAnon(fieldRef)):
				hxrubyCall(RubyRuntimeHelper.ReflectField, [compileExpr(target), RubyString(fieldRef.get().name)]);
			case TField(target, access):
				RubyReferenceLowering.member(compileExpr(target), fieldAccessName(access));
			case TTypeExpr(moduleType):
				if (activeBuildContext.railsMode) {
					RailsRuntimeConstants.requireConstant(moduleType, expr.pos);
				}
				RubyReferenceLowering.resolvedOwner(moduleTypeName(moduleType));
			case TIdent(name):
				unsupportedTypedValueExpr(expr, "TIdent", "unconsumed compiler identifier `" + name + "`");
			case TVar(_, _):
				unsupportedTypedValueExpr(expr, "TVar", "variable declaration reached value lowering");
			case TFor(_, _, _):
				unsupportedTypedValueExpr(expr, "TFor", "for loop reached value lowering");
			case TWhile(_, _, _):
				unsupportedTypedValueExpr(expr, "TWhile", "while loop reached value lowering");
			case TReturn(value):
				// A branch that leaves the function may stand where a value is expected,
				// as in `var x = if (cond) return a else b`. `begin return a end` is a
				// Ruby expression, so the other branch still yields the value.
				RubyBegin([RubyReturn(value == null ? null : compileExpr(value))]);
		}
	}

	/**
		Fails closed when a typed Haxe statement/intrinsic reaches value lowering.

		The main switch is deliberately exhaustive instead of retaining a generic
		`nil` fallback. Supported constructs must gain an intentional Ruby lowering;
		statement-only forms must be consumed by `compileStatement`; and compiler
		identifiers must be handled by a named intrinsic path before this point.
	**/
	static function unsupportedTypedValueExpr(expr:TypedExpr, kind:String, detail:String):RubyExpr {
		Context.error("RubyHx cannot lower typed expression `"
			+ kind
			+ "` in value position ("
			+ detail
			+ "). This is a compiler correctness error; use a supported typed construct or add an explicit Ruby lowering.",
			expr.pos);
		return RubyNil;
	}

	/** Classifies a typed assignment target as one of the RubyPlaceLowering place kinds. **/
	static function compilePlace(expr:TypedExpr):RubyPlace {
		var keywordCarrierTarget = compileActiveRubyKeywordCarrierField(expr);
		if (keywordCarrierTarget != null) {
			return NativePlace(keywordCarrierTarget);
		}
		return switch (expr.expr) {
			case TLocal(v): NativePlace(RubyLocal(isCapturedSelfAlias(v) ? "self" : localName(v)));
			case TArray(target, index): NativePlace(reflaxe.ruby.compiler.RubyArrayIndexLowering.write(target, index, compileExpr, hxrubyRaisingCall));
			// An anonymous structure is a Ruby Hash, so its fields are written the way
			// they are read: through the hxruby field helpers, never `target.name = v`.
			case TField(target, access) if (access.match(FAnon(_)) || isReflectiveFieldAccess(target, access)):
				ReflectivePlace(compileExpr(target), fieldAccessRawName(access));
			case TField(target, access): NativePlace(RubyReferenceLowering.member(compileExpr(target), fieldAccessName(access)));
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): compilePlace(inner);
			case _:
				Context.error("RubyHx cannot lower this typed expression as an assignment target. This is a compiler correctness error; use a local, field, or indexed value.",
					expr.pos);
				NativePlace(RubyNil);
		}
	}

	/** Resolves reads from the currently erased definition-side keyword carrier. **/
	static function compileActiveRubyKeywordCarrierExpr(expr:TypedExpr):Null<RubyExpr> {
		var binding = activeRubyCallableContext == null ? null : activeRubyCallableContext.keywordBinding;
		if (binding == null) {
			return null;
		}
		var field = compileActiveRubyKeywordCarrierField(expr);
		if (field != null) {
			return field;
		}
		return switch (expr.expr) {
			case TLocal(variable) if (variable.id == binding.variableId):
				if (!binding.materialized) {
					Context.error("Internal Ruby keyword lowering error: a first-class carrier use reached code generation without materialization.", expr.pos);
					RubyNil;
				} else {
					RubyLocal(binding.carrierLocalName);
				}
			case TCall(callee, [target, key])
				if (!binding.materialized
					&& RubyKeywordSemantics.isReflectHasField(callee)
					&& RubyKeywordSemantics.isParameterLocal(target, binding.variableId)):
				var haxeName = typedLiteralString(key);
				if (haxeName == null) {
					Context.error("Reflect.hasField on an unmaterialized @:rubyKwargs carrier requires a literal field name.", key.pos);
					RubyBool(false);
				} else {
					var keyword = rubyKeywordField(binding.fields, haxeName);
					if (keyword == null) {
						RubyBool(false);
					} else if (!keyword.optional) {
						RubyBool(true);
					} else if (binding.optionalBucketName == null) {
						Context.error("Internal Ruby keyword lowering error: optional field has no presence bucket.", key.pos);
						RubyBool(false);
					} else {
						RubyCall(RubyLocal(binding.optionalBucketName), "key?", [RubySymbol(keyword.rubyName)]);
					}
				}
			case _: null;
		}
	}

	static function compileActiveRubyKeywordCarrierField(expr:TypedExpr):Null<RubyExpr> {
		var binding = activeRubyCallableContext == null ? null : activeRubyCallableContext.keywordBinding;
		if (binding == null) {
			return null;
		}
		return switch (expr.expr) {
			case TField(target, access) if (RubyKeywordSemantics.isParameterLocal(target, binding.variableId)):
				var haxeName = fieldAccessRawName(access);
				var keyword = rubyKeywordField(binding.fields, haxeName);
				if (keyword == null) {
					Context.error("Typed @:rubyKwargs carrier has no declared field `" + haxeName + "`.", expr.pos);
					RubyNil;
				} else if (binding.materialized) {
					RubyIndex(RubyLocal(binding.carrierLocalName), RubyString(keyword.haxeName));
				} else if (!keyword.optional) {
					RubyLocal(keyword.rubyName);
				} else if (binding.optionalBucketName == null) {
					Context.error("Internal Ruby keyword lowering error: optional field has no presence bucket.", expr.pos);
					RubyNil;
				} else {
					RubyIndex(RubyLocal(binding.optionalBucketName), RubySymbol(keyword.rubyName));
				}
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): compileActiveRubyKeywordCarrierField(inner);
			case _: null;
		}
	}

	static function rubyKeywordField(fields:Array<RubyKeywordFieldContract>, haxeName:String):Null<RubyKeywordFieldContract> {
		for (field in fields) {
			if (field.haxeName == haxeName) {
				return field;
			}
		}
		return null;
	}

	static function typedLiteralString(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): typedLiteralString(inner);
			case _: null;
		}
	}

	static function compileIncrementExpr(inner:TypedExpr, delta:Int, postFix:Bool):RubyExpr {
		var place = compilePlace(inner);
		var stepped = RubyPlaceLowering.stepValue(place, delta, clampInt32Result.bind(inner.t), postFix, allocateSyntheticLocalName, hxrubyCall);
		if (stepped != null) {
			return stepped;
		}
		// A target that is safe to repeat keeps the direct one-line form.
		var target = reflaxe.ruby.ast.RubyASTPrinter.printExpr(RubyPlaceLowering.read(place, hxrubyCall));
		var op = delta > 0 ? "+" : "-";
		var amount = Std.string(delta > 0 ? delta : -delta);
		var updated = RubyRawExpr(target + " " + op + " " + amount);
		var assignment = target + " = " + RubyASTPrinter.printExpr(clampInt32Result(inner.t, updated));
		return postFix ? RubyRawExpr("(" + target + ").tap { " + assignment + " }") : RubyRawExpr("(" + assignment + ")");
	}

	// Haxe usually removes typed default expressions from static fields before
	// Reflaxe sees them, leaving only untyped `@:value` metadata. Lower the
	// conservative initializer subset needed by std fallbacks while keeping
	// unsupported shapes explicit as nil instead of inventing semantics.
	static function compileUntypedDefaultExpr(owner:ClassType, expectedType:Null<haxe.macro.Type>, expr:Null<haxe.macro.Expr>):RubyExpr {
		if (expr == null) {
			return RubyNil;
		}
		return switch (expr.expr) {
			case EConst(CInt(value, _)): RubyInt(value);
			case EConst(CFloat(value, _)): RubyFloat(value);
			case EConst(CString(value, _)): RubyString(value);
			case EConst(CRegexp(pattern, options)):
				RubyCall(RubyLocal("EReg"), "new", [RubyString(pattern), RubyString(options)]);
			case EConst(CIdent("true")): RubyBool(true);
			case EConst(CIdent("false")): RubyBool(false);
			case EConst(CIdent("null")): RubyNil;
			case EConst(CIdent(name)):
				RubyRawExpr(untypedStaticPathValue(owner, expectedType, [name]));
			case EField(_, _):
				var segments = untypedPathSegments(expr);
				segments == null ? RubyNil : RubyRawExpr(untypedStaticPathValue(owner, expectedType, segments));
			case ECall(callee, params):
				var segments = untypedPathSegments(callee);
				if (segments == null || segments.length < 2) {
					RubyNil;
				} else {
					var ownerSegments = segments.slice(0, segments.length - 1);
					var methodName = segments[segments.length - 1];
					var token = compileUntypedNamedTokenCall(owner, expectedType, ownerSegments, methodName, params);
					if (token != null) {
						token;
					} else {
						RubyCall(RubyRawExpr(untypedStaticPathValue(owner, expectedType, ownerSegments)),
							untypedStaticFieldName(owner, expectedType, ownerSegments, methodName),
							[for (param in params) compileUntypedDefaultExpr(owner, null, param)]);
					}
				}
			case EArrayDecl(values):
				RubyArray([for (value in values) compileUntypedDefaultExpr(owner, null, value)]);
			case EObjectDecl(fields):
				RubyHash([
					for (field in fields)
						{key: field.field, value: compileUntypedDefaultExpr(owner, null, field.expr)}
				]);
			case EParenthesis(inner) | EMeta(_, inner) | ECheckType(inner, _):
				compileUntypedDefaultExpr(owner, expectedType, inner);
			case _: RubyNil;
		}
	}

	static function untypedStaticPathValue(owner:ClassType, expectedType:Null<haxe.macro.Type>, segments:Array<String>):String {
		if (segments == null || segments.length == 0) {
			return "nil";
		}
		var resolved = resolveUntypedTypePath(segments, expectedType);
		if (resolved != null) {
			return rubyTypeNameFromType(resolved) ?? "nil";
		}
		if (segments.length == 1) {
			return rubyClassConstantPath(owner) + "." + untypedStaticFieldName(owner, expectedType, [], segments[0]);
		}
		var ownerSegments = segments.slice(0, segments.length - 1);
		var ownerValue = untypedStaticPathValue(owner, expectedType, ownerSegments);
		return ownerValue + "." + untypedStaticFieldName(owner, expectedType, ownerSegments, segments[segments.length - 1]);
	}

	static function untypedStaticFieldName(owner:ClassType, expectedType:Null<haxe.macro.Type>, ownerSegments:Array<String>, name:String):String {
		if (ownerSegments == null || ownerSegments.length == 0) {
			var field = findStaticClassField(owner, name);
			if (field != null) {
				return rubyFieldName(field.name, field.meta, owner);
			}
		} else {
			var ownerType = resolveUntypedTypePath(ownerSegments, expectedType);
			if (ownerType != null) {
				var field = findStaticField(ownerType, name);
				if (field != null) {
					return rubyFieldName(field.name, field.meta);
				}
			}
		}
		return RubyNaming.toMethodName(name);
	}

	static function compileUntypedNamedTokenCall(owner:ClassType, expectedType:Null<haxe.macro.Type>, ownerSegments:Array<String>, methodName:String,
			params:Array<haxe.macro.Expr>):Null<RubyExpr> {
		if (methodName != "named" || params.length != 1) {
			return null;
		}
		var ownerType = resolveUntypedTypePath(ownerSegments, expectedType);
		var ownerName = ownerType == null ? null : typeFullName(ownerType);
		if (ownerName == null || !isUntypedNamedTokenOwner(ownerName)) {
			return null;
		}
		return compileUntypedDefaultExpr(owner, null, params[0]);
	}

	static function isUntypedNamedTokenOwner(owner:String):Bool {
		return isActionCableStreamOwner(owner)
			|| isActionCableSubscriptionParamOwner(owner)
			|| isActionCableConnectionIdentifierOwner(owner)
			|| isActionCableConnectionParamOwner(owner)
			|| isActionMailerParamOwner(owner)
			|| owner == "rails.active_support.EventName"
			|| owner == "rails.turbo.StreamTarget"
			|| StringTools.endsWith(owner, ".StreamTarget_Impl_")
			|| owner == "rails.turbo.StreamName"
			|| StringTools.endsWith(owner, ".StreamName_Impl_");
	}

	static function findStaticField(type:haxe.macro.Type, name:String):Null<ClassField> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				var classType = classRef.get();
				var found:Null<ClassField> = null;
				for (field in classType.statics.get()) {
					if (field.name == name) {
						found = field;
						break;
					}
				}
				found;
			case TLazy(lazy):
				findStaticField(lazy(), name);
			case _:
				null;
		}
	}

	static function findStaticClassField(classType:ClassType, name:String):Null<ClassField> {
		var found:Null<ClassField> = null;
		for (field in classType.statics.get()) {
			if (field.name == name) {
				found = field;
				break;
			}
		}
		return found;
	}

	static function untypedPathSegments(expr:haxe.macro.Expr):Null<Array<String>> {
		return switch (expr.expr) {
			case EConst(CIdent(name)) if (name != "true" && name != "false" && name != "null"):
				[name];
			case EField(target, field):
				var base = untypedPathSegments(target);
				if (base == null) {
					null;
				} else {
					base.push(field);
					base;
				}
			case EParenthesis(inner) | EMeta(_, inner) | ECheckType(inner, _):
				untypedPathSegments(inner);
			case _:
				null;
		}
	}

	static function resolveUntypedTypePath(segments:Array<String>, expectedType:Null<haxe.macro.Type> = null):Null<haxe.macro.Type> {
		if (segments == null || segments.length == 0) {
			return null;
		}
		if (segments.length == 1 && expectedType != null && typeShortName(expectedType) == segments[0]) {
			return expectedType;
		}
		try {
			return Context.getType(segments.join("."));
		} catch (_:Dynamic) {
			return null;
		}
	}

	static function rubyTypeNameFromType(type:haxe.macro.Type):Null<String> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				var classType = classRef.get();
				coreRubyTypeName(classType.pack, classType.name) ?? rubyNativeName(classType.meta) ?? rubyClassConstantPath(classType);
			case TEnum(enumRef, _):
				var enumType = enumRef.get();
				rubyNativeName(enumType.meta) ?? rubyConstantPath(enumType.pack, enumType.name);
			case TType(typeRef, _):
				var defType = typeRef.get();
				rubyNativeName(defType.meta) ?? rubyConstantPath(defType.pack, defType.name);
			case TAbstract(abstractRef, _):
				var abstractType = abstractRef.get();
				rubyNativeName(abstractType.meta) ?? rubyConstantPath(abstractType.pack, abstractType.name);
			case TLazy(lazy):
				rubyTypeNameFromType(lazy());
			case _:
				null;
		}
	}

	static function typeShortName(type:haxe.macro.Type):Null<String> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				classRef.get().name;
			case TEnum(enumRef, _):
				enumRef.get().name;
			case TType(typeRef, _):
				typeRef.get().name;
			case TAbstract(abstractRef, _):
				abstractRef.get().name;
			case TLazy(lazy):
				typeShortName(lazy());
			case _:
				null;
		}
	}

	static function typeFullName(type:haxe.macro.Type):Null<String> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				var classType = classRef.get();
				fullTypeName(classType.pack, classType.name);
			case TEnum(enumRef, _):
				var enumType = enumRef.get();
				fullTypeName(enumType.pack, enumType.name);
			case TType(typeRef, _):
				var defType = typeRef.get();
				fullTypeName(defType.pack, defType.name);
			case TAbstract(abstractRef, _):
				var abstractType = abstractRef.get();
				fullTypeName(abstractType.pack, abstractType.name);
			case TLazy(lazy):
				typeFullName(lazy());
			case _:
				null;
		}
	}

	static function sameClassType(left:ClassType, right:ClassType):Bool {
		return fullTypeName(left.pack, left.name) == fullTypeName(right.pack, right.name);
	}

	static function compileSpecialStatement(expr:TypedExpr):Null<RubyStatement> {
		return switch (expr.expr) {
			case TCall(callee, params):
				var special = compileSpecialCall(callee, params);
				special == null ? null : RubyExprStatement(special);
			case _:
				null;
		}
	}

	static function compileSpecialExpr(expr:TypedExpr):Null<RubyExpr> {
		var activeSupportPayloadField = compileActiveSupportNotificationPayloadField(expr);
		if (activeSupportPayloadField != null) {
			return activeSupportPayloadField;
		}
		return switch (expr.expr) {
			case TCall(callee, params):
				compileSpecialCall(callee, params);
			case _:
				null;
		}
	}

	static function compileSpecialCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var injected = compileRubyInjection(callee, params);
		if (injected != null) {
			return injected;
		}
		var extensionExpr = compileRubyExtensionExpr(callee, params);
		if (extensionExpr != null) {
			return extensionExpr;
		}
		var rubyPatchCall = compileRubyPatchCall(callee, params);
		if (rubyPatchCall != null) {
			return rubyPatchCall;
		}
		if (isIdentifierCallee(callee, "__is__")) {
			return hxrubyCall(RubyRuntimeHelper.IsOfType, [compileParam(params, 0), compileParam(params, 1)]);
		}
		var activeRecordCall = compileActiveRecordRelationCall(callee, params);
		if (activeRecordCall != null) {
			return activeRecordCall;
		}
		var activeRecordProjectionCall = compileActiveRecordProjectionStaticCall(callee, params);
		if (activeRecordProjectionCall != null) {
			return activeRecordProjectionCall;
		}
		var activeRecordGroupCall = compileActiveRecordGroupStaticCall(callee, params);
		if (activeRecordGroupCall != null) {
			return activeRecordGroupCall;
		}
		var activeRecordSqlCall = compileActiveRecordSqlStaticCall(callee, params);
		if (activeRecordSqlCall != null) {
			return activeRecordSqlCall;
		}
		var stringCall = compileStringCall(callee, params);
		if (stringCall != null) {
			return stringCall;
		}
		var arrayCall = compileArrayCall(callee, params);
		if (arrayCall != null) {
			return arrayCall;
		}
		var actionControllerStoreCall = compileActionControllerStoreCall(callee, params);
		if (actionControllerStoreCall != null) {
			return actionControllerStoreCall;
		}
		var actionControllerParamsCall = compileActionControllerParamsCall(callee, params);
		if (actionControllerParamsCall != null) {
			return actionControllerParamsCall;
		}
		var actionControllerParamsRuntimeCall = compileActionControllerParamsRuntimeCall(callee, params);
		if (actionControllerParamsRuntimeCall != null) {
			return actionControllerParamsRuntimeCall;
		}
		var actionControllerResponseCall = compileActionControllerResponseCall(callee, params);
		if (actionControllerResponseCall != null) {
			return actionControllerResponseCall;
		}
		var activeStorageCall = compileActiveStorageCall(callee, params);
		if (activeStorageCall != null) {
			return activeStorageCall;
		}
		var actionCableCall = compileActionCableCall(callee, params);
		if (actionCableCall != null) {
			return actionCableCall;
		}
		var actionMailerCall = compileActionMailerCall(callee, params);
		if (actionMailerCall != null) {
			return actionMailerCall;
		}
		var info = staticCallInfo(callee);
		if (info == null) {
			return null;
		}
		var stringStaticCall = compileStringStaticCall(info, params);
		if (stringStaticCall != null) {
			return stringStaticCall;
		}
		var railsTestAssertion = compileRailsTestAssertionCall(info, params);
		if (railsTestAssertion != null) {
			return railsTestAssertion;
		}
		var railsTestRequest = compileRailsTestRequestCall(info, params);
		if (railsTestRequest != null) {
			return railsTestRequest;
		}
		var railsTestRequestParams = compileRailsTestRequestParamsCall(info, params);
		if (railsTestRequestParams != null) {
			return railsTestRequestParams;
		}
		if (info.owner == "rails.test.Dsl" && (info.name == "test" || info.name == "setup" || info.name == "teardown")) {
			Context.error('rails.test.Dsl.${info.name} is a compiler-erased RailsHx test declaration and can only be used at top level inside @:railsTests.',
				callee.pos);
			return RubyNil;
		}
		var actionCableStaticCall = compileActionCableStaticCall(info, params);
		if (actionCableStaticCall != null) {
			return actionCableStaticCall;
		}
		var turboStreamsCall = compileTurboStreamsCall(info, params);
		if (turboStreamsCall != null) {
			return turboStreamsCall;
		}
		var activeSupportNotificationsCall = compileActiveSupportNotificationsCall(info, params);
		if (activeSupportNotificationsCall != null) {
			return activeSupportNotificationsCall;
		}
		var activeStorageStaticCall = compileActiveStorageStaticCall(info, params);
		if (activeStorageStaticCall != null) {
			return activeStorageStaticCall;
		}
		var activeJobStaticCall = compileActiveJobStaticCall(info, params);
		if (activeJobStaticCall != null) {
			return activeJobStaticCall;
		}
		var actionMailerStaticCall = compileActionMailerStaticCall(info, params);
		if (actionMailerStaticCall != null) {
			return actionMailerStaticCall;
		}
		if (info.owner == "ruby.Symbol" || StringTools.endsWith(info.owner, ".Symbol_Impl_")) {
			// `ruby.Symbol` conversions are `@:from`/`@:to` functions, so implicit String <-> Symbol
			// casts arrive here as the same calls as the explicit `Symbol.of(...)`/`toString()`.
			if (info.name == "of") {
				return compileRubySymbol(params);
			}
			if (info.name == "toString" && params.length == 1) {
				return RubyCall(compileExpr(params[0]), "to_s", []);
			}
		}
		return switch [info.owner, info.name] {
			case ["rails.action_controller.PermitSpec", "field"]:
				compileRailsPermitSpecField(params);
			case ["rails.action_controller.PermitSpec", "nested"]:
				compileRailsPermitSpecNested(params);
			case ["Std", "string"]:
				compileRubyStringifyParam(params[0]);
			case ["Std", "is"] | ["Std", "isOfType"]:
				hxrubyCall(RubyRuntimeHelper.IsOfType, [compileParam(params, 0), compileTypeCheckParam(params, 1)]);
			case ["Std", "parseInt"]:
				hxrubyCall(RubyRuntimeHelper.ParseInt, [compileExpr(params[0])]);
			case ["Std", "parseFloat"]:
				hxrubyCall(RubyRuntimeHelper.ParseFloat, [compileExpr(params[0])]);
			case ["Reflect", name]:
				compileReflectCall(name, params);
			case ["Sys", "println"]:
				RubyKernelCallLowering.println(params[0], compileRubyStringifyParam(params[0]), shadowedKernelNames, activeBuildContext.isPortable());
			case ["Sys", "print"]:
				RubyKernelCallLowering.call("print", [compileRubyStringifyParam(params[0])], shadowedKernelNames);
			case ["Sys", "args"]:
				RubyRawExpr("ARGV");
			case ["Sys", "getEnv"]:
				RubyRawExpr("ENV[" + printParam(params, 0) + "]");
			case ["Sys", "putEnv"]:
				RubyRawExpr("ENV[" + printParam(params, 0) + "] = " + printParam(params, 1));
			case ["Sys", "getCwd"]:
				RubyRawExpr("Dir.pwd");
			case ["Sys", "setCwd"]:
				RubyRawExpr("Dir.chdir(" + printParam(params, 0) + ")");
			case ["Sys", "time"]:
				RubyRawExpr("Time.now.to_f");
			case ["Sys", "exit"]:
				RubyKernelCallLowering.call("exit", [compileParam(params, 0)], shadowedKernelNames);
			case ["StringTools", name = "trim" | "ltrim" | "rtrim"]:
				RubyStringLowering.trim(compileParam(params, 0), name != "rtrim", name != "ltrim", activeBuildContext.isPortable());
			case ["StringTools", "htmlEscape"]:
				rubyStringToolsHtmlEscape(params);
			case ["StringTools", "htmlUnescape"]:
				RubyRawExpr(printParam(params, 0)
					+ ".to_s.gsub('&lt;', '<').gsub('&gt;', '>').gsub('&quot;', 34.chr).gsub('&#039;', 39.chr).gsub('&amp;', '&')");
			case ["StringTools", "isSpace"]:
				hxrubyCall(RubyRuntimeHelper.StringToolsIsSpace, [compileParam(params, 0), compileParam(params, 1)]);
			case ["StringTools", "lpad"]:
				hxrubyCall(RubyRuntimeHelper.StringToolsLpad, [compileParam(params, 0), compileParam(params, 1), compileParam(params, 2)]);
			case ["StringTools", "rpad"]:
				hxrubyCall(RubyRuntimeHelper.StringToolsRpad, [compileParam(params, 0), compileParam(params, 1), compileParam(params, 2)]);
			case ["StringTools", "replace"]:
				rubyStringToolsReplace(params);
			case ["StringTools", "startsWith"]:
				RubyCall(compileParam(params, 0), "start_with?", [compileParam(params, 1)]);
			case ["StringTools", "endsWith"]:
				RubyCall(compileParam(params, 0), "end_with?", [compileParam(params, 1)]);
			case ["StringTools", "contains"]:
				RubyCall(compileParam(params, 0), "include?", [compileParam(params, 1)]);
			case ["StringTools", "hex"]:
				rubyStringToolsHex(params);
			case ["StringTools", "urlEncode"]:
				RubyStringLowering.urlEncode(compileParam(params, 0));
			case ["StringTools", "urlDecode"]:
				RubyStringLowering.urlDecode(compileParam(params, 0));
			case ["StringTools", "fastCodeAt"]:
				hxrubyCall(RubyRuntimeHelper.StringToolsFastCodeAt, [compileParam(params, 0), compileParam(params, 1)]);
			case ["StringTools", "isEof"]:
				hxrubyCall(RubyRuntimeHelper.StringToolsIsEof, [compileParam(params, 0)]);
			case ["StringTools", "iterator"]:
				hxrubyCall(RubyRuntimeHelper.NativeIterator, [RubyCall(compileParam(params, 0), "codepoints", [])]);
			case ["StringTools", "keyValueIterator"]:
				hxrubyCall(RubyRuntimeHelper.KeyValueIterator, [RubyCall(compileParam(params, 0), "codepoints", [])]);
			case _:
				null;
		}
	}

	static function rubyStringToolsHtmlEscape(params:Array<TypedExpr>):RubyExpr {
		return RubyStringLowering.htmlEscape(compileParam(params, 0), params.length > 1 ? compileParam(params, 1) : null, allocateSyntheticLocalName);
	}

	static function rubyStringToolsReplace(params:Array<TypedExpr>):RubyExpr {
		return
			RubyRawExpr("(->(string, needle, by) { needle.empty? ? (by.empty? ? string : string.each_char.to_a.join(by)) : string.gsub(needle) { by } }).call("
			+ printParam(params, 0)
			+ ".to_s, "
			+ printParam(params, 1)
			+ ".to_s, "
			+ printParam(params, 2)
			+ ".to_s)");
	}

	static function rubyStringToolsHex(params:Array<TypedExpr>):RubyExpr {
		var digits = params.length > 1 ? printParam(params, 1) : "nil";
		return RubyRawExpr("(->(value, digits) { out = (value.to_i & 0xffffffff).to_s(16).upcase; digits.nil? ? out : out.rjust(digits.to_i, '0') }).call("
			+ printParam(params, 0)
			+ ", "
			+ digits
			+ ")");
	}

	static function compileRailsTestAssertionCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		return RailsTestAssertionLowering.compile(info.owner, info.name, params, currentRailsTestAdapter, {
			compileExpr: compileExpr,
			printInlineExpr: printInlineExpr,
			renderRubyProc: renderRubyProc,
			renderRubyBlock: renderRubyBlock,
			railsStatusArg: railsStatusArg
		});
	}

	static function compileRailsTestRequestCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		if (info.owner != "rails.test.Request") {
			return null;
		}
		return switch info.name {
			case "get" | "post" | "patch" | "delete" if (params.length == 1 || params.length == 2):
				var args = [simplifyRubyIdentityBegin(printInlineExpr(params[0]))];
				if (params.length == 2) {
					args = args.concat(renderKeywordArgs(params[1]));
				}
				RubyRawExpr(info.name + "(" + args.join(", ") + ")");
			case "responseBody" if (params.length == 0):
				RubyRawExpr("response.body");
			case "responseMediaType" if (params.length == 0):
				RubyRawExpr("response.media_type");
			case _:
				null;
		}
	}

	static function compileRailsTestRequestParamsCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		if (info.owner != "rails.test.RequestParams") {
			return null;
		}
		return switch info.name {
			case "modelRoot" if (params.length == 2):
				var root = typedStringLiteral(params[0]);
				var attrs = activeRecordCriteriaArg(params[1]);
				if (root == null || attrs == null) {
					Context.error("RequestParams.model must lower to a literal root and object-literal attrs.", params[0].pos);
					RubyNil;
				} else {
					RubyRawExpr("{" + quoteRubyStringForCode(root) + " => {" + attrs + "}}");
				}
			case _:
				null;
		}
	}

	static function compileRubyStringify(value:RubyExpr):RubyExpr {
		return hxrubyCall(RubyRuntimeHelper.Stringify, [value]);
	}

	static function hxrubyCall(helper:RubyRuntimeHelper, args:Array<RubyExpr>):RubyExpr {
		markCoreRuntimeUse();
		return RubyRuntimeCall(RubyRuntimePlan.select(helper), args);
	}

	/** Builds a helper call that raises a Haxe value, which also needs the exception runtime. **/
	static function hxrubyRaisingCall(helper:RubyRuntimeHelper, args:Array<RubyExpr>):RubyExpr {
		needsHxException = true;
		return hxrubyCall(helper, args);
	}

	static function markCoreRuntimeUse():Void {
		needsCoreRuntime = true;
		hxrubyCallCount++;
	}

	static function hasHXRubyRuntimeReference(code:String):Bool {
		return code.indexOf("HXRuby.") != -1 || code.indexOf("HXRuby::") != -1;
	}

	static function compileRubyStringifyParam(value:TypedExpr):RubyExpr {
		return switch (value.expr) {
			case TConst(TNull):
				RubyString("null");
			case _:
				hxrubyCall(RubyRuntimeHelper.Stringify, [compileExpr(value)]);
		}
	}

	static function compileReflectCall(name:String, params:Array<TypedExpr>):RubyExpr {
		return switch name {
			case "hasField":
				hxrubyCall(RubyRuntimeHelper.ReflectHasField, [compileParam(params, 0), compileParam(params, 1)]);
			case "field":
				hxrubyCall(RubyRuntimeHelper.ReflectField, [compileParam(params, 0), compileParam(params, 1)]);
			case "setField":
				hxrubyCall(RubyRuntimeHelper.ReflectSetField, [compileParam(params, 0), compileParam(params, 1), compileParam(params, 2)]);
			case "getProperty":
				hxrubyCall(RubyRuntimeHelper.ReflectGetProperty, [compileParam(params, 0), compileParam(params, 1)]);
			case "setProperty":
				hxrubyCall(RubyRuntimeHelper.ReflectSetProperty, [compileParam(params, 0), compileParam(params, 1), compileParam(params, 2)]);
			case "callMethod":
				hxrubyCall(RubyRuntimeHelper.ReflectCallMethod, [compileParam(params, 0), compileParam(params, 1), compileParam(params, 2)]);
			case "fields":
				hxrubyCall(RubyRuntimeHelper.ReflectFields, [compileParam(params, 0)]);
			case "isFunction":
				hxrubyCall(RubyRuntimeHelper.ReflectIsFunction, [compileParam(params, 0)]);
			case "compare":
				hxrubyCall(RubyRuntimeHelper.ReflectCompare, [compileParam(params, 0), compileParam(params, 1)]);
			case "compareMethods":
				hxrubyCall(RubyRuntimeHelper.ReflectCompareMethods, [compileParam(params, 0), compileParam(params, 1)]);
			case "isObject":
				hxrubyCall(RubyRuntimeHelper.ReflectIsObject, [compileParam(params, 0)]);
			case "isEnumValue":
				hxrubyCall(RubyRuntimeHelper.ReflectIsEnumValue, [compileParam(params, 0)]);
			case "deleteField":
				hxrubyCall(RubyRuntimeHelper.ReflectDeleteField, [compileParam(params, 0), compileParam(params, 1)]);
			case "copy":
				hxrubyCall(RubyRuntimeHelper.ReflectCopy, [compileParam(params, 0)]);
			case "makeVarArgs":
				hxrubyCall(RubyRuntimeHelper.ReflectMakeVarArgs, [compileParam(params, 0)]);
			case _:
				RubyNil;
		}
	}

	static function compileArrayCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (isArrayReceiverFieldAccess(target, access)):
				var receiver = compileExpr(target);
				switch (fieldAccessRawName(access)) {
					case "concat":
						RubyBinary("+", receiver, compileParam(params, 0));
					case "join": activeBuildContext.isPortable() || !RubyStringConcatSemantics.joinKeepsRubyText(target) ? hxrubyCall(RubyRuntimeHelper.ArrayJoin,
							[receiver, compileParam(params, 0)]) : RubyCall(receiver, "join", [compileParam(params, 0)]);
					case "push":
						RubyCall(RubyCall(receiver, "push", [compileParam(params, 0)]), "length", []);
					case "reverse":
						RubyRawExpr("(" + printInlineExpr(target) + ".reverse!; nil)");
					case "slice":
						hxrubyCall(RubyRuntimeHelper.ArraySlice, [
							receiver,
							compileParam(params, 0),
							params.length > 1 ? compileExpr(params[1]) : RubyNil
						]);
					case "sort":
						hxrubyCall(RubyRuntimeHelper.ArraySort, [receiver, compileParam(params, 0)]);
					case "splice":
						hxrubyCall(RubyRuntimeHelper.ArraySplice, [receiver, compileParam(params, 0), compileParam(params, 1)]);
					case "toString":
						compileRubyStringify(receiver);
					case "insert":
						hxrubyCall(RubyRuntimeHelper.ArrayInsert, [receiver, compileParam(params, 0), compileParam(params, 1)]);
					case "remove":
						hxrubyCall(RubyRuntimeHelper.ArrayRemove, RubyEqualityLowering.searchArguments(target, params[0], [receiver, compileParam(params, 0)]));
					case "contains":
						RubyEqualityLowering.contains(target, params[0], receiver, compileParam(params, 0), markCoreRuntimeUse);
					case "indexOf":
						hxrubyCall(RubyRuntimeHelper.ArrayIndexOf, RubyEqualityLowering.searchArguments(target, params[0], [
							receiver,
							compileParam(params, 0),
							params.length > 1 ? compileExpr(params[1]) : RubyNil
						]));
					case "lastIndexOf":
						hxrubyCall(RubyRuntimeHelper.ArrayLastIndexOf, RubyEqualityLowering.searchArguments(target, params[0], [
							receiver,
							compileParam(params, 0),
							params.length > 1 ? compileExpr(params[1]) : RubyNil
						]));
					case "copy":
						RubyCall(receiver, "dup", []);
					case "map":
						compileNativeArrayTransform(receiver, "map", params[0]);
					case "filter":
						compileNativeArrayTransform(receiver, "select", params[0]);
					case "resize":
						hxrubyCall(RubyRuntimeHelper.ArrayResize, [receiver, compileParam(params, 0)]);
					case "keyValueIterator":
						hxrubyCall(RubyRuntimeHelper.KeyValueIterator, [receiver]);
					case _:
						null;
				}
			case _:
				null;
		}
	}

	/**
		Lowers behavior-preserving Haxe Array transforms to native Ruby blocks.

		Ruby `Array#map` and `Array#select` have the same new-array, element-order,
		and one-callback-per-element contract used by Haxe `map` and `filter`.
		Tail-safe inline functions therefore become ordinary Ruby blocks. Stored
		functions and inline callbacks with a non-tail Haxe `return` remain strict
		Ruby lambdas passed with `&`; otherwise Ruby's block-local `return` rules
		could incorrectly exit the enclosing generated method.
	**/
	static function compileNativeArrayTransform(receiver:RubyExpr, method:String, callback:TypedExpr):RubyExpr {
		if (isFunctionExpr(callback) && !RubyBlockSemantics.inlineFunctionNeedsLambda(callback)) {
			return RubyCallableCall(receiver, method, [], compileRubyBlockNode(callback));
		}
		return RubyCallableCall(receiver, method, [RubyBlockPassArgument(compileExpr(callback))]);
	}

	static function compileStringCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (isStringExpr(target) || isStringFieldAccess(access)):
				switch (fieldAccessRawName(access)) {
					case "substr" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringSubstr, [compileExpr(target), compileParam(params, 0)]);
					case "substr" if (params.length == 2):
						hxrubyCall(RubyRuntimeHelper.StringSubstr, [compileExpr(target), compileParam(params, 0), compileParam(params, 1)]);
					case "charAt" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringCharAt, [compileExpr(target), compileParam(params, 0)]);
					case "charCodeAt" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringCharCodeAt, [compileExpr(target), compileParam(params, 0)]);
					case "indexOf" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringIndexOf, [compileExpr(target), compileParam(params, 0)]);
					case "indexOf" if (params.length == 2):
						hxrubyCall(RubyRuntimeHelper.StringIndexOf, [compileExpr(target), compileParam(params, 0), compileParam(params, 1)]);
					case "lastIndexOf" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringLastIndexOf, [compileExpr(target), compileParam(params, 0)]);
					case "lastIndexOf" if (params.length == 2):
						hxrubyCall(RubyRuntimeHelper.StringLastIndexOf, [compileExpr(target), compileParam(params, 0), compileParam(params, 1)]);
					case "split" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringSplit, [compileExpr(target), compileParam(params, 0)]);
					case "substring" if (params.length == 1):
						hxrubyCall(RubyRuntimeHelper.StringSubstring, [compileExpr(target), compileParam(params, 0)]);
					case "substring" if (params.length == 2):
						hxrubyCall(RubyRuntimeHelper.StringSubstring, [compileExpr(target), compileParam(params, 0), compileParam(params, 1)]);
					case "toUpperCase" if (params.length == 0):
						RubyCall(compileExpr(target), "upcase", []);
					case "toLowerCase" if (params.length == 0):
						RubyCall(compileExpr(target), "downcase", []);
					case _:
						null;
				}
			case _:
				null;
		}
	}

	static function compileStringStaticCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		if (info.owner != "String") {
			return null;
		}
		return switch info.name {
			case "fromCharCode" if (params.length == 1):
				RubyRawExpr("(" + printParam(params, 0) + ").chr(Encoding::UTF_8)");
			case _:
				null;
		}
	}

	static function isStringExpr(expr:TypedExpr):Bool {
		return TypeTools.toString(expr.t) == "String";
	}

	/** A member of the String class, as in a `Null<String>` receiver. A Dynamic receiver is not one: its value decides at run time. **/
	static function isStringFieldAccess(access:haxe.macro.Type.FieldAccess):Bool {
		return switch (access) {
			case FInstance(classRef, _, _):
				var classType = classRef.get();
				fullTypeName(classType.pack, classType.name) == "String";
			case _:
				false;
		}
	}

	static function isStringComparison(op:haxe.macro.Expr.Binop, lhs:TypedExpr, rhs:TypedExpr):Bool {
		return switch op {
			case OpGt | OpGte | OpLt | OpLte: isStringExpr(lhs) && isStringExpr(rhs);
			case _:
				false;
		}
	}

	static function compileActiveRecordRelationCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access)
				if (fieldAccessRawName(access) == "transaction"
					&& (params.length == 1 || params.length == 2)
					&& isFunctionExpr(params[0])):
				var options = params.length == 2 ? activeRecordTransactionOptions(params[1]) : [];
				RubyRawExpr(printInlineExpr(target) + ".transaction(" + options.join(", ") + ") " + renderRubyBlock(params[0]));
			case TField(target, access) if ((fieldAccessRawName(access) == "where" || fieldAccessRawName(access) == "rewhere")
				&& params.length == 1):
				var criteria = activeRecordCriteriaArg(params[0]);
				if (criteria != null) {
					RubyCall(compileExpr(target), fieldAccessRawName(access), [RubyRawExpr(criteria)]);
				} else if (fieldAccessRawName(access) == "where") {
					var predicate = activeRecordPredicateArg(params[0]);
					predicate == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(predicate)]);
				} else {
					null;
				}
			case TField(target, access) if ((fieldAccessRawName(access) == "whereNot" || fieldAccessRawName(access) == "where_not")
				&& params.length == 1):
				var criteria = activeRecordCriteriaArg(params[0]);
				if (criteria != null) {
					RubyRawExpr(printInlineExpr(target) + ".where.not(" + criteria + ")");
				} else {
					var predicate = activeRecordPredicateArg(params[0]);
					predicate == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + predicate + ")");
				}
			case TField(target, access) if (fieldAccessRawName(access) == "whereExpr" && params.length == 1):
				var predicate = activeRecordPredicateArg(params[0]);
				predicate == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(predicate)]);
			case TField(target, access) if (fieldAccessRawName(access) == "whereNotExpr" && params.length == 1):
				var predicate = activeRecordPredicateArg(params[0]);
				predicate == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + predicate + ")");
			case TField(target, access) if (fieldAccessRawName(access) == "whereSql" && params.length == 1):
				RubyCall(compileExpr(target), "where", [RubyRawExpr(activeRecordSqlArg(params[0]))]);
			case TField(target, access) if (fieldAccessRawName(access) == "whereNotSql" && params.length == 1):
				RubyRawExpr(printInlineExpr(target) + ".where.not(" + activeRecordSqlArg(params[0]) + ")");
			case TField(target, access) if (fieldAccessRawName(access) == "whereIn" && params.length == 2):
				var criteria = activeRecordFieldCriteriaArg(params[0], params[1]);
				criteria == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(criteria)]);
			case TField(target, access) if (fieldAccessRawName(access) == "whereNotIn" && params.length == 2):
				var criteria = activeRecordFieldCriteriaArg(params[0], params[1]);
				criteria == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + criteria + ")");
			case TField(target, access) if (fieldAccessRawName(access) == "whereBetween" && params.length == 3):
				var criteria = activeRecordFieldRangeCriteriaArg(params[0], params[1], params[2]);
				criteria == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(criteria)]);
			case TField(target, access) if (fieldAccessRawName(access) == "whereNotBetween" && params.length == 3):
				var criteria = activeRecordFieldRangeCriteriaArg(params[0], params[1], params[2]);
				criteria == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + criteria + ")");
			case TField(target, access) if (isActiveRecordComparisonPredicate(fieldAccessRawName(access)) && params.length == 2):
				var predicate = activeRecordComparisonPredicateArg(params[0], activeRecordComparisonOp(fieldAccessRawName(access)), params[1]);
				predicate == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(predicate)]);
			case TField(target, access) if (isActiveRecordNegatedComparisonPredicate(fieldAccessRawName(access)) && params.length == 2):
				var predicate = activeRecordComparisonPredicateArg(params[0], activeRecordComparisonOp(fieldAccessRawName(access)), params[1]);
				predicate == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + predicate + ")");
			case TField(target, access) if (fieldAccessRawName(access) == "whereNull" && params.length == 1):
				var criteria = activeRecordFieldNilCriteriaArg(params[0]);
				criteria == null ? null : RubyCall(compileExpr(target), "where", [RubyRawExpr(criteria)]);
			case TField(target, access) if (fieldAccessRawName(access) == "whereNotNull" && params.length == 1):
				var criteria = activeRecordFieldNilCriteriaArg(params[0]);
				criteria == null ? null : RubyRawExpr(printInlineExpr(target) + ".where.not(" + criteria + ")");
			case TField(target, access)
				if ((fieldAccessRawName(access) == "create"
					|| fieldAccessRawName(access) == "createBang"
					|| fieldAccessRawName(access) == "build")
					&& params.length == 1):
				var attrs = activeRecordCriteriaArg(params[0]);
				if (attrs == null) {
					null;
				} else {
					var methodName = switch (fieldAccessRawName(access)) {
						case "createBang": "create!";
						case "build": "new";
						case _: "create";
					}
					RubyCall(compileExpr(target), methodName, [RubyRawExpr(attrs)]);
				}
			case TField(target, access) if ((fieldAccessRawName(access) == "findBy" || fieldAccessRawName(access) == "find_by")
				&& params.length == 1):
				var criteria = activeRecordCriteriaArg(params[0]);
				criteria == null ? null : RubyCall(compileExpr(target), "find_by", [RubyRawExpr(criteria)]);
			case TField(target, access) if ((fieldAccessRawName(access) == "exists" || fieldAccessRawName(access) == "exists?")
				&& params.length <= 1):
				if (params.length == 0) {
					RubyCall(compileExpr(target), "exists?", []);
				} else {
					var criteria = activeRecordCriteriaArg(params[0]);
					criteria == null ? null : RubyCall(compileExpr(target), "exists?", [RubyRawExpr(criteria)]);
				}
			case TField(target, access) if ((fieldAccessRawName(access) == "order" || fieldAccessRawName(access) == "reorder")
				&& params.length == 1):
				var orderArg = activeRecordOrderArg(params[0]);
				orderArg == null ? null : RubyCall(compileExpr(target), fieldAccessRawName(access), [RubyRawExpr(orderArg)]);
			case TField(target, access) if ((fieldAccessRawName(access) == "orderSql" || fieldAccessRawName(access) == "reorderSql")
				&& params.length == 1):
				var methodName = fieldAccessRawName(access) == "orderSql" ? "order" : "reorder";
				RubyCall(compileExpr(target), methodName, [RubyRawExpr(activeRecordSqlArg(params[0]))]);
			case TField(target, access) if (fieldAccessRawName(access) == "pluck" && params.length == 1):
				var fieldName = activeRecordFieldName(params[0]);
				fieldName == null ? null : RubyCall(compileExpr(target), "pluck", [RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))]);
			case TField(target, access)
				if ((fieldAccessRawName(access) == "minimum"
					|| fieldAccessRawName(access) == "maximum"
					|| fieldAccessRawName(access) == "sum"
					|| fieldAccessRawName(access) == "average")
					&& params.length == 1):
				var fieldName = activeRecordFieldName(params[0]);
				fieldName == null ? null : RubyCall(compileExpr(target), fieldAccessRawName(access), [RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))]);
			case TField(target, access) if (fieldAccessRawName(access) == "select" && params.length == 1):
				var fieldName = activeRecordFieldName(params[0]);
				fieldName == null ? null : RubyCall(compileExpr(target), "select", [RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))]);
			case TField(target, access) if (isActiveRecordAssociationRelationMethod(fieldAccessRawName(access)) && params.length == 1):
				var associationArg = activeRecordAssociationArg(params[0]);
				associationArg == null ? null : RubyCall(compileExpr(target), activeRecordAssociationRelationMethodName(fieldAccessRawName(access)),
					[RubyRawExpr(associationArg)]);
			case TField(target, access) if (fieldAccessRawName(access) == "lock" && params.length <= 1):
				if (params.length == 0) {
					RubyCall(compileExpr(target), "lock", []);
				} else {
					RubyCall(compileExpr(target), "lock", [activeRecordLockArg(params[0])]);
				}
			case _:
				null;
		}
	}

	static function compileActiveRecordProjectionStaticCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var info = staticCallInfo(callee);
		if (info == null || info.owner != "rails.active_record.ProjectionRuntime") {
			return null;
		}
		if (info.name == "pluck" && params.length == 3) {
			var fieldNames = staticStringArray(params[1]);
			var keys = staticStringArray(params[2]);
			if (fieldNames == null || keys == null || fieldNames.length == 0 || fieldNames.length != keys.length) {
				Context.error("ProjectionRuntime.pluck expects matching static field and key arrays emitted by Projection.pluck.", callee.pos);
			}
			var pluckArgs = [
				for (fieldName in fieldNames)
					RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))
			];
			return RailsActiveRecordResultLowering.projection(RubyCall(compileExpr(params[0]), "pluck", pluckArgs), keys,
				allocateSyntheticLocalName("projection_row"), allocateSyntheticLocalName("projection_values"));
		}
		if (info.name == "group" && params.length == 4) {
			var groupField = staticString(params[1]);
			var keys = staticStringArray(params[2]);
			var values = staticArrayElements(params[3]);
			if (groupField == null || keys == null || values == null || keys.length == 0 || keys.length != values.length) {
				Context.error("ProjectionRuntime.group expects a static group field, matching keys, and expression array emitted by Projection.group.",
					callee.pos);
			}
			var pluckArgs = [];
			for (value in values) {
				var arg = activeRecordProjectionArg(value);
				if (arg == null) {
					Context.error("ProjectionRuntime.group expects field refs or typed aggregate expressions emitted by Projection.group.", value.pos);
				}
				pluckArgs.push(RubyRawExpr(arg));
			}
			var grouped = RubyCall(compileExpr(params[0]), "group", [RubyRawExpr(":" + RubyNaming.toMethodName(groupField))]);
			return RailsActiveRecordResultLowering.projection(RubyCall(grouped, "pluck", pluckArgs), keys, allocateSyntheticLocalName("projection_row"),
				allocateSyntheticLocalName("projection_values"));
		}
		return null;
	}

	static function compileActiveRecordGroupStaticCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var info = staticCallInfo(callee);
		if (info == null || info.owner != "rails.active_record.GroupRuntime") {
			return null;
		}
		needsActiveRecordMaps = true;
		markCoreRuntimeUse();
		if (info.name == "count" && params.length == 3) {
			var fieldName = staticString(params[1]);
			var keyKind = RailsActiveRecordResultLowering.groupCountKeyKind(staticString(params[2]));
			if (fieldName == null || keyKind == null) {
				Context.error("GroupRuntime.count expects static field and key-kind strings emitted by Group.count.", callee.pos);
			}
			var groupedCount = RubyCall(RubyCall(compileExpr(params[0]), "group", [RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))]), "count", []);
			return RailsActiveRecordResultLowering.groupedCount(groupedCount, keyKind, allocateSyntheticLocalName("grouped_count_entry"),
				allocateSyntheticLocalName("grouped_count_map"));
		}
		if (info.name == "countHaving" && params.length == 4) {
			var fieldName = staticString(params[1]);
			var keyKind = RailsActiveRecordResultLowering.groupCountKeyKind(staticString(params[2]));
			var predicate = activeRecordPredicateArg(params[3]);
			if (fieldName == null || keyKind == null || predicate == null) {
				Context.error("GroupRuntime.countHaving expects static field/key strings and a typed predicate emitted by Group.countHaving.", callee.pos);
			}
			var grouped = RubyCall(compileExpr(params[0]), "group", [RubyRawExpr(":" + RubyNaming.toMethodName(fieldName))]);
			var having = RubyCall(grouped, "having", [RubyRawExpr(predicate)]);
			return RailsActiveRecordResultLowering.groupedCount(RubyCall(having, "count", []), keyKind, allocateSyntheticLocalName("grouped_count_entry"),
				allocateSyntheticLocalName("grouped_count_map"));
		}
		return null;
	}

	static function compileActiveRecordSqlStaticCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var info = staticCallInfo(callee);
		if (info == null || !isActiveRecordSqlOwner(info.owner) || !isActiveRecordSqlUnsafeCall(info.name) || params.length != 1) {
			return null;
		}
		return compileExpr(params[0]);
	}

	static function staticString(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				null;
		}
	}

	static function staticStringArray(expr:TypedExpr):Null<Array<String>> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					switch (unwrapTypedExpr(value).expr) {
						case TConst(TString(raw)):
							out.push(raw);
						case _:
							return null;
					}
				}
				out;
			case _:
				null;
		}
	}

	static function staticArrayElements(expr:TypedExpr):Null<Array<TypedExpr>> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values): values;
			case _: null;
		}
	}

	static function compileActiveStorageCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access):
				var attachment = typedExprRailsAttachmentName(target);
				if (attachment == null || params.length == 0) {
					null;
				} else {
					var receiver = RubyCall(compileExpr(params[0]), RubyNaming.toMethodName(attachment), []);
					switch (fieldAccessRawName(access)) {
						case "attached":
							RubyCall(receiver, "attached?", []);
						case "attach" | "attachUnchecked" if (params.length == 2):
							RubyCall(receiver, "attach", [RubyRawExpr(printActiveStorageAttachableValue(params[1]))]);
						case "purge":
							RubyCall(receiver, "purge", []);
						case _:
							null;
					}
				}
			case _:
				null;
		}
	}

	static function compileActiveStorageStaticCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		if (isActiveStorageAttachableOwner(info.owner)) {
			return compileActiveStorageAttachableStaticCall(info.name, params);
		}
		if (isActiveStorageAttachablesOwner(info.owner)) {
			return compileActiveStorageAttachablesStaticCall(info.name, params);
		}
		if (info.owner.indexOf("rails.active_storage") == -1 || params.length < 2) {
			return null;
		}
		var attachment = typedExprRailsAttachmentName(params[0]);
		if (attachment == null) {
			return null;
		}
		var receiver = RubyCall(compileExpr(params[1]), RubyNaming.toMethodName(attachment), []);
		return switch (info.name) {
			case "attached":
				RubyCall(receiver, "attached?", []);
			case "attach" | "attachUnchecked" if (params.length == 3):
				RubyCall(receiver, "attach", [RubyRawExpr(printActiveStorageAttachableValue(params[2]))]);
			case "purge":
				RubyCall(receiver, "purge", []);
			case _:
				null;
		}
	}

	static function compileActiveStorageAttachableStaticCall(name:String, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch name {
			case "signedId" | "typedSignedId" | "blob" if (params.length == 1):
				RubyRawExpr(printInlineExpr(params[0]));
			case "io" if (params.length == 2 || params.length == 3):
				RubyRawExpr(printActiveStorageAttachableHash(params[0], params[1], params.length == 3 ? params[2] : null));
			case "unchecked" if (params.length == 1):
				RubyRawExpr(printInlineExpr(params[0]));
			case _:
				null;
		}
	}

	static function compileActiveStorageAttachablesStaticCall(name:String, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch name {
			case "signedIds" | "typedSignedIds" if (params.length == 1):
				RubyRawExpr(printInlineExpr(params[0]));
			case "of" if (params.length == 1):
				RubyRawExpr(printActiveStorageAttachablesArray(params[0]));
			case "unchecked" if (params.length == 1):
				RubyRawExpr(printInlineExpr(params[0]));
			case _:
				null;
		}
	}

	static function compileActiveJobStaticCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch [info.owner, info.name] {
			case [
				"rails.active_job.DeserializationError" | "ActiveJob::DeserializationError",
				"raise"
			] if (params.length == 0):
				RubyRawExpr("(raise ActiveJob::DeserializationError.new)");
			case [
				"rails.active_job.DeserializationError" | "ActiveJob::DeserializationError",
				"raise"
			] if (params.length == 1):
				RubyRawExpr("(raise ActiveJob::DeserializationError.new(" + printInlineExpr(params[0]) + "))");
			case _:
				null;
		}
	}

	static function printActiveStorageAttachableValue(value:TypedExpr):String {
		return switch (unwrapTypedExpr(value).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info != null && isActiveStorageAttachableOwner(info.owner)) {
					switch (info.name) {
						case "signedId" | "typedSignedId" | "blob" if (params.length == 1):
							printInlineExpr(params[0]);
						case "io" if (params.length == 2 || params.length == 3):
							printActiveStorageAttachableHash(params[0], params[1], params.length == 3 ? params[2] : null);
						case "unchecked" if (params.length == 1):
							printInlineExpr(params[0]);
						case _:
							printInlineExpr(value);
					}
				} else if (info != null && isActiveStorageAttachablesOwner(info.owner)) {
					switch (info.name) {
						case "signedIds" | "typedSignedIds" if (params.length == 1):
							printInlineExpr(params[0]);
						case "of" if (params.length == 1):
							printActiveStorageAttachablesArray(params[0]);
						case "unchecked" if (params.length == 1):
							printInlineExpr(params[0]);
						case _:
							printInlineExpr(value);
					}
				} else {
					printInlineExpr(value);
				}
			case TArrayDecl(_):
				printInlineExpr(value);
			case _:
				printInlineExpr(value);
		}
	}

	static function printActiveStorageAttachablesArray(values:TypedExpr):String {
		return switch (unwrapTypedExpr(values).expr) {
			case TArrayDecl(items):
				"[" + [for (item in items) printActiveStorageAttachableValue(item)].join(", ") + "]";
			case _:
				Context.error("Attachables.of(...) expects an array literal so RailsHx can emit deterministic Rails attachables.", values.pos);
		}
	}

	static function printActiveStorageAttachableHash(io:TypedExpr, filename:TypedExpr, options:Null<TypedExpr>):String {
		var fields = [
			quoteRubyStringForCode("io") + " => " + printInlineExpr(io),
			quoteRubyStringForCode("filename") + " => " + printInlineExpr(filename)
		];
		if (options != null) {
			for (field in activeStorageAttachableOptionFields(options)) {
				switch field.name {
					case "contentType":
						fields.push(quoteRubyStringForCode("content_type") + " => " + printInlineExpr(field.expr));
					case _:
						Context.error("Attachable.io options support only contentType.", field.expr.pos);
				}
			}
		}
		return "{" + fields.join(", ") + "}";
	}

	static function activeStorageAttachableOptionFields(options:TypedExpr):Array<{name:String, expr:TypedExpr}> {
		return switch (unwrapTypedExpr(options).expr) {
			case TObjectDecl(fields):
				fields;
			case TConst(TNull):
				[];
			case _:
				Context.error("Attachable.io options must be an object literal so RailsHx can emit deterministic Rails attachable kwargs.", options.pos);
		}
	}

	static function isActiveStorageAttachableOwner(owner:String):Bool {
		return owner == "rails.active_storage.Attachable" || StringTools.endsWith(owner, ".Attachable_Impl_");
	}

	static function isActiveStorageAttachablesOwner(owner:String):Bool {
		return owner == "rails.active_storage.Attachables" || StringTools.endsWith(owner, ".Attachables_Impl_");
	}

	static function compileActionCableCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableTestConnect") && params.length == 2):
				RubyCallableCall(RubyLocal("self"), "connect", [
					RubyKeywordArgument("params", RubyHash([{key: actionCableConnectionParamName(params[0]), value: compileExpr(params[1])}]))
				]);
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableTestConnectionValue") && params.length == 1):
				RubyMember(RubyCall(RubyLocal("self"), "connection", []), actionCableConnectionIdentifierName(params[0]));
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableTestReject") && params.length == 1):
				RubyCallableCall(RubyLocal("self"), "assert_reject_connection", [], compileRubyBlockNode(params[0]));
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableTestSubscribe") && params.length == 1):
				RubyCall(RubyLocal("self"), "subscribe", [actionCableTestSubscriptionParams(params[0])]);
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableParam") && params.length == 1):
				RubyRawExpr("params[" + actionCableParamKey(params[0]) + "]");
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableConnectionParam") && params.length == 1):
				RubyRawExpr("request.params[" + actionCableConnectionParamKey(params[0]) + "]");
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableConnectionAssign") && params.length == 2):
				RubyRawExpr("self." + actionCableConnectionIdentifierName(params[0]) + " = " + printParam(params, 1));
			case TField(_, access) if (hasFieldAccessMeta(access, ":railsActionCableConnectionAccess") && params.length == 1):
				RubyRawExpr(actionCableConnectionIdentifierName(params[0]));
			case _:
				null;
		}
	}

	static function actionCableConnectionParamName(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (params.length == 1):
				var info = staticCallInfo(callee);
				var value = staticString(params[0]);
				if (info != null && info.name == "named" && isActionCableConnectionParamOwner(info.owner) && value != null) {
					RubyNaming.toMethodName(value);
				} else {
					Context.error("ConnectionTestCase.connectWithParam expects a static ConnectionParam<T> token.", expr.pos);
				}
			case TField(_, FStatic(_, fieldRef)):
				var field = fieldRef.get();
				var fieldExpr = field.expr();
				fieldExpr == null ? RubyNaming.toMethodName(field.name) : actionCableConnectionParamName(fieldExpr);
			case _:
				Context.error("ConnectionTestCase.connectWithParam expects a static ConnectionParam<T> token.", expr.pos);
		}
	}

	/**
		Render typed Haxe subscription records as Rails-native snake_case params.

		Haxe callers retain normal camelCase field completion while the tested
		channel sees the same keys a real ActionCable client sends. Restricting
		this conversion to the channel-test facade avoids changing ordinary Haxe
		object/hash semantics elsewhere in Ruby output.
	**/
	static function actionCableTestSubscriptionParams(expr:TypedExpr):RubyExpr {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				RubyHash([
					for (field in fields)
						{key: RubyNaming.toMethodName(field.name), value: compileExpr(field.expr)}
				]);
			case _:
				Context.error("ChannelTestCase.subscribe expects a typed object literal so RailsHx can deterministically map Haxe field names to Rails subscription keys.",
					expr.pos);
				RubyHash([]);
		}
	}

	static function compileActionCableStaticCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch [info.owner, info.name] {
			case ["rails.ActionCable", "broadcast"] if (params.length == 2):
				RubyRawExpr("ActionCable.server.broadcast(" + printParam(params, 0) + ", " + printParam(params, 1) + ")");
			case _:
				if (info.name == "named"
					&& params.length == 1
					&& (isActionCableStreamOwner(info.owner)
						|| isActionCableSubscriptionParamOwner(info.owner)
						|| isActionCableConnectionIdentifierOwner(info.owner)
						|| isActionCableConnectionParamOwner(info.owner))) {
					compileExpr(params[0]);
				} else {
					null;
				}
		}
	}

	static function compileActionMailerCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (fieldAccessRawName(access) == "param"
				&& params.length == 1
				&& isActionMailerBaseType(target.t)):
				RubyRawExpr("params[" + actionMailerParamKey(params[0]) + "]");
			case TField(target, access)
				if ((fieldAccessRawName(access) == "add" || fieldAccessRawName(access) == "addUnchecked")
					&& params.length == 2
					&& isActionMailerAttachmentsType(target.t)):
				compileActionMailerAttachmentAssign(target, params[0], params[1]);
			case _:
				null;
		}
	}

	static function compileActionMailerStaticCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch [info.owner, info.name] {
			case [owner, "add" | "addUnchecked"] if (params.length == 3 && isActionMailerAttachmentsOwner(owner)):
				compileActionMailerAttachmentAssign(params[0], params[1], params[2]);
			case [owner, "ofString"] if (params.length == 1 && isActionMailerAttachmentValueOwner(owner)):
				RubyRawExpr(printInlineExpr(params[0]));
			case [owner, "content"] if ((params.length == 1 || params.length == 2) && isActionMailerAttachmentValueOwner(owner)):
				RubyRawExpr(printActionMailerAttachmentHash(params[0], params.length == 2 ? params[1] : null));
			case [owner, "unchecked"] if (params.length == 1 && isActionMailerAttachmentValueOwner(owner)):
				RubyRawExpr(printInlineExpr(params[0]));
			case _:
				null;
		}
	}

	static function compileActionMailerAttachmentAssign(target:TypedExpr, name:TypedExpr, value:TypedExpr):RubyExpr {
		return RubyRawExpr(printActionMailerAttachmentTarget(target)
			+ "["
			+ printInlineExpr(name)
			+ "] = "
			+ printActionMailerAttachmentValue(value));
	}

	static function printActionMailerAttachmentTarget(target:TypedExpr):String {
		return switch (unwrapTypedExpr(target).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info != null
					&& (info.name == "inlineAttachments" || info.name == "inline")
					&& params.length == 1
					&& isActionMailerAttachmentsOwner(info.owner)) {
					printInlineExpr(params[0]) + ".inline()";
				} else {
					printInlineExpr(target);
				}
			case _:
				printInlineExpr(target);
		}
	}

	static function printActionMailerAttachmentValue(value:TypedExpr):String {
		return switch (unwrapTypedExpr(value).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info == null || !isActionMailerAttachmentValueOwner(info.owner)) {
					printInlineExpr(value);
				} else {
					switch (info.name) {
						case "ofString" if (params.length == 1):
							printInlineExpr(params[0]);
						case "content" if (params.length == 1 || params.length == 2):
							printActionMailerAttachmentHash(params[0], params.length == 2 ? params[1] : null);
						case "unchecked" if (params.length == 1):
							printInlineExpr(params[0]);
						case _:
							printInlineExpr(value);
					}
				}
			case _:
				printInlineExpr(value);
		}
	}

	static function printActionMailerAttachmentHash(content:TypedExpr, options:Null<TypedExpr>):String {
		var fields = ["content: " + printInlineExpr(content)];
		if (options != null) {
			for (field in actionMailerAttachmentOptionFields(options)) {
				switch (field.name) {
					case "mimeType":
						fields.push("mime_type: " + printInlineExpr(field.expr));
					case "encoding":
						fields.push("encoding: " + printInlineExpr(field.expr));
					case _:
						Context.error("AttachmentValue.content options support only mimeType and encoding.", field.expr.pos);
				}
			}
		}
		return "{" + fields.join(", ") + "}";
	}

	static function actionMailerAttachmentOptionFields(options:TypedExpr):Array<{name:String, expr:TypedExpr}> {
		return switch (unwrapTypedExpr(options).expr) {
			case TObjectDecl(fields):
				fields;
			case TConst(TNull):
				[];
			case _:
				Context.error("AttachmentValue.content options must be an object literal so RailsHx can emit deterministic Rails attachment kwargs.",
					options.pos);
		}
	}

	static function isActionMailerAttachmentsType(type:haxe.macro.Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(ref, _):
				isActionMailerAttachmentsOwner(fullTypeName(ref.get().pack, ref.get().name));
			case _:
				false;
		}
	}

	static function isActionMailerAttachmentsOwner(owner:String):Bool {
		return owner == "rails.action_mailer.Attachments"
			|| owner == "rails.action_mailer.Attachments.AttachmentsImpl"
			|| StringTools.endsWith(owner, ".Attachments_Impl_")
			|| StringTools.endsWith(owner, ".Attachments.AttachmentsImpl");
	}

	static function isActionMailerAttachmentValueOwner(owner:String):Bool {
		return owner == "rails.action_mailer.AttachmentValue" || StringTools.endsWith(owner, ".AttachmentValue_Impl_");
	}

	static function actionMailerParamKey(expr:TypedExpr):String {
		var literal = actionMailerStaticString(expr);
		if (literal != null) {
			return rubySymbolLiteral(RubyNaming.toMethodName(literal));
		}
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params) if (params.length == 1):
				var info = staticCallInfo(callee);
				var value = staticString(params[0]);
				if (info != null && info.name == "named" && isActionMailerParamOwner(info.owner) && value != null) {
					rubySymbolLiteral(RubyNaming.toMethodName(value));
				} else {
					printInlineExpr(expr);
				}
			case TField(target, access) if (isActionMailerGeneratedParamTokenAccess(target)):
				rubySymbolLiteral(RubyNaming.toMethodName(fieldAccessRawName(access)));
			case TField(_, FStatic(_, fieldRef)):
				var field = fieldRef.get();
				var fieldExpr = field.expr();
				fieldExpr == null ? rubySymbolLiteral(RubyNaming.toMethodName(field.name)) : actionMailerParamKey(fieldExpr);
			case _:
				printInlineExpr(expr);
		}
	}

	static function isActionMailerGeneratedParamTokenAccess(target:TypedExpr):Bool {
		return switch (unwrapTypedExpr(target).expr) {
			case TField(_, FStatic(_, fieldRef)): var field = fieldRef.get(); field.name == "p" && hasMeta(field.meta, ":rubyExternStub");
			case _:
				false;
		}
	}

	static function actionMailerStaticString(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)):
				value;
			case TBlock(exprs):
				var locals = new Map<Int, String>();
				for (entry in exprs) {
					switch (unwrapTypedExpr(entry).expr) {
						case TVar(v, init):
							if (init != null) {
								var value = actionMailerStaticString(init);
								if (value != null) {
									locals.set(v.id, value);
								}
							}
						case TBinop(OpAssign, {expr: TLocal(v)}, rhs):
							var value = actionMailerStaticString(rhs);
							if (value != null) {
								locals.set(v.id, value);
							}
						case _:
					}
				}
				if (exprs.length == 0) {
					null;
				} else {
					switch (unwrapTypedExpr(exprs[exprs.length - 1]).expr) {
						case TLocal(v): locals.get(v.id);
						case _: actionMailerStaticString(exprs[exprs.length - 1]);
					}
				}
			case _:
				null;
		}
	}

	static function isActionMailerParamOwner(owner:String):Bool {
		return owner == "rails.action_mailer.MailParam" || StringTools.endsWith(owner, ".MailParam_Impl_");
	}

	static function isActionMailerBaseType(type:haxe.macro.Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): var classType = classRef.get(); fullTypeName(classType.pack,
					classType.name) == "rails.action_mailer.Base" || classExtends(classType, "rails.action_mailer.Base");
			case _:
				false;
		}
	}

	static function isActionCableStreamOwner(owner:String):Bool {
		return owner == "rails.action_cable.Stream" || StringTools.endsWith(owner, ".Stream_Impl_");
	}

	static function isActionCableSubscriptionParamOwner(owner:String):Bool {
		return owner == "rails.action_cable.SubscriptionParam" || StringTools.endsWith(owner, ".SubscriptionParam_Impl_");
	}

	static function isActionCableConnectionIdentifierOwner(owner:String):Bool {
		return owner == "rails.action_cable.ConnectionIdentifier" || StringTools.endsWith(owner, ".ConnectionIdentifier_Impl_");
	}

	static function isActionCableConnectionParamOwner(owner:String):Bool {
		return owner == "rails.action_cable.ConnectionParam" || StringTools.endsWith(owner, ".ConnectionParam_Impl_");
	}

	static function isActionCableConnectionIdentifierType(type:haxe.macro.Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(ref, _):
				isActionCableConnectionIdentifierOwner(fullTypeName(ref.get().pack, ref.get().name));
			case _:
				false;
		}
	}

	static function compileTurboStreamsCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		if (info.name == "named"
			&& (info.owner == "rails.turbo.StreamTarget"
				|| StringTools.endsWith(info.owner, ".StreamTarget_Impl_")
				|| info.owner == "rails.turbo.StreamName"
				|| StringTools.endsWith(info.owner, ".StreamName_Impl_")
				|| info.owner == "rails.turbo.TurboRequestId"
				|| StringTools.endsWith(info.owner, ".TurboRequestId_Impl_"))
			&& params.length == 1) {
			return compileExpr(params[0]);
		}
		if (info.owner != "rails.turbo.TurboStreams") {
			return null;
		}
		return switch (info.name) {
			case "append" if (params.length == 3):
				compileTurboStreamRenderCall("append", params);
			case "prepend" if (params.length == 3):
				compileTurboStreamRenderCall("prepend", params);
			case "before" if (params.length == 3):
				compileTurboStreamRenderCall("before", params);
			case "after" if (params.length == 3):
				compileTurboStreamRenderCall("after", params);
			case "replace" if (params.length == 3):
				compileTurboStreamRenderCall("replace", params);
			case "update" if (params.length == 3):
				compileTurboStreamRenderCall("update", params);
			case "remove" if (params.length == 1):
				RubyRawExpr("turbo_stream.remove(" + printParam(params, 0) + ")");
			case "refresh" if (params.length <= 1):
				var args:Array<RubyCallArgument> = [];
				if (params.length == 1 && !isNullLiteral(params[0])) {
					var options = RailsCallArgumentPlan.classifyTurboRefreshOptions(params[0]);
					if (options == null) {
						Context.error("TurboStreams.refresh options must be a typed object literal.", params[0].pos);
					} else {
						for (option in options) {
							args.push(RubyKeywordArgument(option.rubyName, compileExpr(option.value)));
						}
					}
				}
				RubyCallableCall(RubyLocal("turbo_stream"), "refresh", args);
			case "broadcastAppendTo" | "broadcastAppendLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("append", info.name == "broadcastAppendLaterTo", params);
			case "broadcastPrependTo" | "broadcastPrependLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("prepend", info.name == "broadcastPrependLaterTo", params);
			case "broadcastBeforeTo" | "broadcastBeforeLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("before", info.name == "broadcastBeforeLaterTo", params);
			case "broadcastAfterTo" | "broadcastAfterLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("after", info.name == "broadcastAfterLaterTo", params);
			case "broadcastReplaceTo" | "broadcastReplaceLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("replace", info.name == "broadcastReplaceLaterTo", params);
			case "broadcastUpdateTo" | "broadcastUpdateLaterTo" if (params.length == 4):
				compileTurboStreamBroadcastCall("update", info.name == "broadcastUpdateLaterTo", params);
			case "broadcastRemoveTo" if (params.length == 2):
				RubyRawExpr("Turbo::StreamsChannel.broadcast_remove_to(" + printParam(params, 0) + ", target: " + printParam(params, 1) + ")");
			case "broadcastRefreshTo" | "broadcastRefreshLaterTo" if (params.length == 1 || params.length == 2):
				var args:Array<RubyCallArgument> = [RubyPositionalArgument(compileExpr(params[0]))];
				if (params.length == 2 && !isNullLiteral(params[1])) {
					var options = RailsCallArgumentPlan.classifyTurboRefreshOptions(params[1]);
					if (options == null) {
						Context.error("TurboStreams." + info.name + " options must be a typed object literal.", params[1].pos);
					} else {
						for (option in options) {
							args.push(RubyKeywordArgument(option.rubyName, compileExpr(option.value)));
						}
					}
				}
				var rubyName = info.name == "broadcastRefreshTo" ? "broadcast_refresh_to" : "broadcast_refresh_later_to";
				RubyCallableCall(RubyConstantPath("Turbo::StreamsChannel"), rubyName, args);
			case _:
				null;
		}
	}

	static function compileTurboStreamRenderCall(action:String, params:Array<TypedExpr>):RubyExpr {
		return RubyRawExpr("turbo_stream." + action + "(" + printParam(params, 0) + ", partial: " + turboStreamPartialPath(params[1]) + ", locals: "
			+ turboStreamLocals(params[2]) + ")");
	}

	static function compileTurboStreamBroadcastCall(action:String, delayed:Bool, params:Array<TypedExpr>):RubyExpr {
		return RubyRawExpr("Turbo::StreamsChannel.broadcast_" + action + (delayed ? "_later_to" : "_to") + "(" + printParam(params, 0) + ", target: "
			+ printParam(params, 1) + ", partial: " + turboStreamPartialPath(params[2]) + ", locals: " + turboStreamLocals(params[3]) + ")");
	}

	static function turboStreamPartialPath(template:TypedExpr):String {
		var path = extractTypedTemplatePath(template);
		if (path == null) {
			Context.error("TurboStreams template arguments expect Template.of(ViewClass), Template.existing(\"path\"), Template.named(\"path\"), or Template.external(\"path\").",
				template.pos);
			return "\"\"";
		}
		return quoteRubyStringForCode(path);
	}

	static function turboStreamLocals(locals:TypedExpr):String {
		var hash = printRailsLocalsHash(locals);
		return hash == null ? printInlineExpr(locals) : hash;
	}

	static function compileActiveSupportNotificationsCall(info:{owner:String, name:String}, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch [info.owner, info.name] {
			case ["rails.active_support.Notifications", "instrument"] if (params.length == 3 && isFunctionExpr(params[2])):
				RubyRawExpr("ActiveSupport::Notifications.instrument(" + printParam(params, 0) + ", " + activeSupportNotificationPayload(params[1]) + ") "
					+ renderRubyBlock(params[2]));
			case ["rails.active_support.Notifications", "subscribe"] if (params.length == 2 && isFunctionExpr(params[1])):
				RubyRawExpr("ActiveSupport::Notifications.subscribe(" + printParam(params, 0) + ") " + renderRubyBlock(params[1]));
			case ["rails.active_support.Notifications", "monotonicSubscribe"] if (params.length == 2 && isFunctionExpr(params[1])):
				RubyRawExpr("ActiveSupport::Notifications.monotonic_subscribe(" + printParam(params, 0) + ") " + renderRubyBlock(params[1]));
			case ["rails.active_support.Notifications", "unsubscribe"] if (params.length == 1):
				RubyRawExpr("ActiveSupport::Notifications.unsubscribe(" + printParam(params, 0) + ")");
			case ["rails.active_support.EventName", "named"] if (params.length == 1):
				compileExpr(params[0]);
			case _:
				null;
		}
	}

	static function compileActiveSupportNotificationPayloadField(expr:TypedExpr):Null<RubyExpr> {
		return switch (expr.expr) {
			case TField(target, access):
				var receiver = activeSupportNotificationPayloadReceiver(target);
				receiver == null ? null : RubyRawExpr(receiver + "[" + rubySymbolLiteral(RubyNaming.toMethodName(fieldAccessRawName(access))) + "]");
			case _:
				null;
		}
	}

	static function activeSupportNotificationPayloadReceiver(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TField(eventExpr, access) if (fieldAccessRawName(access) == "payload" && isActiveSupportNotificationEventExpr(eventExpr)):
				printInlineExpr(eventExpr) + ".payload";
			case _:
				null;
		}
	}

	static function isActiveSupportNotificationEventExpr(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TInst(classRef, _):
				var classType = classRef.get();
				fullTypeName(classType.pack, classType.name) == "rails.active_support.NotificationEvent";
			case _:
				false;
		}
	}

	static function activeSupportNotificationPayload(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				"{" + [
					for (field in fields)
						RubyNaming.toMethodName(field.name) + ": " + printInlineExpr(field.expr)
				].join(", ") + "}";
			case _:
				printInlineExpr(expr);
		}
	}

	static function actionCableParamKey(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)):
				quoteRubyStringForCode(RubyNaming.toMethodName(value));
			case TCall(callee, params) if (params.length == 1):
				var info = staticCallInfo(callee);
				var value = staticString(params[0]);
				if (info != null && info.name == "named" && isActionCableSubscriptionParamOwner(info.owner) && value != null) {
					quoteRubyStringForCode(RubyNaming.toMethodName(value));
				} else {
					printInlineExpr(expr);
				}
			case _:
				printInlineExpr(expr);
		}
	}

	static function actionCableConnectionParamKey(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)):
				quoteRubyStringForCode(RubyNaming.toMethodName(value));
			case TCall(callee, params) if (params.length == 1):
				var info = staticCallInfo(callee);
				var value = staticString(params[0]);
				if (info != null && info.name == "named" && isActionCableConnectionParamOwner(info.owner) && value != null) {
					quoteRubyStringForCode(RubyNaming.toMethodName(value));
				} else {
					printInlineExpr(expr);
				}
			case TField(_, FStatic(_, fieldRef)):
				var field = fieldRef.get();
				var fieldExpr = field.expr();
				fieldExpr == null ? RubyNaming.toMethodName(field.name) : actionCableConnectionParamKey(fieldExpr);
			case _:
				printInlineExpr(expr);
		}
	}

	static function actionCableConnectionIdentifierName(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)):
				RubyNaming.toMethodName(value);
			case TCall(callee, params) if (params.length == 1):
				var info = staticCallInfo(callee);
				var value = staticString(params[0]);
				if (info != null && info.name == "named" && isActionCableConnectionIdentifierOwner(info.owner) && value != null) {
					RubyNaming.toMethodName(value);
				} else {
					printInlineExpr(expr);
				}
			case TField(_, FStatic(_, fieldRef)):
				var field = fieldRef.get();
				var fieldExpr = field.expr();
				fieldExpr == null ? RubyNaming.toMethodName(field.name) : actionCableConnectionIdentifierName(fieldExpr);
			case _:
				printInlineExpr(expr);
		}
	}

	static function typedExprRailsAttachmentName(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, access):
				fieldAccessRailsAttachmentName(access);
			case _:
				null;
		}
	}

	static function compileActionControllerStoreCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (isActionControllerFlashStore(target)):
				switch (fieldAccessRawName(access)) {
					case "notice" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + "[:notice] = " + printInlineExpr(params[0]));
					case "alert" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + "[:alert] = " + printInlineExpr(params[0]));
					case "noticeNow" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + ".now[:notice] = " + printInlineExpr(params[0]));
					case "alertNow" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + ".now[:alert] = " + printInlineExpr(params[0]));
					case _:
						null;
				}
			case TField(target, access) if (isActionControllerKeyValueStore(target)):
				switch (fieldAccessRawName(access)) {
					case "get" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + "[" + railsStoreKey(params[0]) + "]");
					case "set" if (params.length == 2):
						RubyRawExpr(printActionControllerStoreTarget(target) + "[" + railsStoreKey(params[0]) + "] = " + printInlineExpr(params[1]));
					case "delete" if (params.length == 1):
						RubyRawExpr(printActionControllerStoreTarget(target) + ".delete(" + railsStoreKey(params[0]) + ")");
					case _:
						null;
				}
			case _:
				null;
		}
	}

	static function isActionControllerKeyValueStore(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TInst(classRef, _): var classType = classRef.get(); classType.pack.join(".") == "rails.action_controller" && (classType.name == "KeyValueStore"
					|| classType.name == "FlashStore");
			case _:
				false;
		}
	}

	static function isActionControllerFlashStore(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TInst(classRef, _): var classType = classRef.get(); classType.pack.join(".") == "rails.action_controller" && classType.name == "FlashStore";
			case _:
				false;
		}
	}

	static function printActionControllerStoreTarget(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(fn, []) if (isActionControllerFlashStore(expr)):
				switch (unwrapTypedExpr(fn).expr) {
					case TField(receiver, access):
						var name = fieldAccessRawName(access);
						if (name == "get_flash" || name == "flash") {
							printInlineExpr(receiver) + ".flash()";
						} else {
							printInlineExpr(expr);
						}
					case _:
						printInlineExpr(expr);
				}
			case TField(receiver, access) if (isActionControllerFlashStore(expr)):
				var name = fieldAccessRawName(access);
				if (name == "get_flash" || name == "flash") {
					printInlineExpr(receiver) + ".flash()";
				} else {
					printInlineExpr(expr);
				}
			case _:
				printInlineExpr(expr);
		}
	}

	static function compileActionControllerParamsCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (isActionControllerParams(target)):
				switch (fieldAccessRawName(access)) {
					case "get" if (params.length == 1):
						RubyRawExpr(printInlineExpr(target) + "[" + railsStoreKey(params[0]) + "]");
					case _:
						null;
				}
			case _:
				null;
		}
	}

	static function compileActionControllerParamsRuntimeCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var info = staticCallInfo(callee);
		if (info == null || info.owner != "rails.action_controller.ParamsRuntime" || info.name != "mergeField" || params.length != 3) {
			return null;
		}
		var field = activeRecordFieldName(params[1]);
		if (field == null) {
			Context.error("ParamsRuntime.mergeField expects a generated RailsHx model field ref.", params[1].pos);
			return RubyRawExpr("nil");
		}
		return RubyRawExpr(printInlineExpr(params[0]) + ".merge(" + RubyNaming.toMethodName(field) + ": " + printInlineExpr(params[2]) + ")");
	}

	static function isActionControllerParams(expr:TypedExpr):Bool {
		return switch (expr.t) {
			case TInst(classRef, _): var classType = classRef.get(); classType.pack.join(".") == "rails.action_controller" && classType.name == "Params";
			case _:
				false;
		}
	}

	static function railsStoreKey(expr:TypedExpr):String {
		return switch (expr.expr) {
			case TConst(TString(value)):
				rubySymbolLiteral(RubyNaming.toLocalName(value));
			case _:
				printInlineExpr(expr);
		}
	}

	static function compileActionControllerResponseCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		return switch (callee.expr) {
			case TField(target, access) if (fieldAccessRawName(access) == "head" && params.length == 1):
				var status = railsStatusArg(params[0]);
				status == null ? null : RubyCall(compileExpr(target), "head", [RubyRawExpr(status)]);
			case _:
				null;
		}
	}

	static function railsStatusArg(expr:TypedExpr):Null<String> {
		return switch (RailsCallArgumentPlan.classifyStatus(expr)) {
			case RailsStatusSymbol(name): rubySymbolLiteral(name);
			case RailsStatusExpression(value): printInlineExpr(value);
			case null: null;
		}
	}

	static function compileRailsStatusArg(expr:TypedExpr):Null<RubyExpr> {
		return switch (RailsCallArgumentPlan.classifyStatus(expr)) {
			case RailsStatusSymbol(name): RubySymbol(name);
			case RailsStatusExpression(value): compileExpr(value);
			case null: null;
		}
	}

	static function activeRecordCriteriaArg(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordCriteriaArg(inner);
			case TObjectDecl(fields):
				[for (field in fields) activeRecordCriteriaField(field.name, field.expr)].join(", ");
			case _:
				null;
		}
	}

	static function activeRecordCriteriaField(name:String, expr:TypedExpr):String {
		return RubyNaming.toMethodName(name) + ": " + activeRecordCriteriaValue(expr);
	}

	static function activeRecordFieldCriteriaArg(fieldExpr:TypedExpr, valueExpr:TypedExpr):Null<String> {
		var fieldName = activeRecordFieldName(fieldExpr);
		return fieldName == null ? null : RubyNaming.toMethodName(fieldName) + ": " + printInlineExpr(valueExpr);
	}

	static function activeRecordFieldRangeCriteriaArg(fieldExpr:TypedExpr, minExpr:TypedExpr, maxExpr:TypedExpr):Null<String> {
		var fieldName = activeRecordFieldName(fieldExpr);
		return fieldName == null ? null : RubyNaming.toMethodName(fieldName)
			+ ": "
			+ printInlineExpr(minExpr)
			+ ".."
			+ printInlineExpr(maxExpr);
	}

	static function activeRecordComparisonPredicateArg(fieldExpr:TypedExpr, op:Null<String>, valueExpr:TypedExpr):Null<String> {
		var field = activeRecordArelField(fieldExpr);
		return field == null ? null : activeRecordExpressionPredicateArg(field, op, valueExpr);
	}

	static function activeRecordFieldNilCriteriaArg(fieldExpr:TypedExpr):Null<String> {
		var fieldName = activeRecordFieldName(fieldExpr);
		return fieldName == null ? null : RubyNaming.toMethodName(fieldName) + ": nil";
	}

	static function isActiveRecordComparisonPredicate(name:String):Bool {
		return ["whereGt", "whereGte", "whereLt", "whereLte"].indexOf(name) >= 0;
	}

	static function isActiveRecordNegatedComparisonPredicate(name:String):Bool {
		return ["whereNotGt", "whereNotGte", "whereNotLt", "whereNotLte"].indexOf(name) >= 0;
	}

	static function activeRecordComparisonOp(name:String):Null<String> {
		return switch (name) {
			case "whereGt" | "whereNotGt": "gt";
			case "whereGte" | "whereNotGte": "gteq";
			case "whereLt" | "whereNotLt": "lt";
			case "whereLte" | "whereNotLte": "lteq";
			case _: null;
		}
	}

	static function activeRecordCriteriaValue(expr:TypedExpr):String {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordCriteriaValue(inner);
			case TObjectDecl(fields):
				"{" + [for (field in fields) activeRecordCriteriaField(field.name, field.expr)].join(", ") + "}";
			case _:
				printInlineExpr(expr);
		}
	}

	static function activeRecordOrderArg(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordOrderArg(inner);
			case TCall(callee, [exprArg]) if (isActiveRecordExprOrderCall(callee)):
				activeRecordOrderArgForExpressionOrField(exprArg, staticCallInfo(callee).name);
			case TCall({expr: TField(fieldExpr, access)}, []) if (isOrderDirection(fieldAccessRawName(access))):
				activeRecordOrderArgForExpressionOrField(fieldExpr, fieldAccessRawName(access));
			case TCall({expr: TField(_, access)}, [fieldExpr]) if (isOrderDirection(fieldAccessRawName(access))):
				activeRecordOrderArgForField(fieldExpr, fieldAccessRawName(access));
			case TCall({expr: TField(_, access)}, [fieldExpr, directionExpr]) if (fieldAccessRawName(access) == "named"): var fieldName = activeRecordFieldName(fieldExpr); var direction = activeRecordDirectionName(directionExpr); fieldName == null || direction == null ? null : RubyNaming.toMethodName(fieldName) + ": :" + direction;
			case TCall({expr: TField(_, access)}, [ordersExpr]) if (fieldAccessRawName(access) == "many"):
				activeRecordOrderManyArg(ordersExpr);
			case _:
				null;
		}
	}

	static function activeRecordOrderManyArg(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("Order.many expects at least one typed order.", expr.pos);
				}
				var out:Array<String> = [];
				for (value in values) {
					var orderArg = activeRecordOrderArg(value);
					if (orderArg == null) {
						Context.error("Order.many expects an array literal of typed field order expressions.", value.pos);
					}
					out.push(orderArg);
				}
				out.join(", ");
			case _:
				Context.error("Order.many expects a static array literal so RailsHx can emit Rails-native order arguments.", expr.pos);
				null;
		}
	}

	static function activeRecordOrderArgForField(fieldExpr:TypedExpr, direction:String):Null<String> {
		var fieldName = activeRecordFieldName(fieldExpr);
		return fieldName == null ? null : RubyNaming.toMethodName(fieldName) + ": :" + direction;
	}

	static function activeRecordOrderArgForExpressionOrField(expr:TypedExpr, direction:String):Null<String> {
		var expression = activeRecordExpressionArg(expr);
		return expression == null ? activeRecordOrderArgForField(expr, direction) : expression + "." + direction;
	}

	static function activeRecordSqlArg(expr:TypedExpr):String {
		return printInlineExpr(expr);
	}

	static function activeRecordPredicateArg(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordPredicateArg(inner);
			case TCall(callee, [expressionExpr, valueExpr]) if (isActiveRecordExprPredicateCall(callee)):
				var op = activeRecordExpressionPredicateOp(staticCallInfo(callee).name);
				var expression = activeRecordExpressionArg(expressionExpr);
				expression == null ? null : activeRecordExpressionPredicateArg(expression, op, valueExpr);
			case TCall({expr: TField(expressionExpr, access)}, [valueExpr]):
				var op = activeRecordExpressionPredicateOp(fieldAccessRawName(access));
				var expression = activeRecordExpressionArg(expressionExpr);
				expression == null ? null : activeRecordExpressionPredicateArg(expression, op, valueExpr);
			case _:
				null;
		}
	}

	static function activeRecordExpressionPredicateArg(expression:String, op:Null<String>, valueExpr:TypedExpr):Null<String> {
		// Keep RailsHx's two authoring surfaces on one backend:
		// `whereGt(Todo.f.id, 1)` and
		// `whereExpr(Expr.field(Todo.f.id).gt(1))` both lower through this
		// Arel predicate printer. That makes future typed predicate builders
		// additive instead of creating parallel SQL-lowering paths.
		return op == null ? null : expression + "." + op + "(" + printInlineExpr(valueExpr) + ")";
	}

	static function activeRecordExpressionPredicateOp(name:String):Null<String> {
		return switch (name) {
			case "eq": "eq";
			case "gt": "gt";
			case "gte": "gteq";
			case "lt": "lt";
			case "lte": "lteq";
			case _: null;
		}
	}

	static function activeRecordExpressionArg(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordExpressionArg(inner);
			case TBlock(values) if (values.length > 0):
				activeRecordExpressionArg(values[values.length - 1]);
			case TField(_, _):
				activeRecordArelField(expr);
			case TCall({expr: TField(fieldExpr, access)}, []) if (fieldAccessRawName(access) == "lower"):
				var field = activeRecordArelField(fieldExpr);
				field == null ? null : field + ".lower";
			case TCall({expr: TField(fieldExpr, access)}, []) if (activeRecordAggregateMethod(fieldAccessRawName(access)) != null): var field = activeRecordArelField(fieldExpr); var method = activeRecordAggregateMethod(fieldAccessRawName(access)); field == null || method == null ? null : field + "." + method;
			case TCall(callee, [fieldExpr]) if (isActiveRecordExprFieldCall(callee)):
				activeRecordArelField(fieldExpr);
			case TCall(callee, [fieldExpr]) if (isActiveRecordExprLowerCall(callee)):
				var field = activeRecordArelField(fieldExpr);
				field == null ? null : field + ".lower";
			case TCall(callee, [fieldExpr]) if (isActiveRecordAggregateCall(callee)): var field = activeRecordArelField(fieldExpr); var method = activeRecordAggregateMethod(staticCallInfo(callee)
					.name); field == null || method == null ? null : field + "." + method;
			case _:
				null;
		}
	}

	static function activeRecordProjectionArg(expr:TypedExpr):Null<String> {
		var fieldName = activeRecordFieldName(expr);
		if (fieldName != null) {
			return ":" + RubyNaming.toMethodName(fieldName);
		}
		return activeRecordExpressionArg(expr);
	}

	static function activeRecordArelField(fieldExpr:TypedExpr):Null<String> {
		var fieldName = activeRecordFieldName(fieldExpr);
		var model = activeRecordFieldModelRubyPath(fieldExpr);
		return fieldName == null || model == null ? null : model + ".arel_table[:" + RubyNaming.toMethodName(fieldName) + "]";
	}

	static function isActiveRecordExprFieldCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		return info != null && info.name == "field" && (isActiveRecordExprOwner(info.owner) || isActiveRecordFieldToolsOwner(info.owner));
	}

	static function isActiveRecordExprLowerCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		return info != null
			&& info.name == "lower"
			&& (isActiveRecordExprOwner(info.owner) || isActiveRecordOrderOwner(info.owner) || isActiveRecordFieldToolsOwner(info.owner));
	}

	static function isActiveRecordExprOrderCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		return info != null && isOrderDirection(info.name) && isActiveRecordExprOwner(info.owner);
	}

	static function isActiveRecordExprPredicateCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		return info != null
			&& activeRecordExpressionPredicateOp(info.name) != null
			&& (isActiveRecordExprOwner(info.owner) || isActiveRecordFieldToolsOwner(info.owner));
	}

	static function isActiveRecordAggregateCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		return info != null
			&& activeRecordAggregateMethod(info.name) != null
			&& (info.owner == "rails.active_record.Aggregate" || isActiveRecordFieldToolsOwner(info.owner));
	}

	static function activeRecordAggregateMethod(name:String):Null<String> {
		return switch (name) {
			case "count" | "sum" | "average" | "minimum" | "maximum":
				name;
			case _:
				null;
		}
	}

	static function isActiveRecordExprOwner(owner:String):Bool {
		return owner == "rails.active_record.Expr" || StringTools.endsWith(owner, ".Expr_Impl_");
	}

	static function isActiveRecordOrderOwner(owner:String):Bool {
		return owner == "rails.active_record.Order" || StringTools.endsWith(owner, ".Order_Impl_");
	}

	static function isActiveRecordFieldToolsOwner(owner:String):Bool {
		return owner == "rails.active_record.FieldTools";
	}

	static function isActiveRecordSqlOwner(owner:String):Bool {
		return owner == "rails.active_record.Sql" || StringTools.endsWith(owner, ".Sql_Impl_");
	}

	static function isActiveRecordSqlUnsafeCall(name:String):Bool {
		return switch (name) {
			case "unsafeWhere" | "unsafe_where" | "unsafeOrder" | "unsafe_order":
				true;
			case _:
				false;
		}
	}

	static function activeRecordAssociationArg(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordAssociationArg(inner);
			case TCall(callee, [parent, child]) if (isActiveRecordAssociationNestedCall(callee)): var parentName = activeRecordAssociationKey(parent); var childArg = activeRecordAssociationArg(child); parentName == null || childArg == null ? null : "{" + parentName + ": " + childArg + "}";
			case TField(_, access):
				var value = fieldAccessRailsAssociationName(access);
				if (value == null) {
					value = fieldAccessRawName(access);
				}
				":" + RubyNaming.toMethodName(value);
			case TConst(TString(value)):
				":" + RubyNaming.toMethodName(value);
			case _:
				null;
		}
	}

	static function activeRecordAssociationKey(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordAssociationKey(inner);
			case TField(_, access):
				var value = fieldAccessRailsAssociationName(access);
				if (value == null) {
					value = fieldAccessRawName(access);
				}
				RubyNaming.toMethodName(value);
			case TConst(TString(value)):
				RubyNaming.toMethodName(value);
			case _:
				null;
		}
	}

	static function isActiveRecordAssociationNestedCall(callee:TypedExpr):Bool {
		var info = staticCallInfo(callee);
		if (info != null && info.owner == "rails.active_record.Association" && info.name == "nested") {
			return true;
		}
		return switch (callee.expr) {
			case TField(_, access):
				fieldAccessRawName(access) == "nested";
			case _:
				false;
		}
	}

	static function isActiveRecordAssociationRelationMethod(name:String):Bool {
		return switch (name) {
			case "includes" | "preload" | "joins" | "eagerLoad" | "eager_load":
				true;
			case _:
				false;
		}
	}

	static function activeRecordAssociationRelationMethodName(name:String):String {
		return switch (name) {
			case "eagerLoad": "eager_load";
			case _: name;
		}
	}

	static function activeRecordLockArg(expr:TypedExpr):RubyExpr {
		var value = staticString(expr);
		return value == null ? compileExpr(expr) : RubyString(value);
	}

	static function activeRecordTransactionOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				[for (field in fields) activeRecordTransactionOption(field.name, field.expr)];
			case _:
				[printInlineExpr(expr)];
		}
	}

	static function activeRecordTransactionOption(name:String, expr:TypedExpr):String {
		return switch (name) {
			case "requiresNew":
				"requires_new: " + printInlineExpr(expr);
			case "joinable":
				"joinable: " + printInlineExpr(expr);
			case "isolation":
				"isolation: " + activeRecordIsolationArg(expr);
			case _:
				RubyNaming.toMethodName(name) + ": " + printInlineExpr(expr);
		}
	}

	static function activeRecordIsolationArg(expr:TypedExpr):String {
		var value = staticString(expr);
		return value == null ? printInlineExpr(expr) : ":" + RubyNaming.toMethodName(value);
	}

	static function activeRecordFieldName(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordFieldName(inner);
			case TField(_, access):
				var value = fieldAccessRailsFieldName(access);
				if (value == null) {
					var raw = fieldAccessRawName(access);
					value = StringTools.endsWith(raw, "Field") ? raw.substr(0, raw.length - "Field".length) : null;
				}
				value;
			case TConst(TString(value)):
				value;
			case _:
				null;
		}
	}

	static function activeRecordFieldModelRubyPath(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordFieldModelRubyPath(inner);
			case _:
				activeRecordFieldModelRubyPathFromType(expr.t);
		}
	}

	static function activeRecordFieldModelRubyPathFromType(type:haxe.macro.Type):Null<String> {
		// Field refs are Haxe abstracts whose first type parameter is the owning
		// model. Reading that parameter lets relation calls such as
		// `assigned.whereGt(Todo.f.id, 1)` still lower to the correct
		// `Models::Todo.arel_table[...]` expression without a stringly model name.
		return switch (TypeTools.follow(type)) {
			case TAbstract(ref, params):
				var abstractType = ref.get();
				var name = fullTypeName(abstractType.pack, abstractType.name);
				if ((name == "rails.active_record.Field" || name == "rails.active_record.NullableField") && params.length > 0) {
					activeRecordModelRubyPathFromType(params[0]);
				} else {
					null;
				}
			case _:
				null;
		}
	}

	static function activeRecordModelRubyPathFromType(type:haxe.macro.Type):Null<String> {
		return switch (TypeTools.follow(type)) {
			case TInst(ref, _):
				var classType = ref.get();
				rubyNativeName(classType.meta) ?? rubyClassConstantPath(classType);
			case _:
				null;
		}
	}

	static function activeRecordDirectionName(expr:TypedExpr):Null<String> {
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				activeRecordDirectionName(inner);
			case TConst(TString("asc")):
				"asc";
			case TConst(TString("desc")):
				"desc";
			case _:
				null;
		}
	}

	static function isOrderDirection(name:String):Bool {
		return name == "asc" || name == "desc";
	}

	static function compileTypeCheckParam(params:Array<TypedExpr>, index:Int):RubyExpr {
		if (index >= params.length) {
			return RubyNil;
		}
		return switch (params[index].expr) {
			case TTypeExpr(moduleType):
				RubyReferenceLowering.resolvedOwner(moduleTypeName(moduleType));
			case _:
				compileExpr(params[index]);
		}
	}

	static function compileRubyInteropCall(target:TypedExpr, access:haxe.macro.Type.FieldAccess, params:Array<TypedExpr>):RubyExpr {
		var declared = fieldAccessClassField(access);
		if (declared != null && RubyCallableShape.hasRubyCallableShape(declared)) {
			// Keep the exact field selected by Haxe overload resolution. Generated
			// overload families may share metadata while only one typed branch owns
			// kwargs; replacing this field with a hierarchy lookup loses that choice.
			var contract = RubyCallableShape.resolve(declared, declared.pos, [for (param in params) param.t]);
			return compileRubyReceiverCall(target, RubyMemberNames.forAccess(access) ?? RubyCallableShape.rubyMethodName(declared, declared.pos), params,
				contract);
		}
		var effective = RubyCallableHierarchy.resolveAccess(access, target.pos, [for (param in params) param.t]);
		if (effective == null) {
			Context.error("Ruby callable metadata requires a statically resolved method declaration.", target.pos);
			return RubyNil;
		}
		return compileRubyReceiverCall(target, effective.rubyName, params, effective.contract);
	}

	/** Lowers `super.method(...)`: Ruby `super(...)` for the running method, RubySuperCallLowering for any other. **/
	static function compileRubySuperMethodCall(access:haxe.macro.Type.FieldAccess, params:Array<TypedExpr>, pos:haxe.macro.Expr.Position):RubyExpr {
		var effective = RubyCallableHierarchy.resolveAccess(access, pos, [for (param in params) param.t]);
		var call = effective != null
			&& hasStructuredRubyCallableShape(effective.contract) ? compileRubyCallableCall(null, "super", params,
				effective.contract) : RubyCall(null, "super", [for (param in params) compileExpr(param)]);
		return switch (access) {
			case FInstance(classRef, _, _) if (fieldAccessRawName(access) != activeRubyMethodName):
				var rubyName = RubyMemberNames.forAccess(access) ?? (effective == null ? fieldAccessName(access) : effective.rubyName);
				RubySuperCallLowering.crossMethod(RubyReferenceLowering.resolvedOwner(moduleTypeName(TClassDecl(classRef))), rubyName, call);
			case _:
				call;
		}
	}

	static function compileRubyPatchCall(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var info = rubyPatchCallInfo(callee);
		if (info == null) {
			return null;
		}
		if (params.length == 0) {
			Context.error("@:rubyPatch method " + info.className + "." + info.field.name + " requires the receiver as its first argument.", callee.pos);
			return RubyNil;
		}
		var receiver = params[0];
		var remaining = params.slice(1);
		var contract = RubyCallableShape.resolve(info.field, info.field.pos);
		return compileRubyReceiverCall(receiver, rubyFieldName(info.field.name, info.field.meta), remaining, contract);
	}

	static function rubyPatchCallInfo(callee:TypedExpr):Null<{className:String, field:ClassField}> {
		return switch (callee.expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var classType = classRef.get();
				if (!hasMeta(classType.meta, ":rubyPatch")) {
					null;
				} else {
					{className: fullTypeName(classType.pack, classType.name), field: fieldRef.get()};
				}
			case _:
				null;
		}
	}

	static function compileRubyReceiverCall(target:TypedExpr, method:String, params:Array<TypedExpr>, contract:RubyCallableContract):RubyExpr {
		return compileRubyCallableCall(compileExpr(target), method, params, contract);
	}

	/** Builds the structured keyword/block/rest portion shared by methods and constructors. **/
	static function compileRubyCallableCall(receiver:Null<RubyExpr>, method:String, params:Array<TypedExpr>, contract:RubyCallableContract):RubyExpr {
		var remaining = params.copy();
		var block:Null<TypedExpr> = null;
		var blockValue:Null<TypedExpr> = null;
		if (contract.hasBlockArg && remaining.length > 0) {
			var candidate = remaining[remaining.length - 1];
			if (isFunctionExpr(candidate) && !RubyBlockSemantics.inlineFunctionNeedsLambda(candidate)) {
				remaining.pop();
				block = candidate;
			} else if (isFunctionValue(candidate)) {
				remaining.pop();
				// Stored Haxe functions are already Ruby lambdas. Inline callbacks with
				// non-tail Haxe returns deliberately join that strict-lambda path because
				// Ruby `return` inside a normal block would escape the enclosing method.
				// Forward either value with native `&proc` syntax so @:rubyBlockArg supports any callback
				// arity without inventing a one-argument wrapper block. The type check is
				// essential: an omitted optional block leaves the preceding positional or
				// keyword-carrier argument last, and that value must not be consumed.
				blockValue = candidate;
			} else if (isNullLiteral(candidate)) {
				// Ruby represents an absent optional block by omitting `&block` entirely.
				remaining.pop();
			}
		}
		var keywordSource:Null<TypedExpr> = null;
		if (contract.hasKwargs && remaining.length > 0) {
			keywordSource = remaining.pop();
		}
		var args:Array<RubyCallArgument> = [];
		if (contract.hasRest) {
			if (remaining.length <= contract.restIndex) {
				Context.error("Ruby rest call is missing the final typed haxe.Rest carrier.",
					params.length == 0 ? Context.currentPos() : params[params.length - 1].pos);
			} else {
				for (index in 0...contract.restIndex) {
					args.push(RubyPositionalArgument(compileExpr(unwrapRubyCarrier(remaining[index]))));
				}
				var restParams = remaining.slice(contract.restIndex);
				if (restParams.length == 1 && RubyCallableShape.isRestType(restParams[0].t)) {
					var restSource = unwrapRubyRestCarrier(restParams[0]);
					// Haxe's Cross target packages written rest values into Rest.of([...]).
					// Flatten that compiler-only literal back to ordinary Ruby arguments;
					// keep a real `*value` only for a stored/effectful spread expression.
					// Both forms preserve left-to-right evaluation and avoid visible Rest
					// scaffolding in generated code.
					switch (restSource.expr) {
						case TArrayDecl(values):
							for (value in values) {
								args.push(RubyPositionalArgument(compileExpr(value)));
							}
						case _:
							args.push(RubySplatArgument(compileExpr(restSource)));
					}
				} else {
					// Haxe targets that preserve native rest arguments may expose the
					// individual values instead of the Cross-target Rest.of carrier.
					for (param in restParams) {
						args.push(RubyPositionalArgument(compileExpr(param)));
					}
				}
			}
		} else {
			for (param in remaining) {
				args.push(RubyPositionalArgument(compileExpr(unwrapRubyCarrier(param))));
			}
		}
		if (keywordSource != null) {
			args = args.concat(compileRubyKeywordArgs(keywordSource, contract.keywordFields));
		}
		if (blockValue != null) {
			// Keep both stored callbacks and strict inline lambdas as structured
			// expressions; the call-argument node alone owns Ruby's `&` marker.
			args.push(RubyBlockPassArgument(compileExpr(blockValue)));
		}
		return RubyCallableCall(receiver, method, args, block == null ? null : compileRubyBlockNode(block));
	}

	/**
		Adapts a captured Haxe method value back into its native Ruby call ABI.

		A direct Haxe call already knows that its final positional values represent a
		keyword carrier and/or block. Once the method is stored as a plain Haxe
		function, calls use `Proc#call` and those values are positional again. The
		lambda below is therefore required only at capture: it preserves optional
		positional omission with `*haxe_args`, removes the typed carriers by their
		validated indices, then invokes the original method with Ruby keywords/`&`.
	**/
	static function compileRubyMethodValueAdapter(receiver:RubyExpr, contract:RubyCallableContract, rubyName:String, captureTarget:Null<TypedExpr>):RubyExpr {
		var haxeArgsName = allocateSyntheticLocalName("haxe_args");
		var haxeArgs = RubyLocal(haxeArgsName);
		var body:Array<RubyStatement> = [
			RubyComment("Adapt this Haxe function value's positional carriers to Ruby keywords and block syntax.")
		];
		var blockValue:Null<RubyExpr> = null;
		if (contract.hasBlockArg) {
			var blockName = allocateSyntheticLocalName("callable_block");
			var pop = RubyCall(haxeArgs, "pop", []);
			var value = contract.blockOptional ? RubyConditional(RubyBinary(">", RubyCall(haxeArgs, "length", []), RubyInt(Std.string(contract.blockIndex))),
				pop, RubyNil) : pop;
			body.push(RubyAssign(RubyLocal(blockName), value));
			blockValue = RubyLocal(blockName);
		}
		var keywordValue:Null<RubyExpr> = null;
		if (contract.hasKwargs) {
			var keywordName = allocateSyntheticLocalName("keyword_options");
			body.push(RubyAssign(RubyLocal(keywordName), RubyCall(haxeArgs, "delete_at", [RubyInt(Std.string(contract.kwargsIndex))])));
			keywordValue = RubyLocal(keywordName);
		}
		var positionalCount = contract.hasKwargs ? contract.kwargsIndex : contract.hasBlockArg ? contract.blockIndex : 0;
		var callArgs:Array<RubyCallArgument> = positionalCount == 0 ? [] : [RubySplatArgument(haxeArgs)];
		if (keywordValue != null) {
			callArgs = callArgs.concat(compileRubyKeywordArgsFromValue(keywordValue, contract.keywordFields));
		}
		if (blockValue != null) {
			callArgs.push(RubyBlockPassArgument(blockValue));
		}
		body.push(RubyExprStatement(RubyCallableCall(receiver, rubyName, callArgs)));
		var adapter = RubyCallableLambda([RubyRestParameter(haxeArgsName)], body);
		if (captureTarget == null || isStableMethodValueReceiver(captureTarget)) {
			return adapter;
		}
		var receiverName = allocateSyntheticLocalName("callable_receiver");
		var capturedReceiver = RubyLocal(receiverName);
		// Rebuild the adapter with the captured receiver. Ruby locals are lexical,
		// so later calls reuse the one value evaluated at method-value creation.
		body[body.length - 1] = RubyExprStatement(RubyCallableCall(capturedReceiver, rubyName, callArgs));
		return RubyBegin([
			RubyComment("Evaluate the method-value receiver once at capture, matching Haxe expression semantics."),
			RubyAssign(capturedReceiver, receiver),
			RubyExprStatement(RubyCallableLambda([RubyRestParameter(haxeArgsName)], body))
		]);
	}

	static function compileRubyInstanceMethodValue(target:TypedExpr, access:haxe.macro.Type.FieldAccess, functionType:haxe.macro.Type,
			pos:haxe.macro.Expr.Position):RubyExpr {
		var effective = RubyCallableHierarchy.resolveAccess(access, pos, functionArgumentTypes(functionType));
		if (effective == null || !methodValueNeedsCallableAdapter(effective.contract)) {
			var rubyName = effective == null ? methodFieldValueName(access) : effective.rubyName;
			return RubyCall(compileExpr(target), "method", [RubySymbol(rubyName)]);
		}
		var receiver = compileExpr(target);
		return compileRubyMethodValueAdapter(receiver, effective.contract, effective.rubyName, target);
	}

	static function functionArgumentTypes(type:haxe.macro.Type):Null<Array<haxe.macro.Type>> {
		return switch (TypeTools.follow(type)) {
			case TFun(args, _): [for (arg in args) arg.t];
			case _: null;
		}
	}

	static function compileRubyKeywordArgsFromValue(source:RubyExpr, fields:Array<RubyKeywordFieldContract>):Array<RubyCallArgument> {
		var args:Array<RubyCallArgument> = [
			for (field in fields)
				if (!field.optional) RubyKeywordArgument(field.rubyName, RubyIndex(source, RubyString(field.haxeName)))
		];
		for (field in fields) {
			if (!field.optional) {
				continue;
			}
			var value = RubyIndex(source, RubyString(field.haxeName));
			args.push(RubyKeywordSplatArgument(RubyConditional(RubyCall(source, "key?", [RubyString(field.haxeName)]),
				RubySymbolHash([{key: field.rubyName, value: value}]), RubySymbolHash([]))));
		}
		return args;
	}

	static function methodValueNeedsCallableAdapter(contract:RubyCallableContract):Bool {
		return contract.hasKwargs || contract.hasBlockArg;
	}

	static function hasStructuredRubyCallableShape(contract:RubyCallableContract):Bool {
		return contract.hasKwargs || contract.hasBlockArg || contract.hasRest;
	}

	static function isStableMethodValueReceiver(expr:TypedExpr):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TLocal(_) | TConst(TThis): true;
			case _: false;
		}
	}

	static function isSuperExpr(expr:TypedExpr):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TSuper): true;
			case _: false;
		}
	}

	static function compileRubySymbol(params:Array<TypedExpr>):RubyExpr {
		return params.length == 0 ? RubySymbol("") : switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)):
				RubySymbol(value);
			case _:
				RubyCall(compileExpr(params[0]), "to_sym", []);
		}
	}

	static function compileRailsPermitSpecField(params:Array<TypedExpr>):RubyExpr {
		return params.length == 0 ? RubySymbol("") : switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)):
				RubySymbol(RubyNaming.toMethodName(value));
			case _:
				RubyCall(compileExpr(params[0]), "to_sym", []);
		}
	}

	static function compileRailsPermitSpecNested(params:Array<TypedExpr>):RubyExpr {
		if (params.length < 2) {
			return RubySymbolHash([]);
		}
		var children = compileExpr(params[1]);
		return switch (unwrapTypedExpr(params[0]).expr) {
			case TConst(TString(value)):
				RubySymbolHash([{key: RubyNaming.toMethodName(value), value: children}]);
			case _:
				// RubyAST hash nodes require static keys. Hash.[] or staged []= would add
				// observable, monkey-patchable dispatch unlike a literal, so keep this
				// non-canonical expression-key path as one inventoried raw/print fallback.
				var key = RubyCall(compileExpr(params[0]), "to_sym", []);
				RubyRawExpr("{" + RubyASTPrinter.printExpr(key) + " => " + RubyASTPrinter.printExpr(children) + "}");
		}
	}

	static function compileRubyInjection(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		if (!isRubyInjectionCallee(callee)) {
			return null;
		}
		if (params.length == 0) {
			Context.error("__ruby__ requires at least one String argument.", callee.pos);
			return RubyNil;
		}
		var template = switch (params[0].expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error("__ruby__ first parameter must be a constant String.", params[0].pos);
				"";
		}
		var code = ~/{(\d+)}/g.map(template, ereg -> {
			var index = Std.parseInt(ereg.matched(1));
			if (index == null || index + 1 >= params.length) {
				return ereg.matched(0);
			}
			return printInlineExpr(params[index + 1]);
		});
		if (hasHXRubyRuntimeReference(code)) {
			markCoreRuntimeUse();
		}
		return RubyRawExpr(code);
	}

	/**
		Lowers a compiler-erased extension expression after its owning facade has
		validated and frozen the Ruby template. Requiring both `@:rubyNoEmit` and
		`@:rubyAllowRaw` keeps this handoff explicit; application code remains
		subject to the normal raw-injection policy.
	**/
	static function compileRubyExtensionExpr(callee:TypedExpr, params:Array<TypedExpr>):Null<RubyExpr> {
		var code = rubyExtensionExprCode(callee, params, printInlineExpr);
		if (code == null) {
			return null;
		}
		if (hasHXRubyRuntimeReference(code)) {
			markCoreRuntimeUse();
		}
		return RubyRawExpr(code);
	}

	static function rubyExtensionExprCode(callee:TypedExpr, params:Array<TypedExpr>, render:TypedExpr->String):Null<String> {
		return switch (unwrapTypedExpr(callee).expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var owner = classRef.get();
				var field = fieldRef.get();
				var contract = metadataObject(field.meta, ":rubyExtensionExpr");
				if (contract == null) {
					null;
				} else {
					if (!hasRubyNoEmit(owner.meta) || !hasMeta(owner.meta, ":rubyAllowRaw")) {
						Context.error("@:rubyExtensionExpr requires an owning compile-time facade marked with both @:rubyNoEmit and @:rubyAllowRaw.",
							field.pos);
					}
					validateMetadataObjectKeys(contract, ["schema", "template", "templateArg", "valueStart"], ":rubyExtensionExpr", field.pos);
					var schema = metadataObjectInt(contract, "schema", field.pos, ":rubyExtensionExpr");
					if (schema != 1) {
						Context.error('@:rubyExtensionExpr unsupported schema $schema; expected schema 1.', field.pos);
					}
					var literalTemplate = metadataObjectOptionalString(contract, "template", field.pos, ":rubyExtensionExpr");
					var templateArg = metadataObjectOptionalInt(contract, "templateArg", field.pos, ":rubyExtensionExpr");
					if ((literalTemplate == null) == (templateArg == null)) {
						Context.error("@:rubyExtensionExpr requires exactly one of template or templateArg.", field.pos);
					}
					var template = literalTemplate;
					if (templateArg != null) {
						if (templateArg < 0 || templateArg >= params.length) {
							Context.error("@:rubyExtensionExpr templateArg is outside the call arguments.", field.pos);
						}
						template = extensionStringLiteral(params[templateArg], "@:rubyExtensionExpr template argument must be a constant String.");
					}
					var valueStart = metadataObjectOptionalInt(contract, "valueStart", field.pos, ":rubyExtensionExpr");
					if (valueStart == null) {
						valueStart = templateArg == null ? 0 : templateArg + 1;
					}
					if (valueStart < 0 || valueStart > params.length) {
						Context.error("@:rubyExtensionExpr valueStart is outside the call arguments.", field.pos);
					}
					~/{(\d+)}/g.map(template, ereg -> {
						var index = Std.parseInt(ereg.matched(1));
						var paramIndex = index == null ? -1 : valueStart + index;
						if (paramIndex < valueStart || paramIndex >= params.length) {
							Context.error('@:rubyExtensionExpr placeholder ${ereg.matched(0)} has no matching value argument.', field.pos);
							return "nil";
						}
						return render(params[paramIndex]);
					});
				}
			case _:
				null;
		}
	}

	static function extensionStringLiteral(expr:TypedExpr, message:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error(message, expr.pos);
				"";
		}
	}

	static function isRubyInjectionCallee(callee:TypedExpr):Bool {
		return isIdentifierCallee(callee, "__ruby__");
	}

	static function isIdentifierCallee(callee:TypedExpr, name:String):Bool {
		return switch (callee.expr) {
			case TIdent(value) if (value == name): true;
			case TLocal(variable) if (variable.name == name): true;
			case TField(_, access):
				fieldAccessName(access) == name;
			case _:
				false;
		}
	}

	static function renderKeywordArgs(expr:TypedExpr):Array<String> {
		return switch (expr.expr) {
			case TObjectDecl(fields):
				[
					for (field in fields)
						RubyNaming.toMethodName(field.name) + ": " + RubyASTPrinter.printExpr(compileRubyKeywordArgValue(field.name, field.expr))
				];
			case _:
				[printInlineExpr(expr)];
		}
	}

	/**
		Projects a typed Haxe carrier onto its declared Ruby keyword schema.

		Object literals stay as direct keyword arguments. Stored carriers read only
		the declared string-key fields, and optional fields use `Hash#key?` so absent
		and explicit nil remain distinct. An arbitrary carrier expression is assigned
		to one meaningful local inside a structured `begin` expression before the
		projection; this is the only scaffolding needed to preserve Haxe's exactly-once
		evaluation rule without accepting unknown runtime keys.
	**/
	static function compileRubyKeywordArgs(expr:TypedExpr, schema:Array<RubyKeywordFieldContract>):Array<RubyCallArgument> {
		var source = unwrapRubyCarrier(expr);
		var activeForwarding = compileActiveRubyKeywordForwardingArgs(source);
		if (activeForwarding != null) {
			return activeForwarding;
		}
		return switch (source.expr) {
			case TObjectDecl(fields):
				var args:Array<RubyCallArgument> = [];
				for (field in fields) {
					var keyword = rubyKeywordField(schema, field.name);
					if (keyword == null) {
						Context.error("Unknown field `" + field.name + "` in @:rubyKwargs carrier; the declaration's typed schema is authoritative.",
							field.expr.pos);
						continue;
					}
					args.push(RubyKeywordArgument(keyword.rubyName, compileRubyKeywordArgValue(field.name, field.expr)));
				}
				args;
			case TLocal(_):
				var sourceExpr = compileExpr(source);
				var args:Array<RubyCallArgument> = [];
				for (keyword in schema) {
					if (!keyword.optional) {
						args.push(RubyKeywordArgument(keyword.rubyName, RubyIndex(sourceExpr, RubyString(keyword.haxeName))));
					}
				}
				for (keyword in schema) {
					if (keyword.optional) {
						var value = RubyIndex(sourceExpr, RubyString(keyword.haxeName));
						args.push(RubyKeywordSplatArgument(RubyConditional(RubyCall(sourceExpr, "key?", [RubyString(keyword.haxeName)]),
							RubySymbolHash([{key: keyword.rubyName, value: value}]), RubySymbolHash([]))));
					}
				}
				args;
			case _:
				var sourceName = allocateSyntheticLocalName("keyword_options");
				var projectedName = allocateSyntheticLocalName("projected_keywords");
				var body:Array<RubyStatement> = [
					RubyComment("Evaluate the typed keyword carrier once and preserve optional-key presence."),
					RubyAssign(RubyLocal(sourceName), compileExpr(source)),
					RubyAssign(RubyLocal(projectedName), RubySymbolHash([
						for (keyword in schema)
							if (!keyword.optional) {
								key: keyword.rubyName,
								value: RubyIndex(RubyLocal(sourceName), RubyString(keyword.haxeName))
							}
					]))
				];
				for (keyword in schema) {
					if (!keyword.optional) {
						continue;
					}
					body.push(RubyIfStmt(RubyCall(RubyLocal(sourceName), "key?", [RubyString(keyword.haxeName)]), [
						RubyAssign(RubyIndex(RubyLocal(projectedName), RubySymbol(keyword.rubyName)),
							RubyIndex(RubyLocal(sourceName), RubyString(keyword.haxeName)))
					], null));
				}
				body.push(RubyExprStatement(RubyLocal(projectedName)));
				[RubyKeywordSplatArgument(RubyBegin(body))];
		}
	}

	/** Reuses definition-side keyword bindings when one typed method forwards. **/
	static function compileActiveRubyKeywordForwardingArgs(source:TypedExpr):Null<Array<RubyCallArgument>> {
		var binding = activeRubyCallableContext == null ? null : activeRubyCallableContext.keywordBinding;
		if (binding == null || !RubyKeywordSemantics.isParameterLocal(source, binding.variableId)) {
			return null;
		}
		var args:Array<RubyCallArgument> = [
			for (field in binding.fields)
				if (!field.optional) RubyKeywordArgument(field.rubyName, RubyLocal(field.rubyName))
		];
		for (field in binding.fields) {
			if (!field.optional) {
				continue;
			}
			if (binding.optionalBucketName == null) {
				Context.error("Internal Ruby keyword lowering error: forwarded optional field has no presence bucket.", source.pos);
				continue;
			}
			var bucket = RubyLocal(binding.optionalBucketName);
			args.push(RubyKeywordSplatArgument(RubyConditional(RubyCall(bucket, "key?", [RubySymbol(field.rubyName)]),
				RubySymbolHash([{key: field.rubyName, value: RubyIndex(bucket, RubySymbol(field.rubyName))}]), RubySymbolHash([]))));
		}
		return args;
	}

	static function unwrapRubyCarrier(expr:TypedExpr):TypedExpr {
		var unwrapped = unwrapTypedExpr(expr);
		var identity = abstractIdentityBlockValue(unwrapped);
		return identity == null ? unwrapped : unwrapRubyCarrier(identity);
	}

	static function unwrapRubyRestCarrier(expr:TypedExpr):TypedExpr {
		return unwrapRubyCarrier(expr);
	}

	/**
		Compiles one literal keyword value without crossing a target-text boundary.
		Haxe abstracts can arrive as proven identity blocks; typed unwrapping replaces
		the former rendered `begin` simplifier. The shared Rails plan keeps `status:`
		and `locals:` classification consistent across structural and text consumers.
	**/
	static function compileRubyKeywordArgValue(fieldName:String, expr:TypedExpr):RubyExpr {
		var source = unwrapRubyCarrier(expr);
		if (fieldName == "locals") {
			var locals = compileRailsLocalsHash(source);
			if (locals != null) {
				return locals;
			}
		}
		if (fieldName == "status") {
			var status = compileRailsStatusArg(source);
			if (status != null) {
				return status;
			}
		}
		return compileExpr(source);
	}

	/** Unwraps only compiler identity carriers whose discarded initializer is provably nil. **/
	static function abstractIdentityBlockValue(expr:TypedExpr):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TBlock([
				{expr: TVar(valueLocal, valueInit)},
				{expr: TVar(boxLocal, boxInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, {expr: TLocal(sourceLocal)})},
				{expr: TLocal(retLocal)}
			])
				if (valueInit != null
					&& (boxInit == null || isNullLiteral(unwrapTypedExpr(boxInit)))
					&& boxLocal.id == assignLocal.id
					&& boxLocal.id == retLocal.id
					&& valueLocal.id == sourceLocal.id):
				valueInit;
			case TBlock([
				{expr: TVar(local, localInit)},
				{expr: TBinop(OpAssign, {expr: TLocal(assignLocal)}, value)},
				ret
			]):
				var retLocal = transparentLocalVariable(ret);
				retLocal != null
				&& (localInit == null || isNullLiteral(unwrapTypedExpr(localInit)))
				&& local.id == assignLocal.id
				&& local.id == retLocal.id ? value : null;
			case _:
				null;
		}
	}

	static function transparentLocalVariable(expr:TypedExpr):Null<TVar> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TLocal(variable): variable;
			case _: null;
		}
	}

	static function simplifyRubyIdentityBegin(code:String):String {
		var lines = code.split("\n");
		if (lines.length == 6 && lines[0] == "begin" && lines[5] == "end") {
			var firstPrefix = "  ";
			var nilSuffix = " = nil";
			if (StringTools.startsWith(lines[1], firstPrefix)
				&& StringTools.startsWith(lines[2], firstPrefix)
				&& StringTools.endsWith(lines[2], nilSuffix)) {
				var valueAssign = lines[1].substr(firstPrefix.length);
				var eq = valueAssign.indexOf(" = ");
				var valueLocal = eq < 0 ? "" : valueAssign.substr(0, eq);
				var valueExpr = eq < 0 ? "" : valueAssign.substr(eq + " = ".length);
				var boxLocal = lines[2].substr(firstPrefix.length, lines[2].length - firstPrefix.length - nilSuffix.length);
				var assignsBox = lines[3] == firstPrefix + boxLocal + " = " + valueLocal;
				var returnsBox = lines[4] == firstPrefix + boxLocal;
				if (valueLocal != "" && boxLocal != "" && assignsBox && returnsBox) {
					return valueExpr;
				}
			}
		}
		if (lines.length != 5 || lines[0] != "begin" || lines[4] != "end") {
			return code;
		}
		var prefix = "  ";
		var nilSuffix = " = nil";
		if (!StringTools.startsWith(lines[1], prefix) || !StringTools.endsWith(lines[1], nilSuffix)) {
			return code;
		}
		var local = lines[1].substr(prefix.length, lines[1].length - prefix.length - nilSuffix.length);
		var assignPrefix = prefix + local + " = ";
		if (local == "" || !StringTools.startsWith(lines[2], assignPrefix) || lines[3] != prefix + local) {
			return code;
		}
		return lines[2].substr(assignPrefix.length);
	}

	static function printRailsLocalsHash(expr:TypedExpr):Null<String> {
		return switch (RailsCallArgumentPlan.classifyLocals(expr)) {
			case RailsLocalsLiteral(fields):
				"{" + [
					for (field in fields)
						field.rubyName + ": " + printInlineExpr(field.value)
				].join(", ") + "}";
			case RailsLocalsProjection(receiverExpr, fields):
				var receiver = printInlineExpr(receiverExpr);
				"{" + [
					for (field in fields)
						field.rubyName + ": (" + receiver + ")[" + quoteRubyStringForCode(field.haxeName) + "]"
				].join(", ") + "}";
			case null:
				null;
		}
	}

	static function compileRailsLocalsHash(expr:TypedExpr):Null<RubyExpr> {
		return switch (RailsCallArgumentPlan.classifyLocals(expr)) {
			case RailsLocalsLiteral(fields):
				RubySymbolHash([for (field in fields) {key: field.rubyName, value: compileExpr(field.value)}]);
			case RailsLocalsProjection(receiver, fields):
				var source = compileExpr(receiver);
				RubySymbolHash([
					for (field in fields)
						{key: field.rubyName, value: RubyIndex(source, RubyString(field.haxeName))}
				]);
			case null:
				null;
		}
	}

	static function renderRubyBlock(expr:TypedExpr):String {
		return switch (expr.expr) {
			case TFunction(fn):
				var args = [for (arg in fn.args) localName(arg.v)].join(", ");
				var body = renderStatements(compileRubyBlockBody(fn.expr));
				if (canRenderInlineBlock(body)) {
					var prefix = args == "" ? "" : "|" + args + "| ";
					"{ " + prefix + body[0] + " }";
				} else {
					var lines = [args == "" ? "do" : "do |" + args + "|"];
					appendIndentedLines(lines, body, 1);
					lines.push("end");
					lines.join("\n");
				}
			case _:
				"{ |value| " + printInlineExpr(expr) + ".call(value) }";
		}
	}

	static function compileRubyBlockNode(expr:TypedExpr):RubyBlock {
		return switch (expr.expr) {
			case TFunction(fn):
				{
					args: [for (arg in fn.args) localName(arg.v)],
					body: compileRubyBlockBody(fn.expr)
				};
			case _:
				// Call-site classification only routes inline TFunction expressions here.
				// Keep this diagnostic local so a future caller cannot silently turn an
				// arbitrary value into a one-argument wrapper with the wrong arity.
				Context.error("A structured native Ruby block requires an inline typed Haxe function.", expr.pos);
				{args: [], body: [RubyNilStatement()]};
		}
	}

	static function renderRubyProc(expr:TypedExpr):String {
		return switch (expr.expr) {
			case TFunction(fn):
				var args = [for (arg in fn.args) localName(arg.v)].join(", ");
				var body = renderStatements(compileRubyBlockBody(fn.expr));
				if (canRenderInlineBlock(body)) {
					var prefix = args == "" ? "" : "|" + args + "| ";
					"-> { " + prefix + body[0] + " }";
				} else {
					var lines = [args == "" ? "-> do" : "-> do |" + args + "|"];
					appendIndentedLines(lines, body, 1);
					lines.push("end");
					lines.join("\n");
				}
			case _:
				printInlineExpr(expr);
		}
	}

	static function compileRubyBlockBody(expr:TypedExpr):Array<RubyStatement> {
		var body = compileFunctionBody(expr);
		if (body.length == 0) {
			return [RubyNilStatement()];
		}
		return switch (body[body.length - 1]) {
			case RubyReturn(value):
				body.slice(0, body.length - 1).concat([RubyExprStatement(value == null ? RubyNil : value)]);
			case _:
				body;
		}
	}

	static function canRenderInlineBlock(body:Array<String>):Bool {
		if (body.length != 1) {
			return false;
		}
		var line = body[0];
		return line.indexOf("\n") == -1 && !StringTools.startsWith(StringTools.trim(line), "return");
	}

	static function isRubyInteropCall(access:haxe.macro.Type.FieldAccess, pos:haxe.macro.Expr.Position):Bool {
		var declared = fieldAccessClassField(access);
		if (declared != null && RubyCallableShape.hasRubyCallableShape(declared)) {
			// Generated overload families need the real call argument types before
			// `@:rubyKwargs` can choose their anonymous carrier vs nominal positional
			// branch. Detection must not prematurely validate the selected overload.
			return true;
		}
		var effective = RubyCallableHierarchy.resolveAccess(access, pos);
		return effective != null && hasStructuredRubyCallableShape(effective.contract);
	}

	/** Preserves Haxe Rest when a method has already become a function value. **/
	static function compileFunctionValueCall(callee:TypedExpr, params:Array<TypedExpr>):RubyExpr {
		var functionArgs = switch (TypeTools.follow(callee.t)) {
			case TFun(args, _): args;
			case _: null;
		}
		if (functionArgs == null || functionArgs.length == 0 || !RubyCallableShape.isRestType(functionArgs[functionArgs.length - 1].t)) {
			return RubyCall(compileExpr(callee), "call", [for (param in params) compileExpr(param)]);
		}
		var restIndex = functionArgs.length - 1;
		var args:Array<RubyCallArgument> = [];
		for (index in 0...restIndex) {
			if (index < params.length) {
				args.push(RubyPositionalArgument(compileExpr(params[index])));
			}
		}
		var restParams = params.slice(restIndex);
		if (restParams.length == 1 && RubyCallableShape.isRestType(restParams[0].t)) {
			var restSource = unwrapRubyRestCarrier(restParams[0]);
			switch (restSource.expr) {
				case TArrayDecl(values):
					for (value in values) {
						args.push(RubyPositionalArgument(compileExpr(value)));
					}
				case _:
					args.push(RubySplatArgument(compileExpr(restSource)));
			}
		} else {
			for (param in restParams) {
				args.push(RubyPositionalArgument(compileExpr(param)));
			}
		}
		return RubyCallableCall(compileExpr(callee), "call", args);
	}

	static function isFunctionExpr(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TFunction(_): true;
			case _: false;
		}
	}

	static function isFunctionValue(expr:TypedExpr):Bool {
		return switch (TypeTools.follow(expr.t)) {
			case TFun(_, _): true;
			case _: false;
		}
	}

	static function isNullLiteral(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TConst(TNull): true;
			case _: false;
		}
	}

	static function isMethodField(field:ClassField):Bool {
		return switch (field.kind) {
			case FMethod(_): true;
			case _: false;
		}
	}

	static function isDynamicMethodClassField(field:ClassField):Bool {
		return switch (field.kind) {
			case FMethod(MethDynamic): true;
			case _: false;
		}
	}

	static function dynamicMethodFieldValueName(access:haxe.macro.Type.FieldAccess):Null<String> {
		return switch (access) {
			case FInstance(_, _, fieldRef) | FClosure(_, fieldRef):
				var field = fieldRef.get();
				isDynamicMethodClassField(field) ? dynamicMethodValueName(RubyMemberNames.forAccess(access) ?? rubyFieldName(field.name, field.meta)) : null;
			case _:
				null;
		}
	}

	static function methodFieldValueName(access:haxe.macro.Type.FieldAccess):Null<String> {
		return switch (access) {
			case FInstance(_, _, fieldRef) | FClosure(_, fieldRef):
				var field = fieldRef.get();
				isMethodField(field) ? RubyMemberNames.forAccess(access) ?? rubyFieldName(field.name, field.meta) : null;
			case _:
				null;
		}
	}

	static function staticCallInfo(callee:TypedExpr):Null<{owner:String, name:String}> {
		return switch (callee.expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var classType = classRef.get();
				{owner: fullTypeName(classType.pack, classType.name), name: fieldRef.get().name};
			case _:
				null;
		}
	}

	static function staticFieldInfo(expr:TypedExpr):Null<{typeName:String, fieldName:String, field:ClassField}> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FStatic(classRef, fieldRef)):
				var classType = classRef.get();
				{typeName: fullTypeName(classType.pack, classType.name), fieldName: fieldRef.get().name, field: fieldRef.get()};
			case _:
				null;
		}
	}

	static function compileParam(params:Array<TypedExpr>, index:Int):RubyExpr {
		return index < params.length ? compileExpr(params[index]) : RubyNil;
	}

	static function printParam(params:Array<TypedExpr>, index:Int):String {
		return reflaxe.ruby.ast.RubyASTPrinter.printExpr(compileParam(params, index));
	}

	static function compileSwitch(switchExpr:TypedExpr, cases:Array<RubyValueTailCase>, edef:Null<TypedExpr>, compileBody:RubyValueTailBody):RubyExpr {
		return reflaxe.ruby.compiler.RubySwitchLowering.compile(switchExpr, cases, edef, compileExpr, compileBody, allocateSyntheticLocalName);
	}

	/** Applies request-local runtime requirements reported by exception lowering. **/
	static function applyExceptionLowering(result:RubyExceptionLoweringResult):RubyExpr {
		needsHxException = true;
		for (_ in 0...result.coreRuntimeUseCount) {
			markCoreRuntimeUse();
		}
		return RubyKernelCallLowering.qualifyRaise(result.expr, shadowedKernelNames);
	}

	static function renderStatements(statements:Array<RubyStatement>):Array<String> {
		var file = {
			modulePath: [],
			statements: statements
		};
		var printed = reflaxe.ruby.ast.RubyASTPrinter.printFile(file).split("\n");
		if (printed.length > 0 && printed[printed.length - 1] == "") {
			printed.pop();
		}
		return printed;
	}

	static function appendIndentedLines(target:Array<String>, lines:Array<String>, indentLevel:Int):Void {
		var indent = "";
		for (_ in 0...indentLevel) {
			indent += "  ";
		}
		for (line in lines) {
			target.push(indent + line);
		}
	}

	static function indentLines(lines:Array<String>, indentLevel:Int):Array<String> {
		var out:Array<String> = [];
		appendIndentedLines(out, lines, indentLevel);
		return out;
	}

	function setRuntimeExtraFile(name:String):Void {
		setExtraFile(OutputPath.fromStr(outputRelativePath("hxruby/" + name, true)), runtimeFileContent(name));
	}

	function setRailsAutoloadInitializer():Void {
		var root = buildContext.usesRailsNativeLayout() ? RAILS_GENERATED_SUPPORT_ROOT : buildContext.railsOutputRoot;
		var runtimeRoot = buildContext.usesRailsNativeLayout() ? RAILS_VENDOR_RUNTIME_ROOT : buildContext.railsOutputRoot + "/hxruby";
		var lines = [
			"# Generated by reflaxe.ruby",
			"hxruby_root = Rails.root.join(" + quoteRubyStringForCode(root) + ")",
			"hxruby_runtime_root = Rails.root.join(" + quoteRubyStringForCode(runtimeRoot) + ")",
			"Rails.autoloaders.main.ignore(hxruby_runtime_root) if defined?(Rails.autoloaders) && hxruby_runtime_root.exist?",
			buildContext.usesRailsNativeLayout() ? null : "Dir[hxruby_runtime_root.join(\"*.rb\")].sort.each { |path| require path }",
			"Rails.application.config.autoload_paths = Rails.application.config.autoload_paths + [hxruby_root.to_s]",
			"Rails.application.config.eager_load_paths = Rails.application.config.eager_load_paths + [hxruby_root.to_s]",
			""
		];
		setRailsExtraFile("config/initializers/hxruby_autoload.rb", [for (line in lines) if (line != null) line].join("\n"), Context.currentPos());
	}

	function emitRailsMigrationArtifact(classType:ClassType, varFields:Array<ClassVarData>):Void {
		if (!buildContext.railsMode) {
			Context.error("@:railsMigration requires -D reflaxe_ruby_rails.", classType.pos);
			return;
		}
		var config = railsMigrationConfig(classType, varFields);
		if (config == null) {
			return;
		}
		var body = railsMigrationBody(config);
		var fileName = config.timestamp + "_" + RubyNaming.fileName(config.className) + ".rb";
		var outputPath = "db/migrate/" + fileName;
		if (emittedRailsMigrationPaths.exists(outputPath)) {
			Context.error('@:railsMigration emits duplicate migration file ${outputPath}; first emitted by ${emittedRailsMigrationPaths.get(outputPath)}.',
				classType.pos);
			return;
		}
		var source = fullTypeName(classType.pack, classType.name);
		registerRailsMigration(config, source, classType.pos);
		emittedRailsMigrationPaths.set(outputPath, source);
		setRailsExtraFile(outputPath, normalizeGeneratedText(body), classType.pos, "rails_migration", "@:railsMigration " + source);
	}

	function registerRailsMigration(config:RailsMigrationConfig, source:String, pos:Position):Void {
		emittedRailsMigrations.push({
			timestamp: config.timestamp,
			className: config.className,
			source: source,
			pos: pos,
			createdTables: [for (model in config.models) railsModelTableName(model)],
			foreignKeys: railsMigrationForeignKeys(config)
		});
		validateRailsMigrationRegistry();
	}

	function validateRailsMigrationRegistry():Void {
		var timestamps:Map<String, RailsEmittedMigration> = [];
		var tableCreators:Map<String, RailsEmittedMigration> = [];
		for (migration in emittedRailsMigrations) {
			if (timestamps.exists(migration.timestamp)) {
				var first = timestamps.get(migration.timestamp);
				Context.error('@:railsMigration timestamp ${migration.timestamp} is already used by ${first.source}; migration timestamps must be unique for deterministic Rails ordering.',
					migration.pos);
			}
			timestamps.set(migration.timestamp, migration);
			for (table in migration.createdTables) {
				if (!tableCreators.exists(table) || tableCreators.get(table).timestamp > migration.timestamp) {
					tableCreators.set(table, migration);
				}
			}
		}
		for (migration in emittedRailsMigrations) {
			for (foreignKey in migration.foreignKeys) {
				validateRailsMigrationForeignKeyTable(tableCreators, migration, foreignKey.fromTable, "source");
				validateRailsMigrationForeignKeyTable(tableCreators, migration, foreignKey.toTable, "target");
			}
		}
	}

	function validateRailsMigrationForeignKeyTable(tableCreators:Map<String, RailsEmittedMigration>, migration:RailsEmittedMigration, table:String,
			label:String):Void {
		var creator = tableCreators.get(table);
		if (creator != null && creator.timestamp > migration.timestamp) {
			Context.error('@:railsMigration foreign key ${label} table "$table" is created by ${creator.source} at ${creator.timestamp}, after ${migration.source} at ${migration.timestamp}. Move the foreign key to a later migration or adjust timestamps.',
				migration.pos);
		}
	}

	static function railsMigrationForeignKeys(config:RailsMigrationConfig):Array<RailsMigrationForeignKeyRef> {
		var out:Array<RailsMigrationForeignKeyRef> = [];
		for (model in config.models) {
			var table = railsModelTableName(model);
			for (assoc in railsBelongsToInfo(model)) {
				out.push({fromTable: table, toTable: assoc.referencedTable});
			}
		}
		for (operation in config.operations) {
			out = out.concat(operation.foreignKeys);
		}
		return out;
	}

	static function railsMigrationConfig(classType:ClassType, varFields:Array<ClassVarData>):Null<RailsMigrationConfig> {
		var entries = classType.meta.extract(":railsMigration");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			Context.error("@:railsMigration expects an options object with timestamp, className, and models.", classType.pos);
			return null;
		}
		var timestamp:Null<String> = null;
		var className:Null<String> = null;
		var version = "7.1";
		var disableDdlTransaction = false;
		var modelPaths:Array<String> = [];
		var knownModelPaths:Array<String> = [];
		var externalTables:Array<String> = [];
		switch (entries[0].params[0].expr) {
			case EObjectDecl(fields):
				for (field in (fields : Array<RubyMetadataField>)) {
					switch (field.field) {
						case "timestamp":
							timestamp = metadataStringLiteral(field.expr);
						case "className" | "name":
							className = metadataStringLiteral(field.expr);
						case "version" | "migrationVersion":
							version = metadataStringLiteral(field.expr);
						case "disableDdlTransaction":
							disableDdlTransaction = metadataBoolLiteral(field.expr, "disableDdlTransaction");
						case "models":
							modelPaths = metadataStringArray(field.expr, "models");
						case "knownModels":
							knownModelPaths = metadataStringArray(field.expr, "knownModels");
						case "externalTables":
							externalTables = [
								for (table in metadataStringArray(field.expr, "externalTables"))
									safeRailsMigrationExternalTable(table, field.expr.pos)
							];
						case other:
							Context.error('@:railsMigration unknown option $other.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration expects an options object.", entries[0].params[0].pos);
		}
		if (timestamp == null || !~/^[0-9]{14}$/.match(timestamp)) {
			Context.error("@:railsMigration timestamp must be a 14-digit string.", classType.pos);
			return null;
		}
		if (className == null || className == "") {
			Context.error("@:railsMigration className must be a non-empty string.", classType.pos);
			return null;
		}
		if (!~/^[0-9]+[.][0-9]+$/.match(version)) {
			Context.error('@:railsMigration version must be a Rails migration version string such as "7.1" or "8.1".', classType.pos);
			return null;
		}
		var tableNames:Map<String, String> = [];
		var models = railsMigrationResolveModels(modelPaths, tableNames, classType, false);
		var knownModels = railsMigrationResolveModels(knownModelPaths, tableNames, classType, true);
		var validationContext = railsMigrationValidationContext(models, knownModels, externalTables);
		var operations = railsMigrationOperations(varFields, classType, validationContext, disableDdlTransaction);
		if (modelPaths.length == 0 && operations.length == 0) {
			Context.error("@:railsMigration models must include at least one model path unless typed operations are provided.", classType.pos);
			return null;
		}
		return {
			timestamp: timestamp,
			className: className,
			version: version,
			disableDdlTransaction: disableDdlTransaction,
			models: models,
			knownModels: knownModels,
			externalTables: externalTables,
			operations: operations
		};
	}

	static function safeRailsMigrationExternalTable(table:String, pos:haxe.macro.Expr.Position):String {
		var normalized = RubyNaming.toMethodName(table);
		if (table == null || table == "" || table.indexOf("/") != -1 || table.indexOf("\\") != -1 || table.indexOf(".") != -1
			|| !~/^[a-z][a-z0-9_]*$/.match(normalized)) {
			Context.error('@:railsMigration externalTables entries must be safe Rails table identifiers such as "legacy_events".', pos);
		}
		return normalized;
	}

	static function railsMigrationResolveModels(modelPaths:Array<String>, tableNames:Map<String, String>, classType:ClassType,
			validationOnly:Bool):Array<ClassType> {
		var models:Array<ClassType> = [];
		for (path in modelPaths) {
			switch (Context.getType(path)) {
				case TInst(ref, _):
					var model = ref.get();
					if (!hasMeta(model.meta, ":railsModel")) {
						Context.error('@:railsMigration model "$path" must be annotated with @:railsModel.', classType.pos);
					}
					var tableName = railsModelTableName(model);
					if (!validationOnly && tableNames.exists(tableName)) {
						Context.error('@:railsMigration cannot create table "$tableName" more than once; already provided by ${tableNames.get(tableName)}.',
							classType.pos);
					}
					if (!validationOnly) {
						tableNames.set(tableName, path);
					}
					models.push(model);
				case _:
					Context.error('@:railsMigration model "$path" must resolve to a class.', classType.pos);
			}
		}
		return models;
	}

	static function railsMigrationValidationContext(models:Array<ClassType>, knownModels:Array<ClassType>,
			externalTables:Array<String>):Null<RailsMigrationValidationContext> {
		if (models.length == 0 && knownModels.length == 0) {
			return null;
		}
		var columnsByTable:Map<String, Map<String, Bool>> = [];
		var snapshotColumnsByTable:Map<String, Map<String, Bool>> = [];
		for (model in models) {
			var table = railsModelTableName(model);
			var columns = railsMigrationModelColumns(model);
			columnsByTable.set(table, columns);
			snapshotColumnsByTable.set(table, columns.copy());
		}
		for (model in knownModels) {
			var table = railsModelTableName(model);
			if (!columnsByTable.exists(table)) {
				columnsByTable.set(table, railsMigrationModelColumns(model));
			}
		}
		var external:Map<String, Bool> = [];
		for (table in externalTables) {
			external.set(table, true);
		}
		return {
			columnsByTable: columnsByTable,
			snapshotColumnsByTable: snapshotColumnsByTable,
			externalTables: external,
			strictTables: true
		};
	}

	static function railsMigrationModelColumns(model:ClassType):Map<String, Bool> {
		var columns:Map<String, Bool> = [];
		for (field in model.fields.get()) {
			if (hasMeta(field.meta, ":railsColumn")) {
				columns.set(railsColumnInfoFromField(field).rubyName, true);
			}
		}
		for (assoc in railsBelongsToInfo(model)) {
			columns.set(assoc.columnName, true);
		}
		return columns;
	}

	static function railsMigrationBody(config:RailsMigrationConfig):String {
		var lines = ["# Generated by RailsHx from @:railsMigration.",
			"class "
			+ RubyNaming.toConstantName(config.className)
			+ " < ActiveRecord::Migration["
			+ config.version
			+ "]",
		];
		if (config.disableDdlTransaction) {
			lines.push("  disable_ddl_transaction!");
			lines.push("");
		}
		lines.push("  def change");
		for (index in 0...config.models.length) {
			if (index > 0) {
				lines.push("");
			}
			appendRailsCreateTableMigration(lines, config.models[index]);
		}
		if (config.operations.length > 0) {
			if (config.models.length > 0) {
				lines.push("");
			}
			for (operation in config.operations) {
				for (line in operation.lines) {
					lines.push(line == "" ? "" : "    " + line);
				}
			}
		}
		lines.push("  end");
		lines.push("end");
		return lines.join("\n");
	}

	static function appendRailsCreateTableMigration(lines:Array<String>, model:ClassType):Void {
		var tableName = railsModelTableName(model);
		var belongsTo = railsBelongsToInfo(model);
		lines.push("    create_table :" + tableName + " do |t|");
		for (field in model.fields.get()) {
			if (!hasMeta(field.meta, ":railsColumn")) {
				continue;
			}
			var info = railsColumnInfoFromField(field);
			if (info.primaryKey && info.rubyName == "id") {
				continue;
			}
			var assoc = belongsTo.get(info.rubyName);
			if (assoc != null) {
				var options = railsMigrationColumnOptions(info);
				options.push("foreign_key: true");
				lines.push("      t.references :" + assoc.rubyName + railsMigrationOptionSuffix(options));
			} else {
				lines.push("      t." + info.railsType + " :" + info.rubyName + railsMigrationOptionSuffix(railsMigrationColumnOptions(info)));
			}
		}
		if (hasMeta(model.meta, ":railsTimestamps")) {
			lines.push("");
			lines.push("      t.timestamps");
		}
		var indexed = railsMigrationIndexes(model, belongsTo);
		if (indexed.length > 0) {
			lines.push("");
			for (indexLine in indexed) {
				lines.push("      " + indexLine);
			}
		}
		lines.push("    end");
	}

	static function railsMigrationOperations(varFields:Array<ClassVarData>, classType:ClassType, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool):Array<RailsMigrationOperationInfo> {
		var operationField:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.isStatic && field.field.name == "operations") {
				operationField = field;
				break;
			}
		}
		if (operationField == null) {
			return [];
		}
		var expr = operationField.field.expr();
		if (expr == null) {
			Context.error("@:railsMigration operations must be a static final Array<MigrationOperation> literal.", operationField.field.pos);
			return [];
		}
		return railsMigrationOperationArray(expr, "@:railsMigration operations", false, validation, allowConcurrentIndexes);
	}

	static function railsMigrationOperationArray(expr:TypedExpr, label:String, allowIrreversible:Bool, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool, ?inReversibleDown:Bool = false):Array<RailsMigrationOperationInfo> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var operations:Array<RailsMigrationOperationInfo> = [];
				for (value in values) {
					operations.push(railsMigrationOperationInfo(value, allowIrreversible, validation, allowConcurrentIndexes, inReversibleDown, values.length));
				}
				operations;
			case _:
				Context.error(label + " must be an Array<MigrationOperation> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationOperationInfo(expr:TypedExpr, allowIrreversible:Bool, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool, inReversibleDown:Bool, operationCount:Int):RailsMigrationOperationInfo {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				if (RailsMigrationSafety.requiresExplicitReversible(field.name, args.length)) {
					RailsMigrationSafety.requireExplicit(field.name, allowIrreversible, expr);
				}
				switch (field.name) {
					case "CreateTable" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "CreateTable table");
						railsMigrationCreateTableOperation(table, args[1], validation);
					case "ChangeTable" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ChangeTable table");
						railsMigrationValidateTable(validation, table, "ChangeTable table", args[0]);
						railsMigrationChangeTableOperation(table, args[1], allowIrreversible, validation);
					case "CreateJoinTable" if (args.length == 3):
						var table1 = railsMigrationSymbolArg(args[0], "CreateJoinTable table1");
						var table2 = railsMigrationSymbolArg(args[1], "CreateJoinTable table2");
						railsMigrationValidateTable(validation, table1, "CreateJoinTable table1", args[0]);
						railsMigrationValidateTable(validation, table2, "CreateJoinTable table2", args[1]);
						railsMigrationOperation(["create_join_table :"
							+ table1
							+ ", :"
							+ table2
							+ railsMigrationOptionSuffix(railsMigrationJoinTableDslOptions(args[2], true))]);
					case "DropJoinTable" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("DropJoinTable", allowIrreversible, expr);
						var table1 = railsMigrationSymbolArg(args[0], "DropJoinTable table1");
						var table2 = railsMigrationSymbolArg(args[1], "DropJoinTable table2");
						railsMigrationValidateTable(validation, table1, "DropJoinTable table1", args[0]);
						railsMigrationValidateTable(validation, table2, "DropJoinTable table2", args[1]);
						railsMigrationOperation(["drop_join_table :"
							+ table1
							+ ", :"
							+ table2
							+ railsMigrationOptionSuffix(railsMigrationJoinTableDslOptions(args[2], false))]);
					case "CreateSchema" if (args.length == 2):
						var name = railsMigrationSchemaName(args[0], "CreateSchema name");
						railsMigrationOperation([
							"create_schema " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(railsMigrationSchemaDslOptions(args[1], true))
						]);
					case "DropSchema" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("DropSchema", allowIrreversible, expr);
						var name = railsMigrationSchemaName(args[0], "DropSchema name");
						railsMigrationOperation([
							"drop_schema " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(railsMigrationSchemaDslOptions(args[1], false))
						]);
					case "RenameSchema" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameSchema", allowIrreversible, expr);
						var from = railsMigrationSchemaName(args[0], "RenameSchema from");
						var to = railsMigrationSchemaName(args[1], "RenameSchema to");
						railsMigrationOperation([
							"rename_schema " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "CreateEnum" if (args.length == 2):
						var name = railsMigrationEnumTypeName(args[0], "CreateEnum name");
						var values = railsMigrationEnumValuesArg(args[1], "CreateEnum values");
						railsMigrationOperation([
							"create_enum " + quoteRubyStringForCode(name) + ", " + railsMigrationRubyStringArray(values)
						]);
					case "DropEnum" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("DropEnum", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "DropEnum name");
						var values = railsMigrationEnumValuesArg(args[1], "DropEnum values");
						railsMigrationOperation(["drop_enum "
							+ quoteRubyStringForCode(name)
							+ ", "
							+ railsMigrationRubyStringArray(values)
							+ railsMigrationOptionSuffix(railsMigrationEnumTypeDslOptions(args[2]))]);
					case "RenameEnum" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameEnum", allowIrreversible, expr);
						var from = railsMigrationEnumTypeName(args[0], "RenameEnum from");
						var to = railsMigrationEnumTypeName(args[1], "RenameEnum to");
						railsMigrationOperation([
							"rename_enum " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "AddEnumValue" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddEnumValue", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "AddEnumValue name");
						var value = railsMigrationEnumValueArg(args[1], "AddEnumValue value");
						railsMigrationOperation(["add_enum_value "
							+ quoteRubyStringForCode(name)
							+ ", "
							+ quoteRubyStringForCode(value)
							+ railsMigrationOptionSuffix(railsMigrationEnumValueDslOptions(args[2]))]);
					case "RenameEnumValue" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameEnumValue", allowIrreversible, expr);
						var name = railsMigrationEnumTypeName(args[0], "RenameEnumValue name");
						var from = railsMigrationEnumValueArg(args[1], "RenameEnumValue from");
						var to = railsMigrationEnumValueArg(args[2], "RenameEnumValue to");
						railsMigrationOperation(["rename_enum_value "
							+ quoteRubyStringForCode(name)
							+ ", from: "
							+ quoteRubyStringForCode(from)
							+ ", to: "
							+ quoteRubyStringForCode(to)]);
					case "EnableExtension" if (args.length == 1):
						var name = railsMigrationExtensionName(args[0], "EnableExtension name");
						railsMigrationOperation(["enable_extension " + quoteRubyStringForCode(name)]);
					case "DisableExtension" if (args.length == 1):
						var name = railsMigrationExtensionName(args[0], "DisableExtension name");
						railsMigrationOperation(["disable_extension " + quoteRubyStringForCode(name)]);
					case "AddColumn" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddColumn table");
						var name = railsMigrationSymbolArg(args[1], "AddColumn name");
						railsMigrationValidateTable(validation, table, "AddColumn table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumn name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation([
							"add_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "AddColumnWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "AddColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "AddColumnWithDdl table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "AddColumnWithDdl options");
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(["add_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "AddColumnIfNotExists" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddColumnIfNotExists table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnIfNotExists name");
						railsMigrationValidateTable(validation, table, "AddColumnIfNotExists table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnIfNotExists name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(["add_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(["if_not_exists: true"]))]);
					case "AddColumnIfNotExistsWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "AddColumnIfNotExistsWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "AddColumnIfNotExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "AddColumnIfNotExistsWithDdl table", args[0]);
						railsMigrationValidateNewColumn(validation, table, name, "AddColumnIfNotExistsWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "AddColumnIfNotExistsWithDdl options");
						railsMigrationRegisterColumn(validation, table, name);
						railsMigrationOperation(["add_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions).concat(["if_not_exists: true"]))]);
					case "RemoveColumn" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumn table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumn name");
						railsMigrationValidateTable(validation, table, "RemoveColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumn name", args[1]);
						railsMigrationOperation(["remove_column :" + table + ", :" + name]);
					case "RemoveColumnIfExists" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumnIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExists table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExists name", args[1]);
						railsMigrationOperation(["remove_column :" + table + ", :" + name + ", if_exists: true"]);
					case "RemoveColumnWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnWithType table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnWithType name");
						railsMigrationValidateTable(validation, table, "RemoveColumnWithType table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnWithType name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation([
							"remove_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "RemoveColumnWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RemoveColumnWithDdl options");
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "RemoveColumnIfExistsWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExistsWithType table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExistsWithType name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExistsWithType table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExistsWithType name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(["if_exists: true"]))]);
					case "RemoveColumnIfExistsWithDdl" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnIfExistsWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "RemoveColumnIfExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveColumnIfExistsWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "RemoveColumnIfExistsWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RemoveColumnIfExistsWithDdl options");
						railsMigrationOperation(["remove_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions).concat(["if_exists: true"]))]);
					case "RemoveColumns" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveColumns", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveColumns table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveColumns columns");
						railsMigrationValidateTable(validation, table, "RemoveColumns table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveColumns column", args[1]);
						}
						railsMigrationOperation([
							"remove_columns :" + table + ", " + [for (column in columns) ":" + column].join(", ")
						]);
					case "RemoveColumnsWithType" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveColumnsWithType table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveColumnsWithType columns");
						railsMigrationValidateTable(validation, table, "RemoveColumnsWithType table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveColumnsWithType column", args[1]);
						}
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation(["remove_columns :"
							+ table
							+ ", "
							+ [for (columnName in columns) ":" + columnName].join(", ") +
								railsMigrationOptionSuffix(["type: :" + column.type].concat(column.options))]);
					case "ChangeColumn" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("ChangeColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "ChangeColumn table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumn name");
						railsMigrationValidateTable(validation, table, "ChangeColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumn name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						railsMigrationOperation([
							"change_column :" + table + ", :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options)
						]);
					case "ChangeColumnWithDdl" if (args.length == 4):
						RailsMigrationSafety.requireExplicit("ChangeColumnWithDdl", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "ChangeColumnWithDdl table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumnWithDdl name");
						railsMigrationValidateTable(validation, table, "ChangeColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumnWithDdl name", args[1]);
						var column = railsMigrationColumnDsl(args[2]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "ChangeColumnWithDdl options");
						railsMigrationOperation(["change_column :"
							+ table
							+ ", :"
							+ name
							+ ", :"
							+ column.type
							+ railsMigrationOptionSuffix(column.options.concat(ddlOptions))]);
					case "AddIndex" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddIndex table");
						var columnName = railsMigrationSymbolArg(args[1], "AddIndex column");
						railsMigrationValidateTable(validation, table, "AddIndex table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "AddIndex column", args[1]);
						var options = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						railsMigrationOperation(["add_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(options)]);
					case "AddCompositeIndex" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddCompositeIndex table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddCompositeIndex columns");
						railsMigrationValidateTable(validation, table, "AddCompositeIndex table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddCompositeIndex column", args[1]);
						}
						var options = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						railsMigrationOperation(["add_index :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "EnableIndex" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("EnableIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "EnableIndex table");
						var name = railsMigrationSafeIdentifier(args[1], "EnableIndex name");
						railsMigrationValidateTable(validation, table, "EnableIndex table", args[0]);
						railsMigrationOperation(["enable_index :" + table + ", :" + name]);
					case "DisableIndex" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("DisableIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DisableIndex table");
						var name = railsMigrationSafeIdentifier(args[1], "DisableIndex name");
						railsMigrationValidateTable(validation, table, "DisableIndex table", args[0]);
						railsMigrationOperation(["disable_index :" + table + ", :" + name]);
					case "RemoveIndex" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndex table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndex column");
						railsMigrationValidateTable(validation, table, "RemoveIndex table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndex column", args[1]);
						railsMigrationOperation(["remove_index :" + table + ", :" + columnName]);
					case "RemoveIndexWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexWithDdl table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexWithDdl column");
						railsMigrationValidateTable(validation, table, "RemoveIndexWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexWithDdl column", args[1]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(ddlOptions)
						]);
					case "RemoveIndexIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexIfExists table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexIfExists column");
						railsMigrationValidateTable(validation, table, "RemoveIndexIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexIfExists column", args[1]);
						railsMigrationOperation(["remove_index :" + table + ", :" + columnName + ", if_exists: true"]);
					case "RemoveIndexIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexIfExistsWithDdl table");
						var columnName = railsMigrationSymbolArg(args[1], "RemoveIndexIfExistsWithDdl column");
						railsMigrationValidateTable(validation, table, "RemoveIndexIfExistsWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, columnName, "RemoveIndexIfExistsWithDdl column", args[1]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + ", :" + columnName + railsMigrationOptionSuffix(ddlOptions.concat(["if_exists: true"]))
						]);
					case "RemoveIndexExactly" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexExactly table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveIndexExactly columns");
						railsMigrationValidateTable(validation, table, "RemoveIndexExactly table", args[0]);
						for (column in columns)
							railsMigrationValidateColumn(validation, table, column, "RemoveIndexExactly column", args[1]);
						var restoration = railsMigrationIndexDslOptions(args[2], table, validation, allowConcurrentIndexes);
						var columnsRuby = "[" + [for (column in columns) ":" + column].join(", ") + "]";
						RailsMigrationSyntax.exactIndexRemoval(table, columnsRuby, restoration,
							RailsMigrationSafety.removalIfExists(args[3], "RemoveIndexExactly removal"));
					case "RemoveIndexByName" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByName table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByName name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByName table", args[0]);
						railsMigrationOperation(["remove_index :" + table + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveIndexByNameWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameWithDdl table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameWithDdl table", args[0]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexByNameWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix(["name: " + quoteRubyStringForCode(name)].concat(ddlOptions))
						]);
					case "RemoveIndexByNameIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameIfExists table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameIfExists table", args[0]);
						railsMigrationOperation([
							"remove_index :" + table + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "RemoveIndexByNameIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveIndexByNameIfExistsWithDdl table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveIndexByNameIfExistsWithDdl name");
						railsMigrationValidateTable(validation, table, "RemoveIndexByNameIfExistsWithDdl table", args[0]);
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveIndexByNameIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix(["name: " + quoteRubyStringForCode(name)].concat(ddlOptions)
								.concat(["if_exists: true"]))
						]);
					case "RemoveCompositeIndex" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndex table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndex columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndex table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndex column", args[1]);
						}
						railsMigrationOperation([
							"remove_index :" + table + ", column: [" + [for (column in columns) ":" + column].join(", ") + "]"
						]);
					case "RemoveCompositeIndexWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexWithDdl table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexWithDdl columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexWithDdl table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexWithDdl column", args[1]);
						}
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveCompositeIndexWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix((["column: [" + [for (column in columns) ":" + column].join(", ")
								+ "]"]).concat(ddlOptions))
						]);
					case "RemoveCompositeIndexIfExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexIfExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexIfExists columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexIfExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexIfExists column", args[1]);
						}
						railsMigrationOperation([
							"remove_index :" + table + ", column: [" + [for (column in columns) ":" + column].join(", ") + "], if_exists: true"
						]);
					case "RemoveCompositeIndexIfExistsWithDdl" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "RemoveCompositeIndexIfExistsWithDdl table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveCompositeIndexIfExistsWithDdl columns");
						railsMigrationValidateTable(validation, table, "RemoveCompositeIndexIfExistsWithDdl table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveCompositeIndexIfExistsWithDdl column", args[1]);
						}
						var ddlOptions = railsMigrationMysqlDdlOptions(args[2], "RemoveCompositeIndexIfExistsWithDdl options");
						railsMigrationOperation([
							"remove_index :" + table + railsMigrationOptionSuffix((["column: [" + [for (column in columns) ":" + column].join(", ")
								+ "]"]).concat(ddlOptions).concat(["if_exists: true"]))
						]);
					case "RenameIndex" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameIndex table");
						var from = railsMigrationSafeIdentifier(args[1], "RenameIndex from");
						var to = railsMigrationSafeIdentifier(args[2], "RenameIndex to");
						railsMigrationValidateTable(validation, table, "RenameIndex table", args[0]);
						railsMigrationOperation([
							"rename_index :" + table + ", " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to)
						]);
					case "AddReference" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddReference table");
						var name = railsMigrationSymbolArg(args[1], "AddReference name");
						railsMigrationValidateTable(validation, table, "AddReference table", args[0]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						var columnName = name + "_id";
						railsMigrationRegisterColumn(validation, table, columnName);
						railsMigrationOperation(["add_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options)]);
					case "AddReferenceIfNotExists" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddReferenceIfNotExists table");
						var name = railsMigrationSymbolArg(args[1], "AddReferenceIfNotExists name");
						railsMigrationValidateTable(validation, table, "AddReferenceIfNotExists table", args[0]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						var columnName = name + "_id";
						railsMigrationRegisterColumn(validation, table, columnName);
						railsMigrationOperation([
							"add_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options.concat(["if_not_exists: true"]))
						]);
					case "RemoveReference" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveReference", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveReference table");
						var name = railsMigrationSymbolArg(args[1], "RemoveReference name");
						railsMigrationValidateTable(validation, table, "RemoveReference table", args[0]);
						railsMigrationValidateColumn(validation, table, name + "_id", "RemoveReference column", args[1]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						railsMigrationOperation([
							"remove_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options)
						]);
					case "RemoveReferenceIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveReferenceIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveReferenceIfExists table");
						var name = railsMigrationSymbolArg(args[1], "RemoveReferenceIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveReferenceIfExists table", args[0]);
						railsMigrationValidateColumn(validation, table, name + "_id", "RemoveReferenceIfExists column", args[1]);
						var options = railsMigrationReferenceDslOptions(args[2]);
						railsMigrationOperation([
							"remove_reference :" + table + ", :" + name + railsMigrationOptionSuffix(options.concat(["if_exists: true"]))
						]);
					case "AddForeignKey" if (args.length == 3):
						var fromTable = railsMigrationSymbolArg(args[0], "AddForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "AddForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "AddForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "AddForeignKey toTable", args[1]);
						var options = railsMigrationForeignKeyDslOptions(args[2], validation, fromTable);
						railsMigrationOperation([
							"add_foreign_key :" + fromTable + ", :" + toTable + railsMigrationOptionSuffix(options)
						], [{fromTable: fromTable, toTable: toTable}]);
					case "ValidateForeignKey" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "ValidateForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "ValidateForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "ValidateForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "ValidateForeignKey toTable", args[1]);
						railsMigrationValidationOperation(["validate_foreign_key :" + fromTable + ", :" + toTable], allowIrreversible);
					case "ValidateForeignKeyByName" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "ValidateForeignKeyByName fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateForeignKeyByName name");
						railsMigrationValidateTable(validation, fromTable, "ValidateForeignKeyByName fromTable", args[0]);
						railsMigrationValidationOperation(["validate_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name)],
							allowIrreversible);
					case "RemoveForeignKey" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKey fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKey toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKey fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKey toTable", args[1]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", :" + toTable]);
					case "RemoveForeignKeyIfExists" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyIfExists fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKeyIfExists toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyIfExists fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKeyIfExists toTable", args[1]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", :" + toTable + ", if_exists: true"]);
					case "RemoveForeignKeyExactly" if (args.length == 4):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyExactly fromTable");
						var toTable = railsMigrationSymbolArg(args[1], "RemoveForeignKeyExactly toTable");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyExactly fromTable", args[0]);
						railsMigrationValidateTable(validation, toTable, "RemoveForeignKeyExactly toTable", args[1]);
						var restoration = railsMigrationForeignKeyDslOptions(args[2], validation, fromTable, false);
						RailsMigrationSyntax.exactForeignKeyRemoval(fromTable, toTable, restoration,
							RailsMigrationSafety.removalIfExists(args[3], "RemoveForeignKeyExactly removal"));
					case "RemoveForeignKeyByName" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyByName fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveForeignKeyByName name");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyByName fromTable", args[0]);
						railsMigrationOperation(["remove_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveForeignKeyByNameIfExists" if (args.length == 2):
						var fromTable = railsMigrationSymbolArg(args[0], "RemoveForeignKeyByNameIfExists fromTable");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveForeignKeyByNameIfExists name");
						railsMigrationValidateTable(validation, fromTable, "RemoveForeignKeyByNameIfExists fromTable", args[0]);
						railsMigrationOperation([
							"remove_foreign_key :" + fromTable + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "RenameColumn" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RenameColumn", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameColumn table");
						var from = railsMigrationSymbolArg(args[1], "RenameColumn from");
						var to = railsMigrationSymbolArg(args[2], "RenameColumn to");
						railsMigrationValidateTable(validation, table, "RenameColumn table", args[0]);
						railsMigrationValidateColumn(validation, table, from, "RenameColumn from", args[1]);
						railsMigrationRegisterColumn(validation, table, to);
						railsMigrationOperation(["rename_column :" + table + ", :" + from + ", :" + to]);
					case "RenameColumnWithDdl" if (args.length == 4):
						RailsMigrationSafety.requireExplicit("RenameColumnWithDdl", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RenameColumnWithDdl table");
						var from = railsMigrationSymbolArg(args[1], "RenameColumnWithDdl from");
						var to = railsMigrationSymbolArg(args[2], "RenameColumnWithDdl to");
						var ddlOptions = railsMigrationMysqlDdlOptions(args[3], "RenameColumnWithDdl options");
						railsMigrationValidateTable(validation, table, "RenameColumnWithDdl table", args[0]);
						railsMigrationValidateColumn(validation, table, from, "RenameColumnWithDdl from", args[1]);
						railsMigrationRegisterColumn(validation, table, to);
						railsMigrationOperation([
							"rename_column :" + table + ", :" + from + ", :" + to + railsMigrationOptionSuffix(ddlOptions)
						]);
					case "RenameTable" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RenameTable", allowIrreversible, expr);
						var from = railsMigrationSymbolArg(args[0], "RenameTable from");
						var to = railsMigrationSymbolArg(args[1], "RenameTable to");
						railsMigrationValidateTable(validation, from, "RenameTable from", args[0]);
						railsMigrationOperation(["rename_table :" + from + ", :" + to]);
					case "ChangeNull" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "ChangeNull table");
						var name = railsMigrationSymbolArg(args[1], "ChangeNull name");
						var nullable = typedBoolLiteral(args[2], "ChangeNull nullable");
						railsMigrationValidateTable(validation, table, "ChangeNull table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeNull name", args[1]);
						railsMigrationOperation([
							"change_column_null :" + table + ", :" + name + ", " + (nullable ? "true" : "false")
						]);
					case "ChangeNullWithDefault" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeNullWithDefault table");
						var name = railsMigrationSymbolArg(args[1], "ChangeNullWithDefault name");
						var nullable = typedBoolLiteral(args[2], "ChangeNullWithDefault nullable");
						var defaultValue = railsMigrationDefaultValue(args[3], "ChangeNullWithDefault defaultValue");
						railsMigrationValidateTable(validation, table, "ChangeNullWithDefault table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeNullWithDefault name", args[1]);
						railsMigrationOperation([
							"change_column_null :" + table + ", :" + name + ", " + (nullable ? "true" : "false") + ", " + defaultValue
						]);
					case "ChangeDefault" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeDefault table");
						var name = railsMigrationSymbolArg(args[1], "ChangeDefault name");
						var from = railsMigrationDefaultValue(args[2], "ChangeDefault from");
						var to = railsMigrationDefaultValue(args[3], "ChangeDefault to");
						railsMigrationValidateTable(validation, table, "ChangeDefault table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeDefault name", args[1]);
						railsMigrationOperation([
							"change_column_default :" + table + ", :" + name + ", from: " + from + ", to: " + to
						]);
					case "ChangeColumnComment" if (args.length == 4):
						var table = railsMigrationSymbolArg(args[0], "ChangeColumnComment table");
						var name = railsMigrationSymbolArg(args[1], "ChangeColumnComment name");
						var from = railsMigrationCommentValue(args[2], "ChangeColumnComment from");
						var to = railsMigrationCommentValue(args[3], "ChangeColumnComment to");
						railsMigrationValidateTable(validation, table, "ChangeColumnComment table", args[0]);
						railsMigrationValidateColumn(validation, table, name, "ChangeColumnComment name", args[1]);
						railsMigrationOperation([
							"change_column_comment :" + table + ", :" + name + ", from: " + from + ", to: " + to
						]);
					case "ChangeTableComment" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "ChangeTableComment table");
						var from = railsMigrationCommentValue(args[1], "ChangeTableComment from");
						var to = railsMigrationCommentValue(args[2], "ChangeTableComment to");
						railsMigrationValidateTable(validation, table, "ChangeTableComment table", args[0]);
						railsMigrationOperation(["change_table_comment :" + table + ", from: " + from + ", to: " + to]);
					case "AddTimestamps" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "AddTimestamps table");
						railsMigrationValidateTable(validation, table, "AddTimestamps table", args[0]);
						railsMigrationOperation([
							"add_timestamps :" + table + railsMigrationOptionSuffix(railsMigrationTimestampDslOptions(args[1]))
						]);
					case "AddTimestampsIfNotExists" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "AddTimestampsIfNotExists table");
						railsMigrationValidateTable(validation, table, "AddTimestampsIfNotExists table", args[0]);
						railsMigrationOperation([
							"add_timestamps :" + table + railsMigrationOptionSuffix(railsMigrationTimestampDslOptions(args[1]).concat(["if_not_exists: true"]))
						]);
					case "RemoveTimestamps" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "RemoveTimestamps table");
						railsMigrationValidateTable(validation, table, "RemoveTimestamps table", args[0]);
						railsMigrationOperation([
							"remove_timestamps :" + table + railsMigrationOptionSuffix(railsMigrationTimestampDslOptions(args[1]))
						]);
					case "AddCheckConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddCheckConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddCheckConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationCheckConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "AddCheckConstraint table", args[0]);
						railsMigrationOperation(["add_check_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "ValidateCheckConstraint" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ValidateCheckConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateCheckConstraint name");
						railsMigrationValidateTable(validation, table, "ValidateCheckConstraint table", args[0]);
						railsMigrationValidationOperation([
							"validate_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name)
						], allowIrreversible);
					case "ValidateConstraint" if (args.length == 2):
						var table = railsMigrationSymbolArg(args[0], "ValidateConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "ValidateConstraint name");
						railsMigrationValidateTable(validation, table, "ValidateConstraint table", args[0]);
						railsMigrationValidationOperation(["validate_constraint :" + table + ", " + quoteRubyStringForCode(name)], allowIrreversible);
					case "RemoveConstraint" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveConstraint name");
						railsMigrationValidateTable(validation, table, "RemoveConstraint table", args[0]);
						railsMigrationOperation(["remove_constraint :" + table + ", " + quoteRubyStringForCode(name)]);
					case "RemoveCheckConstraint" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveCheckConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveCheckConstraint table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveCheckConstraint name");
						railsMigrationValidateTable(validation, table, "RemoveCheckConstraint table", args[0]);
						railsMigrationOperation(["remove_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name)]);
					case "RemoveCheckConstraintIfExists" if (args.length == 2):
						RailsMigrationSafety.requireExplicit("RemoveCheckConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveCheckConstraintIfExists table");
						var name = railsMigrationSafeIdentifier(args[1], "RemoveCheckConstraintIfExists name");
						railsMigrationValidateTable(validation, table, "RemoveCheckConstraintIfExists table", args[0]);
						railsMigrationOperation([
							"remove_check_constraint :" + table + ", name: " + quoteRubyStringForCode(name) + ", if_exists: true"
						]);
					case "AddUniqueConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraint table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddUniqueConstraint columns");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraint table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddUniqueConstraint column", args[1]);
						}
						var options = railsMigrationUniqueConstraintDslOptions(args[2]);
						railsMigrationOperation(["add_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "AddUniqueConstraintIfNotExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddUniqueConstraintIfNotExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraintIfNotExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "AddUniqueConstraintIfNotExists columns");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraintIfNotExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "AddUniqueConstraintIfNotExists column", args[1]);
						}
						var info = railsMigrationUniqueConstraintDslInfo(args[2]);
						railsMigrationOperation(["unless unique_constraint_exists?(:" + table + ", name: " + quoteRubyStringForCode(info.name) + ")",
							"  add_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "AddUniqueConstraintUsingIndex" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddUniqueConstraintUsingIndex", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddUniqueConstraintUsingIndex table");
						var indexName = railsMigrationSafeIdentifier(args[1], "AddUniqueConstraintUsingIndex indexName");
						railsMigrationValidateTable(validation, table, "AddUniqueConstraintUsingIndex table", args[0]);
						var options = railsMigrationUniqueConstraintDslOptions(args[2]).concat(["using_index: " + quoteRubyStringForCode(indexName)]);
						railsMigrationOperation(["add_unique_constraint :" + table + railsMigrationOptionSuffix(options)]);
					case "RemoveUniqueConstraint" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveUniqueConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveUniqueConstraint table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveUniqueConstraint columns");
						railsMigrationValidateTable(validation, table, "RemoveUniqueConstraint table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveUniqueConstraint column", args[1]);
						}
						var options = railsMigrationUniqueConstraintDslOptions(args[2]);
						railsMigrationOperation(["remove_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)]);
					case "RemoveUniqueConstraintIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveUniqueConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveUniqueConstraintIfExists table");
						var columns = railsMigrationSymbolArrayArg(args[1], "RemoveUniqueConstraintIfExists columns");
						railsMigrationValidateTable(validation, table, "RemoveUniqueConstraintIfExists table", args[0]);
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "RemoveUniqueConstraintIfExists column", args[1]);
						}
						var info = railsMigrationUniqueConstraintDslInfo(args[2]);
						railsMigrationOperation(["if unique_constraint_exists?(:" + table + ", name: " + quoteRubyStringForCode(info.name) + ")",
							"  remove_unique_constraint :"
							+ table
							+ ", ["
							+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "AddExclusionConstraint" if (args.length == 3):
						var table = railsMigrationSymbolArg(args[0], "AddExclusionConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddExclusionConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationExclusionConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "AddExclusionConstraint table", args[0]);
						railsMigrationOperation(["add_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "AddExclusionConstraintIfNotExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("AddExclusionConstraintIfNotExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "AddExclusionConstraintIfNotExists table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration AddExclusionConstraintIfNotExists expression must be a non-empty literal string.", args[1].pos);
						}
						var info = railsMigrationExclusionConstraintDslInfo(args[2]);
						railsMigrationValidateTable(validation, table, "AddExclusionConstraintIfNotExists table", args[0]);
						railsMigrationOperation(["unless exclusion_constraint_exists?(:" + table + ", name: " + quoteRubyStringForCode(info.name) + ")",
							"  add_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "RemoveExclusionConstraint" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveExclusionConstraint", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveExclusionConstraint table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration RemoveExclusionConstraint expression must be a non-empty literal string.", args[1].pos);
						}
						var options = railsMigrationExclusionConstraintDslOptions(args[2]);
						railsMigrationValidateTable(validation, table, "RemoveExclusionConstraint table", args[0]);
						railsMigrationOperation(["remove_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(options)]);
					case "RemoveExclusionConstraintIfExists" if (args.length == 3):
						RailsMigrationSafety.requireExplicit("RemoveExclusionConstraintIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "RemoveExclusionConstraintIfExists table");
						var expression = typedStringLiteral(args[1]);
						if (expression == null || expression == "") {
							Context.error("@:railsMigration RemoveExclusionConstraintIfExists expression must be a non-empty literal string.", args[1].pos);
						}
						var info = railsMigrationExclusionConstraintDslInfo(args[2]);
						railsMigrationValidateTable(validation, table, "RemoveExclusionConstraintIfExists table", args[0]);
						railsMigrationOperation(["if exclusion_constraint_exists?(:" + table + ", name: " + quoteRubyStringForCode(info.name) + ")",
							"  remove_exclusion_constraint :"
							+ table
							+ ", "
							+ quoteRubyStringForCode(expression == null ? "" : expression)
							+ railsMigrationOptionSuffix(info.options),
							"end"
						]);
					case "DropTable" if (args.length == 1):
						RailsMigrationSafety.requireExplicit("DropTable", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DropTable table");
						railsMigrationValidateTable(validation, table, "DropTable table", args[0]);
						railsMigrationOperation(["drop_table :" + table]);
					case "DropTableIfExists" if (args.length == 1):
						RailsMigrationSafety.requireExplicit("DropTableIfExists", allowIrreversible, expr);
						var table = railsMigrationSymbolArg(args[0], "DropTableIfExists table");
						railsMigrationValidateTable(validation, table, "DropTableIfExists table", args[0]);
						railsMigrationOperation(["drop_table :" + table + ", if_exists: true"]);
					case "ExecuteSql" if (args.length == 2):
						railsMigrationUnsafeSqlOperation("ExecuteSql", args[0], args[1], expr);
					case "DataMigration" if (args.length == 2):
						railsMigrationUnsafeSqlOperation("DataMigration", args[0], args[1], expr);
					case "Irreversible" if (args.length == 1):
						var reason = RailsMigrationSafety.irreversibleReason(args[0], inReversibleDown, operationCount, expr);
						railsMigrationOperation(["raise ActiveRecord::IrreversibleMigration, " + quoteRubyStringForCode(reason)]);
					case "Reversible" if (args.length == 2):
						railsMigrationReversibleOperation(args[0], args[1], validation, allowConcurrentIndexes);
					case _:
						Context.error('@:railsMigration unsupported MigrationOperation ${field.name}.', expr.pos);
						railsMigrationOperation(["# unsupported RailsHx migration operation"]);
				}
			case _:
				Context.error("@:railsMigration operations must contain MigrationOperation enum values.", expr.pos);
				railsMigrationOperation(["# invalid RailsHx migration operation"]);
		}
	}

	static function railsMigrationCreateTableOperation(table:String, optionsExpr:TypedExpr,
			validation:Null<RailsMigrationValidationContext>):RailsMigrationOperationInfo {
		var bodyLines:Array<String> = [];
		var options:Array<String> = [];
		var timestamps = false;
		var hasIdOption = false;
		var hasIdType = false;
		var hasPrimaryKey = false;
		var hasPrimaryKeys = false;
		switch (unwrapTypedExpr(optionsExpr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							for (item in railsMigrationCreateTableItems(field.expr, table, validation)) {
								bodyLines.push("  " + item);
							}
						case "timestamps":
							timestamps = typedBoolLiteral(field.expr, "CreateTable timestamps");
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "CreateTable ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "id":
							hasIdOption = true;
							if (!typedBoolLiteral(field.expr, "CreateTable id")) {
								options.push("id: false");
							}
						case "idType":
							hasIdType = true;
							options.push("id: :" + railsMigrationPrimaryKeyType(field.expr, "CreateTable idType"));
						case "primaryKey":
							hasPrimaryKey = true;
							options.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "CreateTable primaryKey"));
						case "primaryKeys":
							hasPrimaryKeys = true;
							var keys = railsMigrationSymbolArrayArg(field.expr, "CreateTable primaryKeys");
							options.push("primary_key: [" + [for (key in keys) ":" + key].join(", ") + "]");
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "CreateTable comment")));
						case "temporary":
							if (typedBoolLiteral(field.expr, "CreateTable temporary")) {
								options.push("temporary: true");
							}
						case _:
							Context.error('@:railsMigration unknown CreateTable option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration CreateTable options must be an object literal.", optionsExpr.pos);
		}
		if (hasPrimaryKey && hasPrimaryKeys) {
			Context.error("@:railsMigration CreateTable options cannot include both primaryKey and primaryKeys.", optionsExpr.pos);
		}
		if (hasIdOption && hasIdType) {
			Context.error("@:railsMigration CreateTable options cannot include both id and idType.", optionsExpr.pos);
		}
		if (timestamps) {
			bodyLines.push("");
			bodyLines.push("  t.timestamps");
		}
		var lines = ["create_table :" + table + railsMigrationOptionSuffix(options) + " do |t|"];
		lines = lines.concat(bodyLines);
		lines.push("end");
		return railsMigrationOperation(lines);
	}

	static function railsMigrationChangeTableOperation(table:String, optionsExpr:TypedExpr, allowIrreversible:Bool,
			validation:Null<RailsMigrationValidationContext>):RailsMigrationOperationInfo {
		var bodyLines:Array<String> = [];
		var options:Array<String> = [];
		var hasBody = false;
		var hasTimestamps = false;
		var hasRemoveTimestamps = false;
		var validationOperationCount = 0;
		var foreignKeys:Array<RailsMigrationForeignKeyRef> = [];
		switch (unwrapTypedExpr(optionsExpr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							for (item in railsMigrationChangeTableItems(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeColumns":
							RailsMigrationSafety.requireExplicit("ChangeTable changeColumns", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableChangeColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeDefaults":
							for (item in railsMigrationChangeTableChangeDefaults(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "changeNulls":
							for (item in railsMigrationChangeTableChangeNulls(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "renameColumns":
							RailsMigrationSafety.requireExplicit("ChangeTable renameColumns", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRenameColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "renameIndexes":
							RailsMigrationSafety.requireExplicit("ChangeTable renameIndexes", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRenameIndexes(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "checkConstraints":
							for (item in railsMigrationChangeTableCheckConstraints(field.expr)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "validateCheckConstraints":
							for (name in railsMigrationSafeIdentifierArrayArg(field.expr, "ChangeTable validateCheckConstraints")) {
								bodyLines.push("  t.validate_check_constraint " + quoteRubyStringForCode(name));
								hasBody = true;
								validationOperationCount++;
							}
						case "validateConstraints":
							for (name in railsMigrationSafeIdentifierArrayArg(field.expr, "ChangeTable validateConstraints")) {
								bodyLines.push("  t.validate_constraint " + quoteRubyStringForCode(name));
								hasBody = true;
								validationOperationCount++;
							}
						case "foreignKeys":
							for (item in railsMigrationChangeTableForeignKeys(field.expr, table, validation)) {
								for (line in item.lines) {
									bodyLines.push("  " + line);
								}
								foreignKeys.push({fromTable: table, toTable: item.toTable});
								hasBody = true;
							}
						case "uniqueConstraints":
							for (item in railsMigrationChangeTableUniqueConstraints(field.expr, table, validation, "uniqueConstraints")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "uniqueConstraintsIfNotExists":
							RailsMigrationSafety.requireExplicit("ChangeTable uniqueConstraintsIfNotExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedUniqueConstraints(field.expr, table, validation, "uniqueConstraintsIfNotExists",
								"unless", "t.unique_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "exclusionConstraints":
							for (item in railsMigrationChangeTableExclusionConstraints(field.expr, "exclusionConstraints", "t.exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "exclusionConstraintsIfNotExists":
							RailsMigrationSafety.requireExplicit("ChangeTable exclusionConstraintsIfNotExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedExclusionConstraints(field.expr, "exclusionConstraintsIfNotExists", "unless",
								"t.exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeCheckConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeCheckConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveCheckConstraints(field.expr)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeColumns":
							for (item in railsMigrationChangeTableRemoveColumns(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeForeignKeys":
							RailsMigrationSafety.requireExplicit("ChangeTable removeForeignKeys", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveForeignKeys(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeReferences":
							RailsMigrationSafety.requireExplicit("ChangeTable removeReferences", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveReferences(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeUniqueConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeUniqueConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableRemoveUniqueConstraints(field.expr, table, validation)) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeUniqueConstraintsIfExists":
							RailsMigrationSafety.requireExplicit("ChangeTable removeUniqueConstraintsIfExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedUniqueConstraints(field.expr, table, validation, "removeUniqueConstraintsIfExists",
								"if", "t.remove_unique_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeExclusionConstraints":
							RailsMigrationSafety.requireExplicit("ChangeTable removeExclusionConstraints", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableExclusionConstraints(field.expr, "removeExclusionConstraints",
								"t.remove_exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeExclusionConstraintsIfExists":
							RailsMigrationSafety.requireExplicit("ChangeTable removeExclusionConstraintsIfExists", allowIrreversible, field.expr);
							for (item in railsMigrationChangeTableGuardedExclusionConstraints(field.expr, "removeExclusionConstraintsIfExists", "if",
								"t.remove_exclusion_constraint")) {
								bodyLines.push("  " + item);
								hasBody = true;
							}
						case "removeIndexes":
							for (item in railsMigrationChangeTableRemoveIndexes(field.expr, table, validation)) {
								for (line in item) {
									bodyLines.push("  " + line);
								}
								hasBody = true;
							}
						case "bulk":
							if (typedBoolLiteral(field.expr, "ChangeTable bulk")) {
								options.push("bulk: true");
							}
						case "timestamps":
							hasTimestamps = true;
							bodyLines.push("  t.timestamps" + railsMigrationCommandOptionSuffix(railsMigrationTimestampDslOptions(field.expr)));
							hasBody = true;
						case "removeTimestamps":
							hasRemoveTimestamps = true;
							bodyLines.push("  t.remove_timestamps" + railsMigrationCommandOptionSuffix(railsMigrationTimestampDslOptions(field.expr)));
							hasBody = true;
						case _:
							Context.error('@:railsMigration unknown ChangeTable option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable options must be an object literal.", optionsExpr.pos);
		}
		if (!hasBody) {
			Context.error("@:railsMigration ChangeTable requires at least one typed column/default/null change, column/index rename, constraint, column/reference/index item, typed removal, or timestamp operation.",
				optionsExpr.pos);
		}
		if (hasTimestamps && hasRemoveTimestamps) {
			Context.error("@:railsMigration ChangeTable cannot include both timestamps and removeTimestamps.", optionsExpr.pos);
		}
		RailsMigrationSafety.rejectMixedChangeTable(validationOperationCount, bodyLines.length, optionsExpr);
		var lines = ["change_table :" + table + railsMigrationOptionSuffix(options) + " do |t|"];
		lines = lines.concat(bodyLines);
		lines.push("end");
		return validationOperationCount > 0 ? railsMigrationValidationOperation(lines, allowIrreversible,
			foreignKeys) : railsMigrationOperation(lines, foreignKeys);
	}

	static function railsMigrationChangeTableChangeColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeColumn(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeColumns must be an Array<ChangeTableChangeColumn> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeColumn(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var columnExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "column":
							columnExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable changeColumns option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeColumns entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeColumns entry requires name.", expr.pos);
			return "t.change :invalid, :string";
		}
		if (columnExpr == null) {
			Context.error("@:railsMigration ChangeTable changeColumns entry requires column.", expr.pos);
			return "t.change :invalid, :string";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeColumns name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeColumns name", nameExpr);
		var column = railsMigrationColumnDsl(columnExpr, "ChangeTable changeColumns column");
		return "t.change :" + name + ", :" + column.type + railsMigrationOptionSuffix(column.options);
	}

	static function railsMigrationChangeTableChangeDefaults(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeDefault(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeDefaults must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeDefaults must be an Array<ChangeTableChangeDefault> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeDefault(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable changeDefaults option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeDefaults entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires name.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires from.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable changeDefaults entry requires to.", expr.pos);
			return "t.change_default :invalid, from: nil, to: nil";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeDefaults name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeDefaults name", nameExpr);
		var from = railsMigrationDefaultValue(fromExpr, "ChangeTable changeDefaults from");
		var to = railsMigrationDefaultValue(toExpr, "ChangeTable changeDefaults to");
		return "t.change_default :" + name + ", from: " + from + ", to: " + to;
	}

	static function railsMigrationChangeTableChangeNulls(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableChangeNull(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable changeNulls must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable changeNulls must be an Array<ChangeTableChangeNull> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableChangeNull(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var nullableExpr:Null<TypedExpr> = null;
		var defaultValueExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "nullable":
							nullableExpr = field.expr;
						case "defaultValue":
							defaultValueExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable changeNulls option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable changeNulls entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable changeNulls entry requires name.", expr.pos);
			return "t.change_null :invalid, true";
		}
		if (nullableExpr == null) {
			Context.error("@:railsMigration ChangeTable changeNulls entry requires nullable.", expr.pos);
			return "t.change_null :invalid, true";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable changeNulls name");
		railsMigrationValidateColumn(validation, table, name, "ChangeTable changeNulls name", nameExpr);
		var nullable = typedBoolLiteral(nullableExpr, "ChangeTable changeNulls nullable");
		var line = "t.change_null :" + name + ", " + (nullable ? "true" : "false");
		if (defaultValueExpr != null) {
			line += ", " + railsMigrationDefaultValue(defaultValueExpr, "ChangeTable changeNulls defaultValue");
		}
		return line;
	}

	static function railsMigrationChangeTableRenameColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRenameColumn(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable renameColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable renameColumns must be an Array<ChangeTableRenameColumn> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRenameColumn(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable renameColumns option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable renameColumns entries must be object literals.", expr.pos);
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable renameColumns entry requires from.", expr.pos);
			return "t.rename :invalid, :invalid";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable renameColumns entry requires to.", expr.pos);
			return "t.rename :invalid, :invalid";
		}
		var from = railsMigrationSymbolArg(fromExpr, "ChangeTable renameColumns from");
		var to = railsMigrationSymbolArg(toExpr, "ChangeTable renameColumns to");
		railsMigrationValidateColumn(validation, table, from, "ChangeTable renameColumns from", fromExpr);
		return "t.rename :" + from + ", :" + to;
	}

	static function railsMigrationChangeTableRenameIndexes(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRenameIndex(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable renameIndexes must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable renameIndexes must be an Array<ChangeTableRenameIndex> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRenameIndex(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var fromExpr:Null<TypedExpr> = null;
		var toExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "from":
							fromExpr = field.expr;
						case "to":
							toExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable renameIndexes option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable renameIndexes entries must be object literals.", expr.pos);
		}
		if (fromExpr == null) {
			Context.error("@:railsMigration ChangeTable renameIndexes entry requires from.", expr.pos);
			return "t.rename_index \"invalid\", \"invalid\"";
		}
		if (toExpr == null) {
			Context.error("@:railsMigration ChangeTable renameIndexes entry requires to.", expr.pos);
			return "t.rename_index \"invalid\", \"invalid\"";
		}
		var from = railsMigrationSafeIdentifier(fromExpr, "ChangeTable renameIndexes from");
		var to = railsMigrationSafeIdentifier(toExpr, "ChangeTable renameIndexes to");
		return "t.rename_index " + quoteRubyStringForCode(from) + ", " + quoteRubyStringForCode(to);
	}

	static function railsMigrationChangeTableCheckConstraints(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableCheckConstraint(value));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable checkConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable checkConstraints must be an Array<ChangeTableCheckConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableCheckConstraint(expr:TypedExpr):String {
		var expressionExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "expression":
							expressionExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable checkConstraints option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable checkConstraints entries must be object literals.", expr.pos);
		}
		if (expressionExpr == null) {
			Context.error("@:railsMigration ChangeTable checkConstraints entry requires expression.", expr.pos);
			return "t.check_constraint \"\"";
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable checkConstraints entry requires options.", expr.pos);
			return "t.check_constraint \"\"";
		}
		var expression = typedStringLiteral(expressionExpr);
		if (expression == null || expression == "") {
			Context.error("@:railsMigration ChangeTable checkConstraints expression must be a non-empty literal string.", expressionExpr.pos);
		}
		return "t.check_constraint "
			+ quoteRubyStringForCode(expression == null ? "" : expression)
			+ railsMigrationOptionSuffix(railsMigrationCheckConstraintDslOptions(optionsExpr));
	}

	static function railsMigrationChangeTableForeignKeys(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<{lines:Array<String>, toTable:String}> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<{lines:Array<String>, toTable:String}> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableForeignKey(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable foreignKeys must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable foreignKeys must be an Array<ChangeTableForeignKey> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableForeignKey(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):{lines:Array<String>, toTable:String} {
		var toTableExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "toTable":
							toTableExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable foreignKeys option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable foreignKeys entries must be object literals.", expr.pos);
		}
		if (toTableExpr == null) {
			Context.error("@:railsMigration ChangeTable foreignKeys entry requires toTable.", expr.pos);
			return {lines: ["t.foreign_key :invalid"], toTable: "invalid"};
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable foreignKeys entry requires options.", expr.pos);
			return {lines: ["t.foreign_key :invalid"], toTable: "invalid"};
		}
		var toTable = railsMigrationSymbolArg(toTableExpr, "ChangeTable foreignKeys toTable");
		railsMigrationValidateTable(validation, toTable, "ChangeTable foreignKeys toTable", toTableExpr);
		var info = railsMigrationForeignKeyDslInfo(optionsExpr, validation, table);
		var commandOptions = [for (option in info.options) if (option != "if_not_exists: true") option];
		var command = "t.foreign_key :" + toTable + railsMigrationOptionSuffix(commandOptions);
		if (info.ifNotExists) {
			return {
				lines: [
					"unless t.foreign_key_exists?(:" + toTable + railsMigrationOptionSuffix(commandOptions) + ")",
					"  " + command,
					"end"
				],
				toTable: toTable
			};
		}
		return {
			lines: [command],
			toTable: toTable
		};
	}

	static function railsMigrationChangeTableUniqueConstraints(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableUniqueConstraint(value, table, validation, fieldName, "t.unique_constraint"));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableUniqueConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableUniqueConstraint(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, command:String):String {
		return railsMigrationChangeTableUniqueConstraintInfo(expr, table, validation, fieldName, command).line;
	}

	static function railsMigrationChangeTableUniqueConstraintInfo(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, command:String):{
		name:String,
		line:String
	} {
		var columnsExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable $fieldName option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName entries must be object literals.', expr.pos);
		}
		if (columnsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires columns.', expr.pos);
			return {name: "invalid", line: command + " [:invalid]"};
		}
		if (optionsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires options.', expr.pos);
			return {name: "invalid", line: command + " [:invalid]"};
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable " + fieldName + " columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable " + fieldName + " column", columnsExpr);
		}
		var info = railsMigrationUniqueConstraintDslInfo(optionsExpr);
		return {
			name: info.name,
			line: command + " [" + [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(info.options)
		};
	}

	static function railsMigrationChangeTableGuardedUniqueConstraints(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>,
			fieldName:String, guard:String, command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var item = railsMigrationChangeTableUniqueConstraintInfo(value, table, validation, fieldName, command);
					out.push(guard + " t.unique_constraint_exists?(name: " + quoteRubyStringForCode(item.name) + ")");
					out.push("  " + item.line);
					out.push("end");
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableUniqueConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableExclusionConstraints(expr:TypedExpr, fieldName:String, command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableExclusionConstraint(value, fieldName, command));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableExclusionConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableExclusionConstraint(expr:TypedExpr, fieldName:String, command:String):String {
		return railsMigrationChangeTableExclusionConstraintInfo(expr, fieldName, command).line;
	}

	static function railsMigrationChangeTableExclusionConstraintInfo(expr:TypedExpr, fieldName:String, command:String):{name:String, line:String} {
		var expressionExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "expression":
							expressionExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable $fieldName option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName entries must be object literals.', expr.pos);
		}
		if (expressionExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires expression.', expr.pos);
			return {name: "invalid", line: command + " \"\""};
		}
		if (optionsExpr == null) {
			Context.error('@:railsMigration ChangeTable $fieldName entry requires options.', expr.pos);
			return {name: "invalid", line: command + " \"\""};
		}
		var expression = typedStringLiteral(expressionExpr);
		if (expression == null || expression == "") {
			Context.error('@:railsMigration ChangeTable $fieldName expression must be a non-empty literal string.', expressionExpr.pos);
		}
		var info = railsMigrationExclusionConstraintDslInfo(optionsExpr);
		return {name: info.name,
			line: command
			+ " "
			+ quoteRubyStringForCode(expression == null ? "" : expression)
			+ railsMigrationOptionSuffix(info.options)};
	}

	static function railsMigrationChangeTableGuardedExclusionConstraints(expr:TypedExpr, fieldName:String, guard:String, command:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var item = railsMigrationChangeTableExclusionConstraintInfo(value, fieldName, command);
					out.push(guard + " t.exclusion_constraint_exists?(name: " + quoteRubyStringForCode(item.name) + ")");
					out.push("  " + item.line);
					out.push("end");
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ChangeTable $fieldName must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ChangeTable $fieldName must be an Array<ChangeTableExclusionConstraint> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveCheckConstraints(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveCheckConstraint(value));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeCheckConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeCheckConstraints must be an Array<ChangeTableRemoveCheckConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveCheckConstraint(expr:TypedExpr):String {
		var nameExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "ifExists":
							if (typedBoolLiteral(field.expr, "ChangeTable removeCheckConstraints ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error('@:railsMigration unknown ChangeTable removeCheckConstraints option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeCheckConstraints entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable removeCheckConstraints entry requires name.", expr.pos);
			return "t.remove_check_constraint name: \"invalid\"";
		}
		var name = railsMigrationSafeIdentifier(nameExpr, "ChangeTable removeCheckConstraints name");
		return "t.remove_check_constraint name: " + quoteRubyStringForCode(name) + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveColumns(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationChangeTableRemoveColumnsItem(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeColumns must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeColumns must be an Array<ChangeTableRemoveColumns> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveColumnsItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		var columnsExpr:Null<TypedExpr> = null;
		var columnExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "column":
							columnExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable removeColumns option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeColumns entries must be object literals.", expr.pos);
		}
		if (columnsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeColumns entry requires columns.", expr.pos);
			return [];
		}
		if (columnExpr == null) {
			Context.error("@:railsMigration ChangeTable removeColumns entry requires column.", expr.pos);
			return [];
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable removeColumns columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable removeColumns column", columnsExpr);
		}
		var column = railsMigrationColumnDsl(columnExpr, "ChangeTable removeColumns column");
		return [
			"t.remove " + [for (columnName in columns) ":" + columnName].join(", ") +
				railsMigrationOptionSuffix(["type: :" + column.type].concat(column.options))
		];
	}

	static function railsMigrationChangeTableRemoveForeignKeys(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveForeignKey(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeForeignKeys must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeForeignKeys must be an Array<ChangeTableRemoveForeignKey> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveForeignKey(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var toTableExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		var hasSelector = false;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "toTable":
							toTableExpr = field.expr;
							hasSelector = true;
						case "column":
							var column = railsMigrationSymbolArg(field.expr, "ChangeTable removeForeignKeys column");
							railsMigrationValidateColumn(validation, table, column, "ChangeTable removeForeignKeys column", field.expr);
							options.push("column: :" + column);
							hasSelector = true;
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ChangeTable removeForeignKeys name")));
							hasSelector = true;
						case _:
							Context.error('@:railsMigration unknown ChangeTable removeForeignKeys option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeForeignKeys entries must be object literals.", expr.pos);
		}
		if (!hasSelector) {
			Context.error("@:railsMigration ChangeTable removeForeignKeys entry requires toTable, column, or name.", expr.pos);
			return "t.remove_foreign_key :invalid";
		}
		var line = "t.remove_foreign_key";
		if (toTableExpr != null) {
			var toTable = railsMigrationSymbolArg(toTableExpr, "ChangeTable removeForeignKeys toTable");
			railsMigrationValidateTable(validation, toTable, "ChangeTable removeForeignKeys toTable", toTableExpr);
			line += " :" + toTable;
		}
		return line + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveUniqueConstraints(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableUniqueConstraint(value, table, validation, "removeUniqueConstraints", "t.remove_unique_constraint"));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeUniqueConstraints must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeUniqueConstraints must be an Array<ChangeTableUniqueConstraint> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveReferences(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveReference(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeReferences must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeReferences must be an Array<ChangeTableRemoveReference> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveReference(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):String {
		var nameExpr:Null<TypedExpr> = null;
		var optionsExpr:Null<TypedExpr> = null;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "name":
							nameExpr = field.expr;
						case "options":
							optionsExpr = field.expr;
						case _:
							Context.error('@:railsMigration unknown ChangeTable removeReferences option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeReferences entries must be object literals.", expr.pos);
		}
		if (nameExpr == null) {
			Context.error("@:railsMigration ChangeTable removeReferences entry requires name.", expr.pos);
			return "t.remove_references :invalid";
		}
		if (optionsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeReferences entry requires options.", expr.pos);
			return "t.remove_references :invalid";
		}
		var name = railsMigrationSymbolArg(nameExpr, "ChangeTable removeReferences name");
		railsMigrationValidateColumn(validation, table, name + "_id", "ChangeTable removeReferences column", nameExpr);
		var options = railsMigrationReferenceDslOptions(optionsExpr);
		return "t.remove_references :" + name + railsMigrationOptionSuffix(options);
	}

	static function railsMigrationChangeTableRemoveIndexes(expr:TypedExpr, table:String,
			validation:Null<RailsMigrationValidationContext>):Array<Array<String>> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<Array<String>> = [];
				for (value in values) {
					out.push(railsMigrationChangeTableRemoveIndex(value, table, validation));
				}
				if (out.length == 0) {
					Context.error("@:railsMigration ChangeTable removeIndexes must not be empty.", expr.pos);
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable removeIndexes must be an Array<ChangeTableRemoveIndex> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableRemoveIndex(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		var columnsExpr:Null<TypedExpr> = null;
		var options:Array<String> = [];
		var ifExists = false;
		switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "columns":
							columnsExpr = field.expr;
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ChangeTable removeIndexes name")));
						case "ifExists":
							if (typedBoolLiteral(field.expr, "ChangeTable removeIndexes ifExists")) {
								ifExists = true;
							}
						case "algorithm":
							options.push("algorithm: :" + railsMigrationMysqlDdlAlgorithm(field.expr, "ChangeTable removeIndexes algorithm"));
						case "lock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, "ChangeTable removeIndexes lock"));
						case _:
							Context.error('@:railsMigration unknown ChangeTable removeIndexes option ${field.name}.', field.expr.pos);
					}
				}
			case _:
				Context.error("@:railsMigration ChangeTable removeIndexes entries must be object literals.", expr.pos);
		}
		if (columnsExpr == null) {
			Context.error("@:railsMigration ChangeTable removeIndexes entry requires columns.", expr.pos);
			return ["t.remove_index :invalid"];
		}
		var columns = railsMigrationSymbolArrayArg(columnsExpr, "ChangeTable removeIndexes columns");
		for (columnName in columns) {
			railsMigrationValidateColumn(validation, table, columnName, "ChangeTable removeIndexes column", columnsExpr);
		}
		var guardOptions = [
			for (option in options)
				if (!StringTools.startsWith(option, "algorithm: ") && !StringTools.startsWith(option, "lock: ")) option
		];
		var guard = columns.length == 1 ? "t.index_exists?(:" + columns[0] + railsMigrationOptionSuffix(guardOptions) + ")" : "t.index_exists?(["
			+ [for (column in columns) ":" + column].join(", ")
				+ "]"
				+ railsMigrationOptionSuffix(guardOptions)
				+ ")";
		var command = columns.length == 1 ? "t.remove_index :" + columns[0] + railsMigrationOptionSuffix(options) : "t.remove_index column: ["
			+ [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options);
		if (ifExists) {
			return ["if " + guard, "  " + command, "end"];
		}
		return [command];
	}

	static function railsMigrationPrimaryKeyType(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				switch (field.name) {
					case "BigIntPrimaryKey": "bigint";
					case "IntegerPrimaryKey": "integer";
					case "UuidPrimaryKey": "uuid";
					case "StringPrimaryKey": "string";
					case _:
						Context.error('@:railsMigration unsupported PrimaryKeyType ${field.name} for $label.', expr.pos);
						"bigint";
				}
			case _:
				Context.error('@:railsMigration $label expects a PrimaryKeyType enum value.', expr.pos);
				"bigint";
		}
	}

	static function railsMigrationCreateTableItems(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationCreateTableItem(value, table, validation));
				}
				out;
			case _:
				Context.error("@:railsMigration CreateTable columns must be an Array<CreateTableItem> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationCreateTableItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				switch (field.name) {
					case "Column" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "CreateTable Column name");
						var column = railsMigrationColumnDsl(args[1]);
						railsMigrationRegisterColumn(validation, table, name);
						["t." + column.type + " :" + name + railsMigrationOptionSuffix(column.options)];
					case "Reference" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "CreateTable Reference name");
						railsMigrationRegisterColumn(validation, table, name + "_id");
						[
							"t.references :" + name + railsMigrationOptionSuffix(railsMigrationReferenceDslOptions(args[1]))
						];
					case "Index" if (args.length == 2):
						var columns = railsMigrationSymbolArrayArg(args[0], "CreateTable Index columns");
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "CreateTable Index column", args[0]);
						}
						var options = railsMigrationIndexDslOptions(args[1], table, validation, false);
						[
							"t.index [" + [for (column in columns) ":" + column].join(", ") + "]" + railsMigrationOptionSuffix(options)
						];
					case _:
						Context.error('@:railsMigration unsupported CreateTableItem ${field.name}.', expr.pos);
						["# unsupported RailsHx create table item"];
				}
			case _:
				Context.error("@:railsMigration CreateTable columns must contain CreateTableItem enum values.", expr.pos);
				["# invalid RailsHx create table item"];
		}
	}

	static function railsMigrationChangeTableItems(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out = out.concat(railsMigrationChangeTableItem(value, table, validation));
				}
				out;
			case _:
				Context.error("@:railsMigration ChangeTable columns must be an Array<CreateTableItem> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationChangeTableItem(expr:TypedExpr, table:String, validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				switch (field.name) {
					case "Column" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "ChangeTable Column name");
						var column = railsMigrationColumnDsl(args[1]);
						railsMigrationRegisterColumn(validation, table, name);
						["t." + column.type + " :" + name + railsMigrationOptionSuffix(column.options)];
					case "Reference" if (args.length == 2):
						var name = railsMigrationSymbolArg(args[0], "ChangeTable Reference name");
						railsMigrationRegisterColumn(validation, table, name + "_id");
						[
							"t.references :" + name + railsMigrationOptionSuffix(railsMigrationReferenceDslOptions(args[1]))
						];
					case "Index" if (args.length == 2):
						var columns = railsMigrationSymbolArrayArg(args[0], "ChangeTable Index columns");
						for (columnName in columns) {
							railsMigrationValidateColumn(validation, table, columnName, "ChangeTable Index column", args[0]);
						}
						var info = railsMigrationIndexDslInfo(args[1], table, validation, false);
						var commandOptions = [for (option in info.options) if (option != "if_not_exists: true") option];
						var columnArg = "[" + [for (column in columns) ":" + column].join(", ") + "]";
						var command = "t.index " + columnArg + railsMigrationOptionSuffix(commandOptions);
						if (info.ifNotExists) {
							var guard = info.name != null ? "t.index_exists?(name: " + quoteRubyStringForCode(info.name) + ")" : "t.index_exists?("
								+ columnArg
								+ ")";
								["unless " + guard, "  " + command, "end"];
						} else {
							[command];
						}
					case _:
						Context.error('@:railsMigration unsupported ChangeTable columns item ${field.name}.', expr.pos);
						["# unsupported RailsHx change table item"];
				}
			case _:
				Context.error("@:railsMigration ChangeTable columns must contain CreateTableItem enum values.", expr.pos);
				["# invalid RailsHx change table item"];
		}
	}

	static function railsMigrationUnsafeSqlOperation(label:String, upExpr:TypedExpr, downExpr:TypedExpr, callExpr:TypedExpr):RailsMigrationOperationInfo {
		var up = typedStringLiteral(upExpr);
		var down = typedStringLiteral(downExpr);
		if (up == null || up == "" || down == null || down == "") {
			Context.error('@:railsMigration $label expects non-empty literal up and rollback SQL strings.', callExpr.pos);
		}
		return railsMigrationOperation([
			"reversible do |dir|",
			"  dir.up do",
			"    execute " + quoteRubyStringForCode(up == null ? "" : up),
			"  end",
			"  dir.down do",
			"    execute " + quoteRubyStringForCode(down == null ? "" : down),
			"  end",
			"end"
		]);
	}

	static function railsMigrationValidateTable(validation:Null<RailsMigrationValidationContext>, table:String, label:String, expr:TypedExpr):Bool {
		if (validation == null || validation.columnsByTable.exists(table) || validation.externalTables.exists(table)) {
			return true;
		}
		if (validation.strictTables) {
			Context.error('@:railsMigration ${label} references unknown table "$table". Add the model to knownModels/models or list the Rails-owned table in externalTables.',
				expr.pos);
		}
		return false;
	}

	static function railsMigrationValidateColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String, label:String,
			expr:TypedExpr):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var columns = validation.columnsByTable.get(table);
		if (columns != null && !columns.exists(column)) {
			Context.error('@:railsMigration ${label} references unknown column "$column" on table "$table". Add/update known model metadata or list the table in externalTables if Rails owns it.',
				expr.pos);
		}
	}

	static function railsMigrationValidateNewColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String, label:String,
			expr:TypedExpr):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var snapshotColumns = validation.snapshotColumnsByTable.get(table);
		if (snapshotColumns != null && snapshotColumns.exists(column)) {
			Context.error('@:railsMigration ${label} references column "$column" already emitted by this migration snapshot on table "$table". Use ChangeColumn for existing same-snapshot columns.',
				expr.pos);
		}
	}

	static function railsMigrationRegisterColumn(validation:Null<RailsMigrationValidationContext>, table:String, column:String):Void {
		if (validation == null || validation.externalTables.exists(table)) {
			return;
		}
		var columns = validation.columnsByTable.get(table);
		if (columns == null) {
			columns = [];
			validation.columnsByTable.set(table, columns);
		}
		if (columns != null) {
			columns.set(column, true);
		}
		var snapshotColumns = validation.snapshotColumnsByTable.get(table);
		if (snapshotColumns == null) {
			snapshotColumns = [];
			validation.snapshotColumnsByTable.set(table, snapshotColumns);
		}
		if (snapshotColumns != null) {
			snapshotColumns.set(column, true);
		}
	}

	static function railsMigrationOperation(lines:Array<String>, ?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		return {lines: lines, foreignKeys: foreignKeys == null ? [] : foreignKeys};
	}

	static function railsMigrationUpOnlyOperation(lines:Array<String>, ?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		var out = ["reversible do |dir|", "  dir.up do"];
		for (line in lines) {
			out.push("    " + line);
		}
		out.push("  end");
		out.push("end");
		return railsMigrationOperation(out, foreignKeys);
	}

	static function railsMigrationValidationOperation(lines:Array<String>, inExplicitReversible:Bool,
			?foreignKeys:Array<RailsMigrationForeignKeyRef>):RailsMigrationOperationInfo {
		return inExplicitReversible ? railsMigrationOperation(lines, foreignKeys) : railsMigrationUpOnlyOperation(lines, foreignKeys);
	}

	static function railsMigrationReversibleOperation(upExpr:TypedExpr, downExpr:TypedExpr, validation:Null<RailsMigrationValidationContext>,
			allowConcurrentIndexes:Bool):RailsMigrationOperationInfo {
		var up = railsMigrationOperationArray(upExpr, "@:railsMigration Reversible up", true, validation, allowConcurrentIndexes);
		var down = railsMigrationOperationArray(downExpr, "@:railsMigration Reversible down", true, validation, allowConcurrentIndexes, true);
		return RailsMigrationSyntax.reversible(up, down);
	}

	static function railsMigrationColumnDsl(expr:TypedExpr, ?label:String = "AddColumn"):{type:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args) if (args.length == 1):
				var type = switch (field.name) {
					case "StringColumn": "string";
					case "TextColumn": "text";
					case "IntegerColumn": "integer";
					case "BooleanColumn": "boolean";
					case "FloatColumn": "float";
					case "DecimalColumn": "decimal";
					case "DateColumn": "date";
					case "DateTimeColumn": "datetime";
					case "TimeColumn": "time";
					case "BinaryColumn": "binary";
					case "JsonColumn": "json";
					case "JsonbColumn": "jsonb";
					case _:
						Context.error('@:railsMigration unsupported MigrationColumn ${field.name}.', expr.pos);
						"string";
				}
				{type: type, options: railsMigrationColumnDslOptions(args[0])};
			case _:
				Context.error('@:railsMigration ${label} expects a MigrationColumn enum value.', expr.pos);
				{type: "string", options: []};
		}
	}

	static function railsMigrationColumnDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							var value = typedBoolLiteral(field.expr, "MigrationColumn nullable");
							if (!value) {
								options.push("null: false");
							}
						case "defaultValue":
							options.push("default: " + typedMigrationLiteralCode(field.expr));
						case "limit":
							options.push("limit: " + typedPositiveIntLiteral(field.expr, "MigrationColumn limit"));
						case "precision":
							options.push("precision: " + typedPositiveIntLiteral(field.expr, "MigrationColumn precision"));
						case "scale":
							options.push("scale: " + typedNonNegativeIntLiteral(field.expr, "MigrationColumn scale"));
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "MigrationColumn comment")));
						case _:
							Context.error('@:railsMigration unknown MigrationColumn option ${field.name}.', field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration MigrationColumn options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationMysqlDdlOptions(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "algorithm":
							options.push("algorithm: :" + railsMigrationMysqlDdlAlgorithm(field.expr, label + " algorithm"));
						case "lock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, label + " lock"));
						case _:
							Context.error('@:railsMigration unknown $label option ${field.name}.', field.expr.pos);
					}
				}
				options;
			case _:
				Context.error('@:railsMigration $label must be an object literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationMysqlDdlAlgorithm(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationMysqlDdlAlgorithmName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationMysqlDdlAlgorithmName(field.name, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be a MysqlDdlAlgorithm enum value.', expr.pos);
				"default";
		}
	}

	static function railsMigrationMysqlDdlAlgorithmName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "DdlDefault": "default";
			case "DdlCopy": "copy";
			case "DdlInplace": "inplace";
			case "DdlInstant": "instant";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"default";
		}
	}

	static function railsMigrationIndexDslOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>,
			?allowConcurrentIndexes:Bool = false):Array<String> {
		return railsMigrationIndexDslInfo(expr, table, validation, allowConcurrentIndexes).options;
	}

	static function railsMigrationIndexDslInfo(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>,
			?allowConcurrentIndexes:Bool = false):{
		options:Array<String>,
		name:Null<String>,
		ifNotExists:Bool
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				var ifNotExists = false;
				var hasLengthOption = false;
				var hasOpclassOption = false;
				for (field in fields) {
					switch (field.name) {
						case "unique":
							if (typedBoolLiteral(field.expr, "MigrationIndex unique")) {
								options.push("unique: true");
							}
						case "name":
							name = railsMigrationSafeIdentifier(field.expr, "MigrationIndex name");
							options.push("name: " + quoteRubyStringForCode(name));
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "MigrationIndex ifNotExists")) {
								ifNotExists = true;
								options.push("if_not_exists: true");
							}
						case "usingMethod":
							options.push("using: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex usingMethod"));
						case "indexType":
							options.push("type: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex indexType"));
						case "indexAlgorithm":
							options.push("algorithm: :" + railsMigrationIndexAlgorithm(field.expr, "MigrationIndex indexAlgorithm", allowConcurrentIndexes));
						case "indexLock":
							options.push("lock: :" + railsMigrationIndexLock(field.expr, "MigrationIndex indexLock"));
						case "length":
							if (hasLengthOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine length and lengths.", field.expr.pos);
							}
							hasLengthOption = true;
							options.push("length: " + typedPositiveIntLiteral(field.expr, "MigrationIndex length"));
						case "lengths":
							if (hasLengthOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine length and lengths.", field.expr.pos);
							}
							hasLengthOption = true;
							options.push("length: {" + railsMigrationIndexLengthOptions(field.expr, table, validation).join(", ") + "}");
						case "opclass":
							if (hasOpclassOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine opclass and opclasses.", field.expr.pos);
							}
							hasOpclassOption = true;
							options.push("opclass: :" + railsMigrationSafeIdentifier(field.expr, "MigrationIndex opclass"));
						case "opclasses":
							if (hasOpclassOption) {
								Context.error("@:railsMigration MigrationIndex cannot combine opclass and opclasses.", field.expr.pos);
							}
							hasOpclassOption = true;
							options.push("opclass: {" + railsMigrationIndexOpclassOptions(field.expr, table, validation).join(", ") + "}");
						case "orders":
							options.push("order: {" + railsMigrationIndexOrderOptions(field.expr, table, validation).join(", ") + "}");
						case "includeColumns":
							var columns = railsMigrationSymbolArrayArg(field.expr, "MigrationIndex includeColumns");
							if (table != null) {
								for (columnName in columns) {
									railsMigrationValidateColumn(validation, table, columnName, "MigrationIndex includeColumns column", field.expr);
								}
							}
							options.push("include: [" + [for (column in columns) ":" + column].join(", ") + "]");
						case "nullsNotDistinct":
							if (typedBoolLiteral(field.expr, "MigrationIndex nullsNotDistinct")) {
								options.push("nulls_not_distinct: true");
							}
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "MigrationIndex comment")));
						case _:
							Context.error('@:railsMigration unknown MigrationIndex option ${field.name}.', field.expr.pos);
					}
				}
				{options: options, name: name, ifNotExists: ifNotExists};
			case _:
				Context.error("@:railsMigration AddIndex options must be an object literal.", expr.pos);
				{options: [], name: null, ifNotExists: false};
		}
	}

	static function railsMigrationIndexAlgorithm(expr:TypedExpr, label:String, allowConcurrentIndexes:Bool):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexAlgorithmName(field.name, label, expr, allowConcurrentIndexes);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexAlgorithmName(field.name, label, expr, allowConcurrentIndexes);
			case _:
				Context.error('@:railsMigration ${label} must be an IndexAlgorithm enum value.', expr.pos);
				"inplace";
		}
	}

	static function railsMigrationIndexAlgorithmName(name:String, label:String, expr:TypedExpr, allowConcurrentIndexes:Bool):String {
		return switch (name) {
			case "Inplace": "inplace";
			case "Concurrently":
				if (!allowConcurrentIndexes) {
					Context.error("@:railsMigration IndexAlgorithm.Concurrently requires @:railsMigration disableDdlTransaction: true and a standalone index operation.",
						expr.pos);
				}
				"concurrently";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"inplace";
		}
	}

	static function railsMigrationIndexLock(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexLockName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexLockName(field.name, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be an IndexLock enum value.', expr.pos);
				"none";
		}
	}

	static function railsMigrationIndexLockName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Default": "default";
			case "None": "none";
			case "Shared": "shared";
			case "Exclusive": "exclusive";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"none";
		}
	}

	static function railsMigrationIndexOpclassOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex opclasses must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexOpclassOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex opclasses must be an Array<IndexOpclass> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexOpclassOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var opclass:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex opclass column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex opclass column", field.expr);
							}
						case "opclass":
							opclass = railsMigrationSafeIdentifier(field.expr, "MigrationIndex opclass value");
						case _:
							Context.error('@:railsMigration unknown MigrationIndex opclass option ${field.name}.', field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex opclass must include a literal column.", expr.pos);
				}
				if (opclass == null) {
					Context.error("@:railsMigration MigrationIndex opclass must include a literal opclass.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": :" + (opclass == null ? "invalid" : opclass);
			case _:
				Context.error("@:railsMigration MigrationIndex opclasses must contain object literals.", expr.pos);
				"invalid: :invalid";
		}
	}

	static function railsMigrationIndexLengthOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex lengths must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexLengthOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex lengths must be an Array<IndexLength> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexLengthOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var length:Null<Int> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex length column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex length column", field.expr);
							}
						case "length":
							length = typedPositiveIntLiteral(field.expr, "MigrationIndex length value");
						case _:
							Context.error('@:railsMigration unknown MigrationIndex length option ${field.name}.', field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex length must include a literal column.", expr.pos);
				}
				if (length == null) {
					Context.error("@:railsMigration MigrationIndex length must include a positive length.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": " + (length == null ? "1" : Std.string(length));
			case _:
				Context.error("@:railsMigration MigrationIndex lengths must contain object literals.", expr.pos);
				"invalid: 1";
		}
	}

	static function railsMigrationIndexOrderOptions(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				if (values.length == 0) {
					Context.error("@:railsMigration MigrationIndex orders must not be empty.", expr.pos);
				}
				[for (value in values) railsMigrationIndexOrderOption(value, table, validation)];
			case _:
				Context.error("@:railsMigration MigrationIndex orders must be an Array<IndexOrder> literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationIndexOrderOption(expr:TypedExpr, ?table:String, ?validation:Null<RailsMigrationValidationContext>):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var column:Null<String> = null;
				var direction:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "column":
							column = railsMigrationSymbolArg(field.expr, "MigrationIndex order column");
							if (table != null && column != null) {
								railsMigrationValidateColumn(validation, table, column, "MigrationIndex order column", field.expr);
							}
						case "direction":
							direction = railsMigrationIndexOrderDirection(field.expr, "MigrationIndex order direction");
						case _:
							Context.error('@:railsMigration unknown MigrationIndex order option ${field.name}.', field.expr.pos);
					}
				}
				if (column == null) {
					Context.error("@:railsMigration MigrationIndex order must include a literal column.", expr.pos);
				}
				if (direction == null) {
					Context.error("@:railsMigration MigrationIndex order must include a direction.", expr.pos);
				}
				(column == null ? "invalid" : column) + ": :" + (direction == null ? "asc" : direction);
			case _:
				Context.error("@:railsMigration MigrationIndex orders must contain object literals.", expr.pos);
				"invalid: :asc";
		}
	}

	static function railsMigrationIndexOrderDirection(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationIndexOrderDirectionName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationIndexOrderDirectionName(field.name, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be an IndexOrderDirection enum value.', expr.pos);
				"asc";
		}
	}

	static function railsMigrationIndexOrderDirectionName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Asc": "asc";
			case "Desc": "desc";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"asc";
		}
	}

	static function railsMigrationReferenceDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var foreignKey = false;
				var foreignKeyName:Null<String> = null;
				var foreignKeyOptions:Array<String> = [];
				var indexEnabled:Null<Bool> = null;
				var indexName:Null<String> = null;
				var indexUnique = false;
				var polymorphic = false;
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							if (!typedBoolLiteral(field.expr, "Reference nullable")) {
								options.push("null: false");
							}
						case "type":
							options.push("type: :" + railsMigrationPrimaryKeyType(field.expr, "Reference type"));
						case "comment":
							options.push("comment: " + quoteRubyStringForCode(typedStringDefaultLiteral(field.expr, "Reference comment")));
						case "foreignKey":
							foreignKey = typedBoolLiteral(field.expr, "Reference foreignKey");
						case "foreignKeyName":
							foreignKeyName = railsMigrationSafeIdentifier(field.expr, "Reference foreignKeyName");
						case "foreignKeyToTable":
							foreignKeyOptions.push("to_table: :" + railsMigrationSymbolArg(field.expr, "Reference foreignKeyToTable"));
						case "foreignKeyPrimaryKey":
							foreignKeyOptions.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "Reference foreignKeyPrimaryKey"));
						case "foreignKeyOnDelete":
							foreignKeyOptions.push("on_delete: :" + railsMigrationForeignKeyAction(field.expr, "Reference foreignKeyOnDelete"));
						case "foreignKeyOnUpdate":
							foreignKeyOptions.push("on_update: :" + railsMigrationForeignKeyAction(field.expr, "Reference foreignKeyOnUpdate"));
						case "foreignKeyDeferrable":
							foreignKeyOptions.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "Reference foreignKeyDeferrable"));
						case "foreignKeyValidate":
							if (!typedBoolLiteral(field.expr, "Reference foreignKeyValidate")) {
								foreignKeyOptions.push("validate: false");
							}
						case "index":
							indexEnabled = typedBoolLiteral(field.expr, "Reference index");
						case "indexName":
							indexName = railsMigrationSafeIdentifier(field.expr, "Reference indexName");
						case "indexUnique":
							indexUnique = typedBoolLiteral(field.expr, "Reference indexUnique");
						case "polymorphic":
							if (typedBoolLiteral(field.expr, "Reference polymorphic")) {
								polymorphic = true;
								options.push("polymorphic: true");
							}
						case _:
							Context.error('@:railsMigration unknown Reference option ${field.name}.', field.expr.pos);
					}
				}
				if (indexEnabled == false && (indexName != null || indexUnique)) {
					Context.error("@:railsMigration Reference indexName/indexUnique require index to be enabled.", expr.pos);
				}
				if (polymorphic && (foreignKey || foreignKeyName != null || foreignKeyOptions.length > 0)) {
					Context.error("@:railsMigration Reference cannot combine polymorphic: true with foreign-key options.", expr.pos);
				}
				if (indexName != null || indexUnique) {
					var indexOptions = [];
					if (indexName != null) {
						indexOptions.push("name: " + quoteRubyStringForCode(indexName));
					}
					if (indexUnique) {
						indexOptions.push("unique: true");
					}
					options.push("index: { " + indexOptions.join(", ") + " }");
				} else if (indexEnabled == false) {
					options.push("index: false");
				}
				if (foreignKeyName != null) {
					foreignKeyOptions.unshift("name: " + quoteRubyStringForCode(foreignKeyName));
				}
				if (foreignKeyOptions.length > 0) {
					options.push("foreign_key: { " + foreignKeyOptions.join(", ") + " }");
				} else if (foreignKey) {
					options.push("foreign_key: true");
				}
				options;
			case _:
				Context.error("@:railsMigration Reference options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationCheckConstraintDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var hasName = false;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var name = railsMigrationSafeIdentifier(field.expr, "CheckConstraint name");
							hasName = true;
							options.push("name: " + quoteRubyStringForCode(name));
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "CheckConstraint ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "validate":
							if (!typedBoolLiteral(field.expr, "CheckConstraint validate")) {
								options.push("validate: false");
							}
						case _:
							Context.error('@:railsMigration unknown CheckConstraint option ${field.name}.', field.expr.pos);
					}
				}
				if (!hasName) {
					Context.error("@:railsMigration CheckConstraint options must include a literal name.", expr.pos);
				}
				options;
			case _:
				Context.error("@:railsMigration CheckConstraint options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationUniqueConstraintDslOptions(expr:TypedExpr):Array<String> {
		return railsMigrationUniqueConstraintDslInfo(expr).options;
	}

	static function railsMigrationUniqueConstraintDslInfo(expr:TypedExpr):{name:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var constraintName = railsMigrationSafeIdentifier(field.expr, "UniqueConstraint name");
							name = constraintName;
							options.push("name: " + quoteRubyStringForCode(constraintName));
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "UniqueConstraint deferrable"));
						case "nullsNotDistinct":
							if (typedBoolLiteral(field.expr, "UniqueConstraint nullsNotDistinct")) {
								options.push("nulls_not_distinct: true");
							}
						case _:
							Context.error('@:railsMigration unknown UniqueConstraint option ${field.name}.', field.expr.pos);
					}
				}
				if (name == null) {
					Context.error("@:railsMigration UniqueConstraint options must include a literal name.", expr.pos);
				}
				{name: name == null ? "invalid" : name, options: options};
			case _:
				Context.error("@:railsMigration UniqueConstraint options must be an object literal.", expr.pos);
				{name: "invalid", options: []};
		}
	}

	static function railsMigrationExclusionConstraintDslOptions(expr:TypedExpr):Array<String> {
		return railsMigrationExclusionConstraintDslInfo(expr).options;
	}

	static function railsMigrationExclusionConstraintDslInfo(expr:TypedExpr):{name:String, options:Array<String>} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var name:Null<String> = null;
				for (field in fields) {
					switch (field.name) {
						case "name":
							var constraintName = railsMigrationSafeIdentifier(field.expr, "ExclusionConstraint name");
							name = constraintName;
							options.push("name: " + quoteRubyStringForCode(constraintName));
						case "usingMethod":
							options.push("using: :" + railsMigrationSafeIdentifier(field.expr, "ExclusionConstraint usingMethod"));
						case "where":
							var where = typedStringLiteral(field.expr);
							if (where == null || where == "") {
								Context.error("@:railsMigration ExclusionConstraint where must be a non-empty literal string.", field.expr.pos);
							}
							options.push("where: " + quoteRubyStringForCode(where == null ? "" : where));
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "ExclusionConstraint deferrable"));
						case _:
							Context.error('@:railsMigration unknown ExclusionConstraint option ${field.name}.', field.expr.pos);
					}
				}
				if (name == null) {
					Context.error("@:railsMigration ExclusionConstraint options must include a literal name.", expr.pos);
				}
				{name: name == null ? "invalid" : name, options: options};
			case _:
				Context.error("@:railsMigration ExclusionConstraint options must be an object literal.", expr.pos);
				{name: "invalid", options: []};
		}
	}

	static function railsMigrationTimestampDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "nullable":
							options.push("null: " + (typedBoolLiteral(field.expr, "Timestamp nullable") ? "true" : "false"));
						case "precision":
							options.push("precision: " + typedPositiveIntLiteral(field.expr, "Timestamp precision"));
						case _:
							Context.error('@:railsMigration unknown Timestamp option ${field.name}.', field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration Timestamp options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationJoinTableDslOptions(expr:TypedExpr, create:Bool):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var columnOptions:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "tableName":
							options.push("table_name: :" + railsMigrationSafeIdentifier(field.expr, "JoinTable tableName"));
						case "nullable" if (create):
							columnOptions.push("null: " + (typedBoolLiteral(field.expr, "JoinTable nullable") ? "true" : "false"));
						case "type" if (create):
							columnOptions.push("type: :" + railsMigrationPrimaryKeyType(field.expr, "JoinTable type"));
						case "index" if (create):
							columnOptions.push("index: " + (typedBoolLiteral(field.expr, "JoinTable index") ? "true" : "false"));
						case "ifNotExists" if (create):
							if (typedBoolLiteral(field.expr, "JoinTable ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "ifExists" if (!create):
							if (typedBoolLiteral(field.expr, "JoinTable ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error('@:railsMigration unknown ${create ? "CreateJoinTable" : "DropJoinTable"} option ${field.name}.', field.expr.pos);
					}
				}
				if (columnOptions.length > 0) {
					options.push("column_options: { " + columnOptions.join(", ") + " }");
				}
				options;
			case _:
				Context.error("@:railsMigration JoinTable options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationSchemaDslOptions(expr:TypedExpr, create:Bool):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "ifNotExists" if (create):
							if (typedBoolLiteral(field.expr, "Schema ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "ifExists" if (!create):
							if (typedBoolLiteral(field.expr, "Schema ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error('@:railsMigration unknown ${create ? "CreateSchema" : "DropSchema"} option ${field.name}.', field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration Schema options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumTypeDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				for (field in fields) {
					switch (field.name) {
						case "ifExists":
							if (typedBoolLiteral(field.expr, "EnumType ifExists")) {
								options.push("if_exists: true");
							}
						case _:
							Context.error('@:railsMigration unknown DropEnum option ${field.name}.', field.expr.pos);
					}
				}
				options;
			case _:
				Context.error("@:railsMigration EnumType options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValueDslOptions(expr:TypedExpr):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var hasBefore = false;
				var hasAfter = false;
				for (field in fields) {
					switch (field.name) {
						case "ifNotExists":
							if (typedBoolLiteral(field.expr, "EnumValue ifNotExists")) {
								options.push("if_not_exists: true");
							}
						case "before":
							hasBefore = true;
							options.push("before: " + quoteRubyStringForCode(railsMigrationEnumValueArg(field.expr, "EnumValue before")));
						case "after":
							hasAfter = true;
							options.push("after: " + quoteRubyStringForCode(railsMigrationEnumValueArg(field.expr, "EnumValue after")));
						case _:
							Context.error('@:railsMigration unknown AddEnumValue option ${field.name}.', field.expr.pos);
					}
				}
				if (hasBefore && hasAfter) {
					Context.error("@:railsMigration AddEnumValue options cannot include both before and after.", expr.pos);
				}
				options;
			case _:
				Context.error("@:railsMigration EnumValue options must be an object literal.", expr.pos);
				[];
		}
	}

	static function railsMigrationForeignKeyDslOptions(expr:TypedExpr, validation:Null<RailsMigrationValidationContext>, fromTable:String,
			?allowIfNotExists:Bool = true):Array<String> {
		return railsMigrationForeignKeyDslInfo(expr, validation, fromTable, allowIfNotExists).options;
	}

	static function railsMigrationForeignKeyDslInfo(expr:TypedExpr, validation:Null<RailsMigrationValidationContext>, fromTable:String,
			?allowIfNotExists:Bool = true):{
		options:Array<String>,
		ifNotExists:Bool
	} {
		return switch (unwrapTypedExpr(expr).expr) {
			case TObjectDecl(fields):
				var options:Array<String> = [];
				var ifNotExists = false;
				for (field in fields) {
					switch (field.name) {
						case "column":
							var column = railsMigrationSymbolArg(field.expr, "ForeignKey column");
							railsMigrationValidateColumn(validation, fromTable, column, "ForeignKey column", field.expr);
							options.push("column: :" + column);
						case "name":
							options.push("name: " + quoteRubyStringForCode(railsMigrationSafeIdentifier(field.expr, "ForeignKey name")));
						case "primaryKey":
							options.push("primary_key: :" + railsMigrationSymbolArg(field.expr, "ForeignKey primaryKey"));
						case "onDelete":
							options.push("on_delete: :" + railsMigrationForeignKeyAction(field.expr, "ForeignKey onDelete"));
						case "onUpdate":
							options.push("on_update: :" + railsMigrationForeignKeyAction(field.expr, "ForeignKey onUpdate"));
						case "ifNotExists" if (allowIfNotExists):
							if (typedBoolLiteral(field.expr, "ForeignKey ifNotExists")) {
								ifNotExists = true;
								options.push("if_not_exists: true");
							}
						case "ifNotExists":
							Context.error("@:railsMigration ChangeTable foreignKeys cannot use ifNotExists because Rails table-block foreign_key rejects existence options; use top-level AddForeignKey for idempotent foreign-key creation.",
								field.expr.pos);
						case "validate":
							if (!typedBoolLiteral(field.expr, "ForeignKey validate")) {
								options.push("validate: false");
							}
						case "deferrable":
							options.push("deferrable: :" + railsMigrationForeignKeyDeferrable(field.expr, "ForeignKey deferrable"));
						case _:
							Context.error('@:railsMigration unknown ForeignKey option ${field.name}.', field.expr.pos);
					}
				}
				{options: options, ifNotExists: ifNotExists};
			case _:
				Context.error("@:railsMigration AddForeignKey options must be an object literal.", expr.pos);
				{options: [], ifNotExists: false};
		}
	}

	static function railsMigrationForeignKeyAction(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall({expr: TField(_, FEnum(_, field))}, args) if (args.length == 0):
				railsMigrationForeignKeyActionName(field.name, label, expr);
			case TField(_, FEnum(_, field)):
				railsMigrationForeignKeyActionName(field.name, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be a ForeignKeyAction enum value.', expr.pos);
				"restrict";
		}
	}

	static function railsMigrationForeignKeyActionName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Cascade": "cascade";
			case "Nullify": "nullify";
			case "Restrict": "restrict";
			case _:
				Context.error('@:railsMigration unsupported ${label} action ${name}.', expr.pos);
				"restrict";
		}
	}

	static function railsMigrationForeignKeyDeferrable(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationForeignKeyDeferrableName(field.name, label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, _):
				railsMigrationForeignKeyDeferrableName(field.name, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be a ForeignKeyDeferrable enum value.', expr.pos);
				"deferred";
		}
	}

	static function railsMigrationForeignKeyDeferrableName(name:String, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "Immediate": "immediate";
			case "Deferred": "deferred";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"deferred";
		}
	}

	static function railsMigrationSymbolArg(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "") {
			Context.error('@:railsMigration ${label} must be a non-empty String literal.', expr.pos);
			return "invalid";
		}
		return RubyNaming.toMethodName(value);
	}

	// Rails index names become generated Ruby identifiers, so keep the Haxe
	// authoring surface literal-only and path-safe before emitting migration code.
	static function railsMigrationSafeIdentifier(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || value.indexOf("/") != -1 || value.indexOf("\\") != -1 || value.indexOf(".") != -1
			|| !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error('@:railsMigration ${label} must be a safe Rails identifier such as "index_todos_on_title".', expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationExtensionName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || value.indexOf("..") != -1 || !~/^[a-z][a-z0-9_-]*(\.[a-z][a-z0-9_-]*)*$/.match(value)) {
			Context.error('@:railsMigration ${label} must be a literal database extension name such as "pgcrypto" or "pg_catalog.plpgsql".', expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationSchemaName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error('@:railsMigration ${label} must be a literal schema name such as "reporting" or "tenant_alpha".', expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationEnumTypeName(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)?$/.match(value)) {
			Context.error('@:railsMigration ${label} must be a literal enum type name such as "audit_status" or "reporting.audit_status".', expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationSymbolArrayArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationSymbolArg(value, label));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ${label} must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ${label} must be an Array<String> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationSafeIdentifierArrayArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					out.push(railsMigrationSafeIdentifier(value, label));
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ${label} must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ${label} must be an Array<String> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValuesArg(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				var out:Array<String> = [];
				for (valueExpr in values) {
					var value = railsMigrationEnumValueArg(valueExpr, label);
					if (out.indexOf(value) != -1) {
						Context.error('@:railsMigration ${label} must not contain duplicate enum value "${value}".', valueExpr.pos);
					} else {
						out.push(value);
					}
				}
				if (out.length == 0) {
					Context.error('@:railsMigration ${label} must not be empty.', expr.pos);
				}
				out;
			case _:
				Context.error('@:railsMigration ${label} must be an Array<String> literal.', expr.pos);
				[];
		}
	}

	static function railsMigrationEnumValueArg(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null || value == "" || !~/^[a-z][a-z0-9_]*$/.match(value)) {
			Context.error('@:railsMigration ${label} must be a literal enum value such as "draft" or "needs_review".', expr.pos);
			return "invalid";
		}
		return value;
	}

	static function railsMigrationRubyStringArray(values:Array<String>):String {
		return "[" + [for (value in values) quoteRubyStringForCode(value)].join(", ") + "]";
	}

	static function typedMigrationLiteralCode(expr:TypedExpr):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): quoteRubyStringForCode(value);
			case TConst(TInt(value)): Std.string(value);
			case TConst(TFloat(value)): value;
			case TConst(TBool(value)): value ? "true" : "false";
			case _:
				Context.error("@:railsMigration literal option value must be a String, Int, Float, or Bool literal.", expr.pos);
				"nil";
		}
	}

	static function railsMigrationDefaultValue(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationDefaultValueByName(field.name, [], label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				railsMigrationDefaultValueByName(field.name, args, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be a MigrationDefaultValue enum value.', expr.pos);
				"nil";
		}
	}

	static function railsMigrationDefaultValueByName(name:String, args:Array<TypedExpr>, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "StringDefault" if (args.length == 1):
				quoteRubyStringForCode(typedStringDefaultLiteral(args[0], label));
			case "IntDefault" if (args.length == 1):
				Std.string(typedIntLiteral(args[0], label));
			case "FloatDefault" if (args.length == 1):
				typedFloatLiteral(args[0], label);
			case "BoolDefault" if (args.length == 1):
				typedBoolLiteral(args[0], label) ? "true" : "false";
			case "NullDefault" if (args.length == 0):
				"nil";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"nil";
		}
	}

	static function railsMigrationCommentValue(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TField(_, FEnum(_, field)):
				railsMigrationCommentValueByName(field.name, [], label, expr);
			case TCall({expr: TField(_, FEnum(_, field))}, args):
				railsMigrationCommentValueByName(field.name, args, label, expr);
			case _:
				Context.error('@:railsMigration ${label} must be a MigrationCommentValue enum value.', expr.pos);
				"nil";
		}
	}

	static function railsMigrationCommentValueByName(name:String, args:Array<TypedExpr>, label:String, expr:TypedExpr):String {
		return switch (name) {
			case "StringComment" if (args.length == 1):
				quoteRubyStringForCode(typedStringDefaultLiteral(args[0], label));
			case "NullComment" if (args.length == 0):
				"nil";
			case _:
				Context.error('@:railsMigration unsupported ${label} value ${name}.', expr.pos);
				"nil";
		}
	}

	static function typedStringDefaultLiteral(expr:TypedExpr, label:String):String {
		var value = typedStringLiteral(expr);
		if (value == null) {
			Context.error('@:railsMigration ${label} must be a String literal.', expr.pos);
			return "";
		}
		return value;
	}

	static function typedFloatLiteral(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TFloat(value)): value;
			case TConst(TInt(value)): Std.string(value);
			case _:
				Context.error('@:railsMigration ${label} must be a Float literal.', expr.pos);
				"0.0";
		}
	}

	static function typedStringLiteral(expr:TypedExpr):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _: null;
		}
	}

	static function typedBoolLiteral(expr:TypedExpr, label:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TBool(value)): value;
			case _:
				Context.error('@:railsMigration ${label} must be a Bool literal.', expr.pos);
				false;
		}
	}

	static function typedIntLiteral(expr:TypedExpr, label:String):Int {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TInt(value)): value;
			case _:
				Context.error('@:railsMigration ${label} must be an Int literal.', expr.pos);
				0;
		}
	}

	static function typedPositiveIntLiteral(expr:TypedExpr, label:String):Int {
		var value = typedIntLiteral(expr, label);
		if (value <= 0) {
			Context.error('@:railsMigration ${label} must be a positive Int literal.', expr.pos);
			return 1;
		}
		return value;
	}

	static function typedNonNegativeIntLiteral(expr:TypedExpr, label:String):Int {
		var value = typedIntLiteral(expr, label);
		if (value < 0) {
			Context.error('@:railsMigration ${label} must be a non-negative Int literal.', expr.pos);
			return 0;
		}
		return value;
	}

	static function unwrapTypedExpr(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): unwrapTypedExpr(inner);
			case _: expr;
		}
	}

	static function railsMigrationColumnOptions(info:RailsColumnInfo):Array<String> {
		var options:Array<String> = [];
		if (!info.nullable) {
			options.push("null: false");
		}
		if (info.defaultValue != null) {
			options.push("default: " + info.defaultValue);
		}
		return options;
	}

	static function railsMigrationOptionSuffix(options:Array<String>):String {
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsMigrationCommandOptionSuffix(options:Array<String>):String {
		return options.length == 0 ? "" : " " + options.join(", ");
	}

	static function railsMigrationIndexes(model:ClassType, belongsTo:Map<String, RailsBelongsToInfo>):Array<String> {
		var lines:Array<String> = [];
		for (field in model.fields.get()) {
			if (!hasMeta(field.meta, ":railsColumn")) {
				continue;
			}
			var info = railsColumnInfoFromField(field);
			if (info.primaryKey || !info.index || belongsTo.exists(info.rubyName)) {
				continue;
			}
			lines.push("t.index :" + info.rubyName + (info.unique ? ", unique: true" : ""));
		}
		return lines;
	}

	static function railsBelongsToInfo(model:ClassType):Map<String, RailsBelongsToInfo> {
		var out:Map<String, RailsBelongsToInfo> = [];
		for (field in model.fields.get()) {
			if (!hasMeta(field.meta, ":belongsTo")) {
				continue;
			}
			var rubyName = RubyNaming.toMethodName(field.name);
			out.set(RubyNaming.toMethodName(field.name + "Id"), {
				rubyName: rubyName,
				columnName: RubyNaming.toMethodName(field.name + "Id"),
				referencedTable: railsBelongsToReferencedTable(field.type, rubyName + "s")
			});
		}
		return out;
	}

	static function railsBelongsToReferencedTable(type:haxe.macro.Type, fallback:String):String {
		return switch (type) {
			case TInst(ref, [TInst(modelRef, _)]):
				railsModelTableName(modelRef.get());
			case TType(_, [inner]) | TAbstract(_, [inner]):
				railsBelongsToReferencedTable(inner, fallback);
			case TLazy(lazy):
				railsBelongsToReferencedTable(lazy(), fallback);
			case _:
				fallback;
		}
	}

	static function metadataStringLiteral(expr:haxe.macro.Expr):Null<String> {
		return switch (expr.expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: null;
		}
	}

	static function metadataBoolLiteral(expr:haxe.macro.Expr, label:String):Bool {
		return switch (expr.expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _:
				Context.error('@:railsMigration $label must be a Bool literal.', expr.pos);
				false;
		}
	}

	static function metadataStringArray(expr:haxe.macro.Expr, label:String):Array<String> {
		return switch (expr.expr) {
			case EArrayDecl(values):
				var out:Array<String> = [];
				for (value in values) {
					var parsed = metadataStringLiteral(value);
					if (parsed == null) {
						Context.error('@:railsMigration $label must be an array of string literals.', value.pos);
					} else {
						out.push(parsed);
					}
				}
				out;
			case _:
				Context.error('@:railsMigration $label must be an array of string literals.', expr.pos);
				[];
		}
	}

	function emitRailsTemplateArtifact(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Void {
		if (!buildContext.railsMode) {
			Context.error("@:railsTemplate requires -D reflaxe_ruby_rails.", classType.pos);
			return;
		}
		var templatePath = metaStringParam(classType.meta, ":railsTemplate", 0);
		if (templatePath == null) {
			Context.error("@:railsTemplate expects a Rails template path string.", classType.pos);
			return;
		}
		validateRailsTemplatePath(templatePath, classType.pos, "@:railsTemplate");
		var usesTypedTemplateAst = metaStringParam(classType.meta, ":railsTemplateAst", 0) != null;
		var body = railsTemplateSourceBody(classType, varFields, funcFields);
		if (body == null) {
			Context.error("@:railsTemplate expects a source path argument, @:railsTemplateAst method, or static string field named body/erb/template.",
				classType.pos);
			return;
		}
		if (!usesTypedTemplateAst && containsRawErb(body) && !hasMeta(classType.meta, ":railsAllowRawErb")) {
			Context.error("@:railsTemplate raw ERB blocks require @:railsAllowRawErb. Prefer typed RailsHx template helpers when available.", classType.pos);
			return;
		}
		var source = fullTypeName(classType.pack, classType.name);
		setRailsExtraFile(railsTemplateOutputPath(templatePath), RailsOutputOwnership.erbHeader("@:railsTemplate", source) + normalizeGeneratedText(body),
			classType.pos, "rails_template", "@:railsTemplate " + source);
	}

	function emitRailsRoutesArtifact(classType:ClassType, varFields:Array<ClassVarData>):Void {
		if (!buildContext.railsMode) {
			Context.error("@:railsRoutes requires -D reflaxe_ruby_rails.", classType.pos);
			return;
		}
		var outputPath = "config/routes.rb";
		if (emittedRailsRoutePaths.exists(outputPath)) {
			Context.error('@:railsRoutes emits duplicate route file ${outputPath}; first emitted by ${emittedRailsRoutePaths.get(outputPath)}.', classType.pos);
			return;
		}
		emittedRailsRoutePaths.set(outputPath, fullTypeName(classType.pack, classType.name));

		var routes = railsRoutesField(classType, varFields);
		if (routes == null) {
			return;
		}
		var decls = railsRouteDecls(routes);
		RailsRoutesExtractor.validateAliases(decls);
		var body = RailsRoutesEmitter.renderBody(decls);
		if (body.length == 0) {
			Context.error("@:railsRoutes routes block must declare at least one route.", routes.field.pos);
			return;
		}
		var lines = [
			"# Generated by RailsHx from @:railsRoutes.",
			"# Source: " + fullTypeName(classType.pack, classType.name),
			"# Do not edit directly unless you intend to take RailsHx ownership.",
			"",
			"Rails.application.routes.draw do"
		];
		for (line in body) {
			lines.push("  " + line);
		}
		lines.push("end");
		var routeContent = normalizeGeneratedText(lines.join("\n"));
		var manifestPath = ".railshx/routes.haxe.json";
		var routeManifest = RailsRouteManifest.render(fullTypeName(classType.pack, classType.name), outputPath, fullTypeName(classType.pack, classType.name),
			decls);
		var routeSource = "@:railsRoutes " + fullTypeName(classType.pack, classType.name);
		setRailsExtraFile(outputPath, routeContent, classType.pos, "rails_config", routeSource);
		setRailsExtraFile(manifestPath, routeManifest, classType.pos, "route_manifest", routeSource);
	}

	static function railsRoutesField(classType:ClassType, varFields:Array<ClassVarData>):Null<ClassVarData> {
		var found:Null<ClassVarData> = null;
		for (field in varFields) {
			if (field.field.name == "routes") {
				found = field;
			}
		}
		if (found == null) {
			Context.error("@:railsRoutes classes must declare `static final routes = { ... };`.", classType.pos);
			return null;
		}
		if (!found.isStatic) {
			Context.error("@:railsRoutes routes field must be static: `static final routes = { ... };`.", found.field.pos);
			return null;
		}
		if (found.field.expr() == null) {
			Context.error("@:railsRoutes routes field must have a block initializer.", found.field.pos);
			return null;
		}
		return found;
	}

	static function railsRouteDecls(field:ClassVarData):Array<RailsRouteDecl> {
		var expr = field.field.expr();
		if (expr == null) {
			return [];
		}
		var entries = switch (unwrapTypedExpr(expr).expr) {
			case TBlock(values): values;
			case TArrayDecl(values): values;
			// Haxe may type a one-expression `{ root(...); }` initializer as the
			// call itself instead of a TBlock. Accept that optimized AST shape so
			// minimal route files stay ergonomic without changing the DSL contract.
			case TCall(_, _): [expr];
			case _:
				Context.error("@:railsRoutes routes must be a Haxe block: `static final routes = { root(...); resources(...); };`.", expr.pos);
				[];
		}
		var decls:Array<RailsRouteDecl> = [];
		for (entry in entries) {
			decls.push(railsRouteDecl(entry));
		}
		RailsRoutesExtractor.validateTopLevel(decls);
		return decls;
	}

	static function railsRouteDecl(expr:TypedExpr):RailsRouteDecl {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info != null && info.owner == "rails.routing.RouteDecl") {
					switch (info.name) {
						case "root" if (params.length == 1):
							{
								kind: "root",
								target: railsRouteTarget(params[0]),
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case "verb" if (params.length == 4):
							{
								kind: "verb",
								target: railsRouteTarget(params[2]),
								extension: null,
								verb: railsRouteString(params[0], "route verb"),
								verbs: [],
								path: railsRouteString(params[1], "route path"),
								name: railsRouteStringAllowEmpty(params[3], "route name"),
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case "match" if (params.length == 4):
							{
								kind: "match",
								target: railsRouteTarget(params[1]),
								extension: null,
								verb: "",
								verbs: railsRouteStringArray(params[2], "match verbs"),
								path: railsRouteString(params[0], "match path"),
								name: railsRouteStringAllowEmpty(params[3], "match name"),
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case "resources" if (params.length == 6):
							{
								kind: "resources",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: railsRouteString(params[0], "resources name"),
								controller: railsRouteString(params[1], "resources controller"),
								moduleName: "",
								only: railsRouteStringArray(params[2], "resources only"),
								except: railsRouteStringArray(params[3], "resources except"),
								param: railsRouteStringAllowEmpty(params[4], "resources param"),
								options: [],
								children: railsRouteChildren(params[5], "resources children"),
								pos: expr.pos
							};
						case "resource" if (params.length == 6):
							{
								kind: "resource",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: railsRouteString(params[0], "resource name"),
								controller: railsRouteString(params[1], "resource controller"),
								moduleName: "",
								only: railsRouteStringArray(params[2], "resource only"),
								except: railsRouteStringArray(params[3], "resource except"),
								param: railsRouteStringAllowEmpty(params[4], "resource param"),
								options: [],
								children: railsRouteChildren(params[5], "resource children"),
								pos: expr.pos
							};
						case "collection" if (params.length == 1):
							{
								kind: "collection",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: railsRouteChildren(params[0], "collection children"),
								pos: expr.pos
							};
						case "member" if (params.length == 1):
							{
								kind: "member",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: railsRouteChildren(params[0], "member children"),
								pos: expr.pos
							};
						case "namespace" if (params.length == 2):
							{
								kind: "namespace",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: railsRouteString(params[0], "namespace name"),
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: railsRouteChildren(params[1], "namespace children"),
								pos: expr.pos
							};
						case "scope" if (params.length == 4):
							{
								kind: "scope",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: railsRouteString(params[0], "scope path"),
								name: railsRouteStringAllowEmpty(params[2], "scope name"),
								controller: "",
								moduleName: railsRouteStringAllowEmpty(params[1], "scope moduleName"),
								only: [],
								except: [],
								param: "",
								options: [],
								children: railsRouteChildren(params[3], "scope children"),
								pos: expr.pos
							};
						case "controller" if (params.length == 2):
							{
								kind: "controller",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: railsRouteString(params[0], "controller name"),
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: railsRouteChildren(params[1], "controller children"),
								pos: expr.pos
							};
						case "defaults" if (params.length == 2):
							{
								kind: "defaults",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: railsRouteStringArray(params[0], "defaults options"),
								children: railsRouteChildren(params[1], "defaults children"),
								pos: expr.pos
							};
						case "constraints" if (params.length == 2):
							{
								kind: "constraints",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: railsRouteStringArray(params[0], "constraints options"),
								children: railsRouteChildren(params[1], "constraints children"),
								pos: expr.pos
							};
						case "mount" if (params.length == 3):
							{
								kind: "mount",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: railsRouteString(params[1], "mount path"),
								name: railsRouteStringAllowEmpty(params[2], "mount name"),
								controller: railsRouteString(params[0], "mount app"),
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case "extension" if (params.length == 7):
							{
								kind: "extension",
								target: null,
								extension: {
									label: railsRouteString(params[0], "extension label"),
									line: railsRouteLine(params[1]),
									manifestJson: railsRouteString(params[2], "extension manifest"),
									topLevelOnly: railsRouteBool(params[3], "extension top-level flag"),
									group: railsRouteStringAllowEmpty(params[4], "extension group"),
									signature: railsRouteStringAllowEmpty(params[5], "extension signature"),
									split: railsRouteBool(params[6], "extension split flag")
								},
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: "",
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case "rawRuby" if (params.length == 1):
							{
								kind: "rawRuby",
								target: null,
								extension: null,
								verb: "",
								verbs: [],
								path: "",
								name: "",
								controller: railsRouteString(params[0], "raw Ruby route line"),
								moduleName: "",
								only: [],
								except: [],
								param: "",
								options: [],
								children: [],
								pos: expr.pos
							};
						case other:
							Context.error('@:railsRoutes unsupported RouteDecl.${other} declaration in this implementation slice.', expr.pos);
							invalidRailsRouteDecl(expr.pos);
					}
				} else {
					Context.error("@:railsRoutes entries must be produced by rails.macros.RoutesDsl declarations.", expr.pos);
					invalidRailsRouteDecl(expr.pos);
				}
			case _:
				Context.error("@:railsRoutes entries must be route declaration calls.", expr.pos);
				invalidRailsRouteDecl(expr.pos);
		}
	}

	static function invalidRailsRouteDecl(pos:Position):RailsRouteDecl {
		return {
			kind: "",
			target: null,
			extension: null,
			verb: "",
			verbs: [],
			path: "",
			name: "",
			controller: "",
			moduleName: "",
			only: [],
			except: [],
			param: "",
			options: [],
			children: [],
			pos: pos
		};
	}

	static function railsRouteTarget(expr:TypedExpr):RailsRouteTarget {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info != null
					&& info.owner == "rails.routing.RouteTarget"
					&& (info.name == "to" || info.name == "external")
					&& params.length == 2) {
					{
						controller: railsRouteString(params[0], "route target controller"),
						action: railsRouteString(params[1], "route target action"),
						external: info.name == "external"
					};
				} else {
					Context.error("@:railsRoutes target must be produced by to(Controller, action).", expr.pos);
					{controller: "", action: ""};
				}
			case _:
				Context.error("@:railsRoutes target must be produced by to(Controller, action).", expr.pos);
				{controller: "", action: ""};
		}
	}

	static function railsRouteChildren(expr:TypedExpr, label:String):Array<RailsRouteDecl> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				[for (value in values) railsRouteDecl(value)];
			case _:
				Context.error('@:railsRoutes $label must be an Array<RouteDecl> marker value.', expr.pos);
				[];
		}
	}

	static function railsRouteString(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)) if (value.length > 0):
				value;
			case _:
				Context.error('@:railsRoutes $label must be a non-empty String literal marker value.', expr.pos);
				"";
		}
	}

	static function railsRouteStringAllowEmpty(expr:TypedExpr, label:String):String {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)):
				value;
			case _:
				Context.error('@:railsRoutes $label must be a String literal marker value.', expr.pos);
				"";
		}
	}

	static function railsRouteLine(expr:TypedExpr):String {
		var value = railsRouteString(expr, "extension Ruby line");
		if (value.indexOf("\n") != -1 || value.indexOf("\r") != -1) {
			Context.error("@:railsRoutes extension Ruby line must be a single line.", expr.pos);
		}
		return value;
	}

	static function railsRouteBool(expr:TypedExpr, label:String):Bool {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TBool(value)):
				value;
			case _:
				Context.error('@:railsRoutes $label must be a Bool literal marker value.', expr.pos);
				false;
		}
	}

	static function railsRouteStringArray(expr:TypedExpr, label:String):Array<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TArrayDecl(values):
				[for (value in values) railsRouteString(value, label)];
			case _:
				Context.error('@:railsRoutes $label must be an Array<String> literal marker value.', expr.pos);
				[];
		}
	}

	function emitRailsTestArtifact(classType:ClassType, funcFields:Array<ClassFuncData>):Void {
		var plan = railsTestArtifacts.prepare(classType, buildContext.railsMode);
		if (plan == null) {
			return;
		}
		var adapter = plan.adapter;

		var body:Array<String> = [];
		var testDescriptions = new Map<String, Position>();
		var defineFields = [for (field in funcFields) if (hasMeta(field.field.meta, ":railsTests")) field];
		if (defineFields.length > 1) {
			Context.error("@:railsTest classes may define at most one @:railsTests declaration function.", defineFields[1].field.pos);
			return;
		}
		if (defineFields.length == 1) {
			for (decl in railsTestDeclsFromDefine(defineFields[0])) {
				if (decl.kind == "test") {
					validateRailsTestDescription(decl.description, decl.pos, testDescriptions);
				}
				body = body.concat(renderStatements([compileRailsTestDecl(decl, adapter)]));
			}
		}
		for (field in funcFields) {
			if (field.expr == null
				|| field.isStatic
				|| hasMeta(field.field.meta, ":rubyExternStub")
				|| hasMeta(field.field.meta, ":railsTests")) {
				continue;
			}
			if (!hasMeta(field.field.meta, ":test")) {
				continue;
			}
			validateRailsTestMethod(field);
			validateRailsTestDescription(railsTestDescription(field), field.field.pos, testDescriptions);
			body = body.concat(renderStatements([compileRailsTestMethod(field, adapter)]));
		}
		if (body.length == 0) {
			Context.error("@:railsTest classes must define at least one @:railsTests declaration function or @:test method.", classType.pos);
			return;
		}

		var lines = RailsTestArtifacts.render(plan, body, railsTestIncludes(funcFields));
		setRailsExtraFile(plan.outputPath, normalizeGeneratedText(lines.join("\n")), classType.pos);
	}

	function emitRailsMailerPreviewArtifact(classType:ClassType, funcFields:Array<ClassFuncData>):Void {
		var plan = railsMailerPreviewArtifacts.prepare(classType, buildContext.railsMode);
		if (plan == null) {
			return;
		}

		var body:Array<String> = [];
		for (field in funcFields) {
			if (field.expr == null || hasMeta(field.field.meta, ":rubyExternStub")) {
				continue;
			}
			RailsMailerPreviewArtifacts.validateMethod(field);
			body = body.concat(renderStatements([compileMethodAs(field, false, classType)]));
		}
		if (body.length == 0) {
			Context.error("@:railsMailerPreview classes must define at least one instance preview method.", classType.pos);
			return;
		}

		var lines = RailsMailerPreviewArtifacts.render(plan, body);
		setRailsExtraFile(plan.outputPath, normalizeGeneratedText(lines.join("\n")), classType.pos);
	}

	static function classExtends(classType:ClassType, expectedFullName:String):Bool {
		var cursor = classType.superClass;
		while (cursor != null) {
			var superClass = cursor.t.get();
			if (fullTypeName(superClass.pack, superClass.name) == expectedFullName) {
				return true;
			}
			cursor = superClass.superClass;
		}
		return false;
	}

	static function railsTestIncludes(funcFields:Array<ClassFuncData>):Array<String> {
		var includes:Array<String> = [];
		for (field in funcFields) {
			if (field.expr == null) {
				continue;
			}
			iterTypedExprRecursive(field.expr, function(expr:TypedExpr) {
				switch (unwrapTypedExpr(expr).expr) {
					case TCall(callee, _):
						var info = staticFieldInfo(callee);
						if (info != null) {
							var moduleName = metaStringParam(info.field.meta, ":railsTestInclude", 0);
							if (moduleName != null) {
								if (!isSafeRubyConstantPath(moduleName)) {
									Context.error("@:railsTestInclude must name a safe Ruby constant path.", info.field.pos);
								}
								if (includes.indexOf(moduleName) == -1) {
									includes.push(moduleName);
								}
							}
						}
					case _:
				}
			});
		}
		return includes;
	}

	/**
		Plans a Rails artifact. Nothing is checked or written here: the ownership
		check for every planned file runs once in `applyOutputBoundary`.
		`pos` is kept so a refused path is reported at its Haxe source.
	**/
	function setRailsExtraFile(outputPath:String, content:String, pos:Position, ?kind:String, ?source:String):Void {
		railsOutputDetails.set(outputPath, {pos: pos, kind: kind, source: source});
		setExtraFile(OutputPath.fromStr(outputPath), content);
	}

	/**
		The single output boundary. It runs after compilation, when the write
		plan is complete (printed class files plus every extra file), and
		before Reflaxe writes the first file. In Rails mode
		`RailsOutputOwnership` refuses paths that leave the output root through
		a symbolic link, refuses existing files that RailsHx does not own, and
		renders the manifest that records every output of this compile. Pure
		Ruby output gets the containment check only.
	**/
	function applyOutputBoundary(printed:Array<DataAndFileInfo<StringOrBytes>>):Void {
		var outputRoot = Context.definedValue(buildContext.outputDirDefineName);
		if (outputRoot == null || outputRoot == "") {
			return;
		}
		var fallbackPos = Context.currentPos();
		var planned:Array<RailsPlannedOutput> = [];

		// Mirror reflaxe.output.OutputManager.generateFilePerModule: outputs that
		// share a file name are joined with a blank line.
		var classPaths:Array<String> = [];
		var classParts = new Map<String, Array<String>>();
		var classPositions = new Map<String, Position>();
		for (info in printed) {
			var name = info.overrideFileName != null ? info.overrideFileName : reflaxe.helpers.BaseTypeHelper.moduleId(info.baseType);
			var path = (info.overrideDirectory != null ? info.overrideDirectory + "/" : "") + name + options.fileOutputExtension;
			var parts = classParts.get(path);
			if (parts == null) {
				parts = [];
				classParts.set(path, parts);
				classPaths.push(path);
				classPositions.set(path, info.baseType.pos);
			}
			switch (info.data.data()) {
				case String(text):
					parts.push(text);
				case Bytes(_):
					Context.fatalError("RailsHx output ownership expects text output for " + path + ".", info.baseType.pos);
			}
		}
		for (path in classPaths) {
			planned.push({
				output: path,
				content: classParts.get(path).join("\n\n"),
				pos: classPositions.get(path),
				kind: RailsOutputOwnership.kindForPath(path),
				source: RailsOutputOwnership.COMPILER_SOURCE
			});
		}

		// Mirror OutputManager.generateFiles for extra files: non-blank priority
		// chunks are joined with a blank line; a blank file is written empty.
		for (path in extraFiles.keys()) {
			var chunks = extraFiles.get(path);
			var priorities = [
				for (priority in chunks.keys())
					if (StringTools.trim(chunks.get(priority)).length > 0) priority
			];
			priorities.sort((a, b) -> a - b);
			var detail = railsOutputDetails.get(path);
			planned.push({
				output: path,
				content: [for (priority in priorities) chunks.get(priority)].join("\n\n"),
				pos: detail == null ? fallbackPos : detail.pos,
				kind: detail == null || detail.kind == null ? RailsOutputOwnership.kindForPath(path) : detail.kind,
				source: detail == null || detail.source == null ? RailsOutputOwnership.COMPILER_SOURCE : detail.source});
		}

		if (!buildContext.railsMode) {
			RailsOutputOwnership.enforceContainment(outputRoot, planned, fallbackPos);
			return;
		}
		var manifest = RailsOutputOwnership.enforce(outputRoot, planned, Context.defined(RailsOutputOwnership.FORCE_DEFINE), fallbackPos);
		setExtraFile(OutputPath.fromStr(RailsOutputOwnership.MANIFEST_PATH), manifest);
	}

	static function validateRailsTestMethod(field:ClassFuncData):Void {
		if (field.isStatic) {
			Context.error("@:test methods inside @:railsTest must be instance methods. Use @:railsTests static function define():Void for the canonical DSL.",
				field.field.pos);
		}
		if (field.args.length > 0) {
			Context.error("@:test methods inside @:railsTest must not declare parameters.", field.field.pos);
		}
	}

	static function railsTestDeclsFromDefine(field:ClassFuncData):Array<RailsTestDecl> {
		if (field.field.name != "define") {
			Context.error("@:railsTests must annotate `static function define():Void`. Use the canonical `define` host so RailsHx test declarations are easy to recognize.",
				field.field.pos);
			return [];
		}
		if (!field.isStatic) {
			Context.error("@:railsTests must annotate a static declaration function.", field.field.pos);
			return [];
		}
		if (field.args.length > 0) {
			Context.error("@:railsTests declaration functions must not declare parameters.", field.field.pos);
			return [];
		}
		if (field.expr == null) {
			Context.error("@:railsTests declaration functions must have a body.", field.field.pos);
			return [];
		}
		var entries = switch (unwrapTypedExpr(field.expr).expr) {
			case TBlock(exprs): exprs;
			case _: [field.expr];
		}
		var out:Array<RailsTestDecl> = [];
		for (entry in entries) {
			var decl = railsTestDeclFromExpr(entry);
			if (decl == null) {
				Context.error("@:railsTests functions may only contain top-level rails.test.Dsl.test/setup/teardown declarations. Move shared code into helpers or test bodies.",
					entry.pos);
			} else {
				out.push(decl);
			}
		}
		return out;
	}

	static function railsTestDeclFromExpr(expr:TypedExpr):Null<RailsTestDecl> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TCall(callee, params):
				var info = staticCallInfo(callee);
				if (info == null || info.owner != "rails.test.Dsl") {
					null;
				} else switch (info.name) {
					case "test" if (params.length == 2):
						var body = railsTestBodyParam(params[1], "test");
						body == null ? null : {
							kind: "test",
							description: railsTestDescriptionParam(params[0], "test"),
							body: body,
							pos: expr.pos
						};
					case "setup" | "teardown" if (params.length == 1):
						var body = railsTestBodyParam(params[0], info.name);
						body == null ? null : {
							kind: info.name,
							description: null,
							body: body,
							pos: expr.pos
						};
					case _:
						Context.error('rails.test.Dsl.${info.name} has an invalid argument shape for @:railsTests.', expr.pos);
						null;
				}
			case _:
				null;
		}
	}

	static function railsTestDescriptionParam(expr:TypedExpr, name:String):Null<String> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TConst(TString(value)): value;
			case _:
				Context.error('rails.test.Dsl.$name description must be a literal string so RailsHx can generate deterministic Rails tests.', expr.pos);
				null;
		}
	}

	static function railsTestBodyParam(expr:TypedExpr, name:String):Null<TypedExpr> {
		return switch (unwrapTypedExpr(expr).expr) {
			case TFunction(fn):
				if (fn.args.length != 0) {
					Context.error('rails.test.Dsl.$name body must be a zero-argument lambda.', expr.pos);
					null;
				} else {
					fn.expr;
				}
			case _:
				Context.error('rails.test.Dsl.$name body must be an inline zero-argument lambda, for example () -> { ... }.', expr.pos);
				null;
		}
	}

	static function validateRailsTestDescription(description:Null<String>, pos:Position, seen:Map<String, Position>):Void {
		if (description == null) {
			return;
		}
		if (description.length == 0 || StringTools.trim(description) != description) {
			Context.error("RailsHx test descriptions must be non-empty strings without leading or trailing whitespace.", pos);
			return;
		}
		if (description.indexOf("\n") != -1 || description.indexOf("\r") != -1 || description.indexOf("\t") != -1) {
			Context.error("RailsHx test descriptions must stay on one line.", pos);
			return;
		}
		if (seen.exists(description)) {
			Context.error('Duplicate RailsHx test description "$description" in the same @:railsTest class.', pos);
			return;
		}
		seen.set(description, pos);
	}

	static function compileRailsTestDecl(decl:RailsTestDecl, adapter:RailsTestAdapter):RubyStatement {
		return withLocalNameScope([], () -> {
			return withRailsTestAdapter(adapter, () -> RubyRawStatement(renderRailsTestBlock(decl.kind, decl.description, decl.body, adapter)));
		});
	}

	static function withRailsTestAdapter<T>(adapter:RailsTestAdapter, run:Void->T):T {
		var previous = currentRailsTestAdapter;
		currentRailsTestAdapter = adapter;
		var result = run();
		currentRailsTestAdapter = previous;
		return result;
	}

	static function renderRailsTestBlock(kind:String, description:Null<String>, bodyExpr:TypedExpr, adapter:RailsTestAdapter):String {
		var body = renderStatements(compileRubyBlockBody(bodyExpr));
		var lines = switch (adapter) {
			case RailsMinitest:
				switch (kind) {
					case "test":
						[
							"test " + quoteRubyStringForCode(description == null ? "unnamed test" : description) + " do"
						];
					case "setup" | "teardown":
						[kind + " do"];
					case _:
						[kind + " do"];
				}
			case RailsRspec:
				switch (kind) {
					case "test":
						[
							"it " + quoteRubyStringForCode(description == null ? "unnamed test" : description) + " do"
						];
					case "setup":
						["before do"];
					case "teardown":
						["after do"];
					case _:
						[kind + " do"];
				}
		}
		appendIndentedLines(lines, body, 1);
		lines.push("end");
		return lines.join("\n");
	}

	function railsTemplateSourceBody(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Null<String> {
		var source = metaStringParam(classType.meta, ":railsTemplate", 1);
		if (source != null) {
			var path = Path.normalize(Path.join([Path.directory(Context.getPosInfos(classType.pos).file), source]));
			if (!FileSystem.exists(path)) {
				Context.error("@:railsTemplate source file not found: " + path, classType.pos);
				return null;
			}
			return File.getContent(path);
		}
		var astMethod = metaStringParam(classType.meta, ":railsTemplateAst", 0);
		if (astMethod != null) {
			return railsTemplateAstBody(classType, funcFields, astMethod);
		}
		for (field in varFields) {
			if (!field.isStatic || ["body", "erb", "template"].indexOf(field.field.name) == -1) {
				continue;
			}
			var expr = field.getDefaultUntypedExpr();
			if (expr == null) {
				continue;
			}
			return switch (expr.expr) {
				case EConst(CString(value, _)): value;
				case _:
					Context.error("@:railsTemplate static body/erb/template field must be a string literal.", expr.pos);
					null;
			}
		}
		return null;
	}

	function railsTemplateAstBody(classType:ClassType, funcFields:Array<ClassFuncData>, methodName:String):Null<String> {
		for (field in funcFields) {
			if (!field.isStatic || field.field.name != methodName) {
				continue;
			}
			if (field.expr == null) {
				Context.error("@:railsTemplateAst method must have a body.", field.field.pos);
				return null;
			}
			var scope = templateScopeFor(classType, field, funcFields);
			var node = reflaxe.ruby.rails.RailsTemplateStatementPolicy.returnedMarkup(field.expr);
			if (node == null) {
				Context.error("@:railsTemplateAst method must return a rails.action_view.HtmlNode expression.", field.field.pos);
				return null;
			}
			return RubyStringLiteral.withErbTagSafety(() -> lowerTemplateNode(reflaxe.ruby.rails.RailsTemplateSinkPolicy.checked(node), scope));
		}
		Context.error('@:railsTemplateAst could not find static method "$methodName".', classType.pos);
		return null;
	}

	static function templateScopeFor(classType:ClassType, field:ClassFuncData, funcFields:Array<ClassFuncData>):RailsTemplateScope {
		var localNames:Map<Int, String> = [];
		var localObjectNames:Map<Int, String> = [];
		for (arg in field.args) {
			if (arg.tvar != null) {
				var argName = arg.getName();
				localNames.set(arg.tvar.id, RubyNaming.toLocalName(argName));
				if (argName == "locals") {
					localObjectNames.set(arg.tvar.id, argName);
				}
			}
		}
		return {localNames: localNames, localObjectNames: localObjectNames, viewHelpers: templateViewHelpers(classType, funcFields, field.field.name)};
	}

	static function templateViewHelpers(classType:ClassType, funcFields:Array<ClassFuncData>, renderMethodName:String):Map<String, RailsTemplateHelper> {
		var helpers:Map<String, RailsTemplateHelper> = [];
		var owner = fullTypeName(classType.pack, classType.name);
		for (helper in funcFields) {
			if (!helper.isStatic
				|| helper.field.name == renderMethodName
				|| helper.expr == null
				|| hasMeta(helper.field.meta, ":rubyExternStub")) {
				continue;
			}
			var returned = reflaxe.ruby.rails.RailsTemplateStatementPolicy.helperReturn(helper.expr);
			var body = reflaxe.ruby.rails.RailsTemplateSinkPolicy.checked(returned.body);
			if (body == null) {
				continue;
			}
			helpers.set(templateViewHelperKey(owner, helper.field.name), {
				owner: owner,
				field: helper.field,
				args: helper.args,
				body: body,
				droppedStatement: returned.statement,
				ret: helper.ret
			});
		}
		return helpers;
	}

	static function templateViewHelperKey(owner:String, fieldName:String):String {
		return owner + "." + fieldName;
	}

	static function unwrapTemplateExpr(expr:TypedExpr):TypedExpr {
		return switch (expr.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): unwrapTemplateExpr(inner);
			case _: expr;
		}
	}

	static function lowerTemplateNode(expr:TypedExpr, scope:RailsTemplateScope):String {
		var node = unwrapTemplateExpr(expr);
		var helperNode = templateViewHelperNode(node, scope);
		if (helperNode != null) {
			return helperNode;
		}
		return switch (node.expr) {
			case TCall(fn, params):
				switch (templateCtorName(fn, "HtmlNode")) {
					case "Text":
						if (params.length != 1) {
							Context.error("HtmlNode.Text expects one argument.", node.pos);
							"";
						} else {
							RubyStringLiteral.neutralizeErbInMarkupText(expectTemplateString(params[0], "HtmlNode.Text expects a string literal."));
						}
					case "ExprText":
						if (params.length != 1) {
							Context.error("HtmlNode.ExprText expects one argument.", node.pos);
							"";
						} else {
							// An HtmlNode value is compile-time markup, so it is lowered as a
							// child node (HHX tag, `H.*` call, or view helper), never printed.
							isTemplateHtmlNodeType(params[0].t) ? lowerTemplateNode(params[0], scope) : "<%= " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "Fragment":
						if (params.length != 1) {
							Context.error("HtmlNode.Fragment expects one children array.", node.pos);
							"";
						} else {
							var out = "";
							for (child in expectTemplateArray(params[0], "HtmlNode.Fragment expects an array literal.")) {
								out += lowerTemplateNode(child, scope);
							}
							out;
						}
					case "DoctypeHtml":
						if (params.length != 0) {
							Context.error("HtmlNode.DoctypeHtml expects no arguments.", node.pos);
							"";
						} else {
							"<!DOCTYPE html>";
						}
					case "Element":
						if (params.length != 3) {
							Context.error("HtmlNode.Element expects name, attrs, and children arguments.", node.pos);
							"";
						} else {
							var name = expectTemplateMarkupName(params[0], "HtmlNode.Element name");
							var attrs = expectTemplateArray(params[1], "HtmlNode.Element attrs must be an array literal.");
							var children = expectTemplateArray(params[2], "HtmlNode.Element children must be an array literal.");
							lowerTemplateElement(name, attrs, children, scope);
						}
					case "If":
						if (params.length != 3) {
							Context.error("HtmlNode.If expects cond, thenBranch, and elseBranch arguments.", node.pos);
							"";
						} else {
							lowerTemplateIf(params[0], params[1], params[2], scope);
						}
					case "For":
						if (params.length != 2) {
							Context.error("HtmlNode.For expects items and render arguments.", node.pos);
							"";
						} else {
							lowerTemplateFor(params[0], params[1], scope);
						}
					case "Partial":
						if (params.length != 2) {
							Context.error("HtmlNode.Partial expects template and locals arguments.", node.pos);
							"";
						} else {
							lowerTemplatePartial(params[0], params[1], scope);
						}
					case "Component":
						if (params.length != 4) {
							Context.error("HtmlNode.Component expects template, locals, slotName, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateComponent(params[0], params[1], params[2], params[3], scope);
						}
					case "ComponentRef":
						if (params.length != 3) {
							Context.error("HtmlNode.ComponentRef expects component, locals, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateComponentRef(params[0], params[1], params[2], scope);
						}
					case "LinkTo":
						if (params.length != 3) {
							Context.error("HtmlNode.LinkTo expects label, url, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateLinkTo(params[0], params[1], params[2], scope);
						}
					case "LinkToBlock":
						if (params.length != 3) {
							Context.error("HtmlNode.LinkToBlock expects url, attrs, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateLinkToBlock(params[0], params[1], params[2], scope);
						}
					case "ImageTag":
						if (params.length != 2) {
							Context.error("HtmlNode.ImageTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateImageTag(params[0], params[1], scope);
						}
					case "PictureTag":
						if (params.length != 2) {
							Context.error("HtmlNode.PictureTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplatePictureTag(params[0], params[1], scope);
						}
					case "FaviconLinkTag":
						if (params.length != 2) {
							Context.error("HtmlNode.FaviconLinkTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFaviconLinkTag(params[0], params[1], scope);
						}
					case "PreloadLinkTag":
						if (params.length != 2) {
							Context.error("HtmlNode.PreloadLinkTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplatePreloadLinkTag(params[0], params[1], scope);
						}
					case "JavascriptIncludeTag":
						if (params.length != 2) {
							Context.error("HtmlNode.JavascriptIncludeTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateJavascriptIncludeTag(params[0], params[1], scope);
						}
					case "JavascriptTag":
						if (params.length != 2) {
							Context.error("HtmlNode.JavascriptTag expects content and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateJavascriptTag(params[0], params[1], scope);
						}
					case "AutoDiscoveryLinkTag":
						if (params.length != 3) {
							Context.error("HtmlNode.AutoDiscoveryLinkTag expects feed type, url, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateAutoDiscoveryLinkTag(params[0], params[1], params[2], scope);
						}
					case "AudioTag":
						if (params.length != 2) {
							Context.error("HtmlNode.AudioTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateAudioTag(params[0], params[1], scope);
						}
					case "VideoTag":
						if (params.length != 2) {
							Context.error("HtmlNode.VideoTag expects source and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateVideoTag(params[0], params[1], scope);
						}
					case "MailTo":
						if (params.length != 3) {
							Context.error("HtmlNode.MailTo expects email, label, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateMailTo(params[0], params[1], params[2], scope);
						}
					case "PhoneTo":
						if (params.length != 3) {
							Context.error("HtmlNode.PhoneTo expects phone, label, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplatePhoneTo(params[0], params[1], params[2], scope);
						}
					case "SmsTo":
						if (params.length != 3) {
							Context.error("HtmlNode.SmsTo expects phone, label, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateSmsTo(params[0], params[1], params[2], scope);
						}
					case "Pluralize":
						if (params.length != 3) {
							Context.error("HtmlNode.Pluralize expects count, singular, and plural arguments.", node.pos);
							"";
						} else {
							lowerTemplatePluralize(params[0], params[1], params[2], scope);
						}
					case "SimpleFormat":
						if (params.length != 2) {
							Context.error("HtmlNode.SimpleFormat expects text and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateSimpleFormat(params[0], params[1], scope);
						}
					case "Truncate":
						if (params.length != 3) {
							Context.error("HtmlNode.Truncate expects text, length, and omission arguments.", node.pos);
							"";
						} else {
							lowerTemplateTruncate(params[0], params[1], params[2], scope);
						}
					case "Excerpt":
						if (params.length != 4) {
							Context.error("HtmlNode.Excerpt expects text, phrase, radius, and omission arguments.", node.pos);
							"";
						} else {
							lowerTemplateExcerpt(params[0], params[1], params[2], params[3], scope);
						}
					case "Highlight":
						if (params.length != 4) {
							Context.error("HtmlNode.Highlight expects text, phrase, highlighter, and sanitize arguments.", node.pos);
							"";
						} else {
							lowerTemplateHighlight(params[0], params[1], params[2], params[3], scope);
						}
					case "WordWrap":
						if (params.length != 3) {
							Context.error("HtmlNode.WordWrap expects text, lineWidth, and breakSequence arguments.", node.pos);
							"";
						} else {
							lowerTemplateWordWrap(params[0], params[1], params[2], scope);
						}
					case "Sanitize":
						if (params.length != 3) {
							Context.error("HtmlNode.Sanitize expects html, tags, and attributes arguments.", node.pos);
							"";
						} else {
							lowerTemplateSanitize(params[0], params[1], params[2], scope);
						}
					case "SanitizeCss":
						if (params.length != 1) {
							Context.error("HtmlNode.SanitizeCss expects one style argument.", node.pos);
							"";
						} else {
							"<%= sanitize_css " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "StripTags":
						if (params.length != 1) {
							Context.error("HtmlNode.StripTags expects one html argument.", node.pos);
							"";
						} else {
							"<%= strip_tags " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "StripLinks":
						if (params.length != 1) {
							Context.error("HtmlNode.StripLinks expects one html argument.", node.pos);
							"";
						} else {
							"<%= strip_links " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "ToSentence":
						if (params.length != 4) {
							Context.error("HtmlNode.ToSentence expects items, wordsConnector, twoWordsConnector, and lastWordConnector arguments.", node.pos);
							"";
						} else {
							lowerTemplateToSentence(params[0], params[1], params[2], params[3], scope);
						}
					case "EscapeOnce":
						if (params.length != 1) {
							Context.error("HtmlNode.EscapeOnce expects one html argument.", node.pos);
							"";
						} else {
							"<%= escape_once " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "CdataSection":
						if (params.length != 1) {
							Context.error("HtmlNode.CdataSection expects one content argument.", node.pos);
							"";
						} else {
							"<%= cdata_section " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "SafeJoin":
						if (params.length != 2) {
							Context.error("HtmlNode.SafeJoin expects items and separator arguments.", node.pos);
							"";
						} else {
							lowerTemplateSafeJoin(params[0], params[1], scope);
						}
					case "TokenList":
						if (params.length != 1) {
							Context.error("HtmlNode.TokenList expects one tokens argument.", node.pos);
							"";
						} else {
							"<%= token_list " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "ClassNames":
						if (params.length != 1) {
							Context.error("HtmlNode.ClassNames expects one tokens argument.", node.pos);
							"";
						} else {
							"<%= class_names " + printTemplateExpr(params[0], scope) + " %>";
						}
					case "Cycle":
						if (params.length != 2) {
							Context.error("HtmlNode.Cycle expects values and name arguments.", node.pos);
							"";
						} else {
							lowerTemplateCycle(params[0], params[1], scope);
						}
					case "CurrentCycle":
						if (params.length != 1) {
							Context.error("HtmlNode.CurrentCycle expects one name argument.", node.pos);
							"";
						} else {
							lowerTemplateCurrentCycle(params[0]);
						}
					case "ResetCycle":
						if (params.length != 1) {
							Context.error("HtmlNode.ResetCycle expects one name argument.", node.pos);
							"";
						} else {
							lowerTemplateResetCycle(params[0]);
						}
					case "TimeAgoInWords":
						if (params.length != 2) {
							Context.error("HtmlNode.TimeAgoInWords expects fromTime and includeSeconds arguments.", node.pos);
							"";
						} else {
							lowerTemplateTimeAgoInWords(params[0], params[1], scope);
						}
					case "DistanceOfTimeInWords":
						if (params.length != 3) {
							Context.error("HtmlNode.DistanceOfTimeInWords expects fromTime, toTime, and includeSeconds arguments.", node.pos);
							"";
						} else {
							lowerTemplateDistanceOfTimeInWords(params[0], params[1], params[2], scope);
						}
					case "TimeTag":
						if (params.length != 3) {
							Context.error("HtmlNode.TimeTag expects time, label, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateTimeTag(params[0], params[1], params[2], scope);
						}
					case "NumberToCurrency":
						if (params.length != 3) {
							Context.error("HtmlNode.NumberToCurrency expects number, unit, and precision arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToCurrency(params[0], params[1], params[2], scope);
						}
					case "NumberToPercentage":
						if (params.length != 2) {
							Context.error("HtmlNode.NumberToPercentage expects number and precision arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToPercentage(params[0], params[1], scope);
						}
					case "NumberToHuman":
						if (params.length != 2) {
							Context.error("HtmlNode.NumberToHuman expects number and precision arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToHuman(params[0], params[1], scope);
						}
					case "NumberToHumanSize":
						if (params.length != 2) {
							Context.error("HtmlNode.NumberToHumanSize expects number and precision arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToHumanSize(params[0], params[1], scope);
						}
					case "NumberWithPrecision":
						if (params.length != 6) {
							Context.error("HtmlNode.NumberWithPrecision expects number, precision, significant, delimiter, separator, and stripInsignificantZeros arguments.",
								node.pos);
							"";
						} else {
							lowerTemplateNumberWithPrecision(params[0], params[1], params[2], params[3], params[4], params[5], scope);
						}
					case "NumberWithDelimiter":
						if (params.length != 3) {
							Context.error("HtmlNode.NumberWithDelimiter expects number, delimiter, and separator arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberWithDelimiter(params[0], params[1], params[2], scope);
						}
					case "NumberToDelimited":
						if (params.length != 3) {
							Context.error("HtmlNode.NumberToDelimited expects number, delimiter, and separator arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToDelimited(params[0], params[1], params[2], scope);
						}
					case "NumberToPhone":
						if (params.length != 5) {
							Context.error("HtmlNode.NumberToPhone expects number, areaCode, delimiter, extension, and countryCode arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberToPhone(params[0], params[1], params[2], params[3], params[4], scope);
						}
					case "ButtonTag":
						if (params.length != 2) {
							Context.error("HtmlNode.ButtonTag expects content and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateButtonTag(params[0], params[1], scope);
						}
					case "SubmitTag":
						if (params.length != 2) {
							Context.error("HtmlNode.SubmitTag expects value and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateSubmitTag(params[0], params[1], scope);
						}
					case "TextFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.TextFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateTextFieldTag(params[0], params[1], params[2], scope);
						}
					case "SearchFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.SearchFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateSearchFieldTag(params[0], params[1], params[2], scope);
						}
					case "EmailFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.EmailFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateEmailFieldTag(params[0], params[1], params[2], scope);
						}
					case "TelephoneFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.TelephoneFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateTelephoneFieldTag(params[0], params[1], params[2], scope);
						}
					case "UrlFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.UrlFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateUrlFieldTag(params[0], params[1], params[2], scope);
						}
					case "NumberFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.NumberFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateNumberFieldTag(params[0], params[1], params[2], scope);
						}
					case "RangeFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.RangeFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateRangeFieldTag(params[0], params[1], params[2], scope);
						}
					case "ColorFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.ColorFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateColorFieldTag(params[0], params[1], params[2], scope);
						}
					case "DateFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.DateFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateDateFieldTag(params[0], params[1], params[2], scope);
						}
					case "TimeFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.TimeFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateTimeFieldTag(params[0], params[1], params[2], scope);
						}
					case "DatetimeFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.DatetimeFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateDatetimeFieldTag(params[0], params[1], params[2], scope);
						}
					case "MonthFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.MonthFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateMonthFieldTag(params[0], params[1], params[2], scope);
						}
					case "WeekFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.WeekFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateWeekFieldTag(params[0], params[1], params[2], scope);
						}
					case "PasswordFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.PasswordFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplatePasswordFieldTag(params[0], params[1], params[2], scope);
						}
					case "HiddenFieldTag":
						if (params.length != 3) {
							Context.error("HtmlNode.HiddenFieldTag expects name, value, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateHiddenFieldTag(params[0], params[1], params[2], scope);
						}
					case "FileFieldTag":
						if (params.length != 2) {
							Context.error("HtmlNode.FileFieldTag expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFileFieldTag(params[0], params[1], scope);
						}
					case "TextAreaTag":
						if (params.length != 3) {
							Context.error("HtmlNode.TextAreaTag expects name, content, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateTextAreaTag(params[0], params[1], params[2], scope);
						}
					case "CheckBoxTag":
						if (params.length != 4) {
							Context.error("HtmlNode.CheckBoxTag expects name, value, checked, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateCheckBoxTag(params[0], params[1], params[2], params[3], scope);
						}
					case "RadioButtonTag":
						if (params.length != 4) {
							Context.error("HtmlNode.RadioButtonTag expects name, value, checked, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateRadioButtonTag(params[0], params[1], params[2], params[3], scope);
						}
					case "ButtonTo":
						if (params.length != 3) {
							Context.error("HtmlNode.ButtonTo expects label, url, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateButtonTo(params[0], params[1], params[2], scope);
						}
					case "ButtonToBlock":
						if (params.length != 3) {
							Context.error("HtmlNode.ButtonToBlock expects url, attrs, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateButtonToBlock(params[0], params[1], params[2], scope);
						}
					case "CsrfMetaTags":
						if (params.length != 0) {
							Context.error("HtmlNode.CsrfMetaTags expects no arguments.", node.pos);
							"";
						} else {
							"<%= csrf_meta_tags %>";
						}
					case "CspMetaTag":
						if (params.length != 0) {
							Context.error("HtmlNode.CspMetaTag expects no arguments.", node.pos);
							"";
						} else {
							"<%= csp_meta_tag %>";
						}
					case "StylesheetLinkTag":
						if (params.length != 2) {
							Context.error("HtmlNode.StylesheetLinkTag expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateStylesheetLinkTag(params[0], params[1], scope);
						}
					case "JavascriptImportmapTags":
						if (params.length != 0) {
							Context.error("HtmlNode.JavascriptImportmapTags expects no arguments.", node.pos);
							"";
						} else {
							"<%= javascript_importmap_tags %>";
						}
					case "TurboStreamFrom":
						if (params.length != 1) {
							Context.error("HtmlNode.TurboStreamFrom expects one stream argument.", node.pos);
							"";
						} else {
							lowerTemplateTurboStreamFrom(params[0]);
						}
					case "TurboFrame":
						if (params.length != 3) {
							Context.error("HtmlNode.TurboFrame expects id, attrs, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateTurboFrame(params[0], params[1], params[2], scope);
						}
					case "Yield":
						if (params.length != 0) {
							Context.error("HtmlNode.Yield expects no arguments.", node.pos);
							"";
						} else {
							"<%= yield %>";
						}
					case "ContentFor":
						if (params.length != 2) {
							Context.error("HtmlNode.ContentFor expects name and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateContentFor(params[0], params[1], scope);
						}
					case "YieldContent":
						if (params.length != 1) {
							Context.error("HtmlNode.YieldContent expects one name argument.", node.pos);
							"";
						} else {
							"<%= yield " + rubySymbolLiteral(expectTemplateString(params[0], "HtmlNode.YieldContent name must be a string literal.")) + " %>";
						}
					case "FormWith":
						if (params.length != 4) {
							Context.error("HtmlNode.FormWith expects url, scope, attrs, and children arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormWith(params[0], params[1], params[2], params[3], scope);
						}
					case "FormHiddenField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormHiddenField expects name and value arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormHiddenField(params[0], params[1], scope);
						}
					case "FormLabel":
						if (params.length != 3) {
							Context.error("HtmlNode.FormLabel expects name, text, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormLabel(params[0], params[1], params[2], scope);
						}
					case "FormTextField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormTextField expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormTextField(params[0], params[1], scope);
						}
					case "FormSearchField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormSearchField expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormSearchField(params[0], params[1], scope);
						}
					case "FormEmailField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormEmailField expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormEmailField(params[0], params[1], scope);
						}
					case "FormPasswordField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormPasswordField expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormPasswordField(params[0], params[1], scope);
						}
					case "FormFileField":
						if (params.length != 2) {
							Context.error("HtmlNode.FormFileField expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormFileField(params[0], params[1], scope);
						}
					case "FormTextArea":
						if (params.length != 2) {
							Context.error("HtmlNode.FormTextArea expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormTextArea(params[0], params[1], scope);
						}
					case "FormCheckBox":
						if (params.length != 2) {
							Context.error("HtmlNode.FormCheckBox expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormCheckBox(params[0], params[1], scope);
						}
					case "FormSelect":
						if (params.length != 3) {
							Context.error("HtmlNode.FormSelect expects name, options, and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormSelect(params[0], params[1], params[2], scope);
						}
					case "FormFieldErrors":
						if (params.length != 2) {
							Context.error("HtmlNode.FormFieldErrors expects name and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormFieldErrors(params[0], params[1], scope);
						}
					case "FormSubmit":
						if (params.length != 2) {
							Context.error("HtmlNode.FormSubmit expects text and attrs arguments.", node.pos);
							"";
						} else {
							lowerTemplateFormSubmit(params[0], params[1], scope);
						}
					case other:
						Context.error('Unsupported HtmlNode constructor "$other" in @:railsTemplateAst.', node.pos);
						"";
				}
			case TField(_, FEnum(_, _)):
				switch (templateCtorName(node, "HtmlNode")) {
					case "DoctypeHtml":
						"<!DOCTYPE html>";
					case "CsrfMetaTags":
						"<%= csrf_meta_tags %>";
					case "CspMetaTag":
						"<%= csp_meta_tag %>";
					case "JavascriptImportmapTags":
						"<%= javascript_importmap_tags %>";
					case "Yield":
						"<%= yield %>";
					case other:
						Context.error('Unsupported zero-argument HtmlNode constructor "$other" in @:railsTemplateAst.', node.pos);
						"";
				}
			case TBlock(exprs):
				// A block is one node: a statement before it is rejected, not dropped.
				var blockNode = reflaxe.ruby.rails.RailsTemplateStatementPolicy.blockNode(exprs);
				if (blockNode == null) {
					Context.error("@:railsTemplateAst node block is empty.", node.pos);
					"";
				} else {
					lowerTemplateNode(blockNode, scope);
				}
			case _:
				Context.error("@:railsTemplateAst expected a rails.action_view.HtmlNode constructor expression.", node.pos);
				"";
		}
	}

	static function lowerTemplateElement(name:String, attrs:Array<TypedExpr>, children:Array<TypedExpr>, scope:RailsTemplateScope):String {
		var out = "<" + name;
		for (attr in attrs) {
			out += lowerTemplateAttr(attr, scope);
		}
		if (children.length == 0 && isVoidHtmlElement(name)) {
			return out + ">";
		}
		out += ">";
		for (child in children) {
			out += lowerTemplateNode(child, scope);
		}
		return out + "</" + name + ">";
	}

	static function lowerTemplateAttr(expr:TypedExpr, scope:RailsTemplateScope):String {
		var attr = unwrapTemplateExpr(expr);
		return switch (attr.expr) {
			case TCall(fn, params):
				switch (templateCtorName(fn, "HtmlAttr")) {
					case "Static":
						if (params.length != 2) {
							Context.error("HtmlAttr.Static expects name and value arguments.", attr.pos);
							"";
						} else {" "
							+ expectTemplateMarkupName(params[0], "HtmlAttr.Static name")
							+ "="
							+ RubyStringLiteral.quoteHtmlAttr(expectTemplateString(params[1], "HtmlAttr.Static value must be a string literal."), true);
						}
					case "Bool":
						if (params.length != 1) {
							Context.error("HtmlAttr.Bool expects one name argument.", attr.pos);
							"";
						} else {
							" " + expectTemplateMarkupName(params[0], "HtmlAttr.Bool name");
						}
					case "Expr":
						if (params.length != 2) {
							Context.error("HtmlAttr.Expr expects name and value arguments.", attr.pos);
							"";
						} else {
							var name = expectTemplateMarkupName(params[0], "HtmlAttr.Expr name");
							var staticValue = templateStaticString(params[1]);
							if (staticValue != null) {
								" " + name + "=" + RubyStringLiteral.quoteHtmlAttr(staticValue, false);
							} else {
								" " + name + "=\"<%= " + printTemplateExpr(params[1], scope) + " %>\"";
							}
						}
					case other:
						Context.error('Unsupported HtmlAttr constructor "$other" in @:railsTemplateAst.', attr.pos);
						"";
				}
			case _:
				Context.error("@:railsTemplateAst expected a rails.action_view.HtmlAttr constructor expression.", attr.pos);
				"";
		}
	}

	static function lowerTemplateIf(cond:TypedExpr, thenBranch:TypedExpr, elseBranch:TypedExpr, scope:RailsTemplateScope):String {
		var out = "<% if " + printTemplateExpr(cond, scope) + " %>" + lowerTemplateNode(thenBranch, scope);
		var unwrappedElse = unwrapTemplateExpr(elseBranch);
		switch (unwrappedElse.expr) {
			case TConst(TNull):
			case _:
				out += "<% else %>" + lowerTemplateNode(unwrappedElse, scope);
		}
		return out + "<% end %>";
	}

	static function lowerTemplateFor(items:TypedExpr, render:TypedExpr, scope:RailsTemplateScope):String {
		var fn = unwrapTemplateExpr(render);
		return switch (fn.expr) {
			case TFunction(func):
				if (func.args.length != 1) {
					Context.error("HtmlNode.For render function must take exactly one argument.", fn.pos);
					"";
				} else {
					var binder = func.args[0].v;
					var nextScope = cloneTemplateScope(scope);
					var binderName = RubyNaming.toLocalName(haxeSourceLocalName(binder.name));
					nextScope.localNames.set(binder.id, binderName);
					var body = reflaxe.ruby.rails.RailsTemplateStatementPolicy.returnedMarkup(func.expr);
					if (body == null) {
						Context.error("HtmlNode.For render function must return a HtmlNode.", fn.pos);
						"";
					} else {"<% "
						+ printTemplateExpr(items, scope)
						+ ".each do |"
						+ binderName
						+ "| %>"
						+ lowerTemplateNode(body, nextScope)
						+ "<% end %>";
					}
				}
			case _:
				Context.error("HtmlNode.For render argument must be an inline function.", fn.pos);
				"";
		}
	}

	static function lowerTemplateFormWith(url:TypedExpr, scopeExpr:TypedExpr, attrs:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var formVar = "form";
		var helperArgs = [
			"url: " + printTemplateExpr(url, scope),
			"scope: " + rubySymbolLiteral(expectTemplateString(scopeExpr, "HtmlNode.FormWith scope must be a string literal."))
		];
		helperArgs = helperArgs.concat(lowerTemplateHelperAttrs(attrs, scope));
		var formScope = cloneTemplateScope(scope);
		formScope.formBuilderName = formVar;
		// Always assigned: a nested form with a literal scope must not inherit
		// the model of an outer typed form.
		formScope.formScopeModel = reflaxe.ruby.rails.RailsFormScopePolicy.scopeModel(scopeExpr);
		var out = "<%= form_with " + helperArgs.join(", ") + " do |" + formVar + "| %>";
		for (child in expectTemplateArray(childrenExpr, "HtmlNode.FormWith children must be an array literal.")) {
			out += lowerTemplateNode(child, formScope);
		}
		return out + "<% end %>";
	}

	static function lowerTemplateFormHiddenField(name:TypedExpr, value:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		return "<%= "
			+ form
			+ ".hidden_field "
			+ rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.hiddenField name must be a string literal or RailsHx model field ref."))
			+ ", value: "
			+ printTemplateExpr(value, scope)
			+ " %>";
	}

	static function lowerTemplateFormLabel(name:TypedExpr, text:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.label name must be a string literal or RailsHx model field ref.")),
			printTemplateExpr(text, scope)
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".label " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormTextField(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.textField name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".text_field " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormSearchField(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.searchField name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".search_field " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormEmailField(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.emailField name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".email_field " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormPasswordField(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.passwordField name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".password_field " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormFileField(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope,
				"H.fileField name must be a string literal, RailsHx model field ref, or RailsHx attachment ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".file_field " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormTextArea(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.textArea name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".text_area " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormCheckBox(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.checkBox name must be a string literal or RailsHx model field ref."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".check_box " + args.join(", ") + " %>";
	}

	static function lowerTemplateFormSelect(name:TypedExpr, options:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var selectAttrs = lowerTemplateSelectAttrs(attrs, scope);
		var args = [
			rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.select name must be a string literal or RailsHx model field ref.")),
			lowerTemplateSelectOptions(options, scope)
		];
		if (selectAttrs.options.length > 0 || selectAttrs.html.length > 0) {
			args.push("{" + selectAttrs.options.join(", ") + "}");
		}
		if (selectAttrs.html.length > 0) {
			args.push("{" + selectAttrs.html.join(", ") + "}");
		}
		return "<%= " + form + ".select " + args.join(", ") + " %>";
	}

	static function lowerTemplateSelectOptions(options:TypedExpr, scope:RailsTemplateScope):String {
		var pairs = [
			for (option in expectTemplateArray(options, "HtmlNode.FormSelect options must be an array literal."))
				lowerTemplateSelectOption(option, scope)
		];
		return "[" + pairs.join(", ") + "]";
	}

	static function lowerTemplateSelectOption(option:TypedExpr, scope:RailsTemplateScope):String {
		var label:Null<TypedExpr> = null;
		var value:Null<TypedExpr> = null;
		switch (unwrapTemplateExpr(option).expr) {
			case TObjectDecl(fields):
				for (field in fields) {
					switch (field.name) {
						case "label":
							label = field.expr;
						case "value":
							value = field.expr;
						case other:
							Context.error('HtmlNode.FormSelect option field "$other" is not supported; use label and value.', field.expr.pos);
					}
				}
			case _:
				Context.error("HtmlNode.FormSelect options must contain object literals with label and value fields.", option.pos);
		}
		var labelExpr = switch (label) {
			case null:
				Context.error("HtmlNode.FormSelect option literals must include label and value fields.", option.pos);
				option;
			case expr:
				expr;
		}
		var valueExpr = switch (value) {
			case null:
				Context.error("HtmlNode.FormSelect option literals must include label and value fields.", option.pos);
				option;
			case expr:
				expr;
		}
		return "[" + printTemplateExpr(labelExpr, scope) + ", " + printTemplateExpr(valueExpr, scope) + "]";
	}

	static function lowerTemplateSelectAttrs(attrs:TypedExpr, scope:RailsTemplateScope):{options:Array<String>, html:Array<String>} {
		var optionAttrs:Array<String> = [];
		var htmlAttrs:Array<String> = [];
		var dataAttrs:Array<String> = [];
		var ariaAttrs:Array<String> = [];
		for (attr in expectTemplateArray(attrs, "HtmlNode.FormSelect attrs must be an array literal.")) {
			var unwrapped = unwrapTemplateExpr(attr);
			switch (unwrapped.expr) {
				case TCall(fn, params):
					switch (templateCtorName(fn, "HtmlAttr")) {
						case "Static":
							if (params.length != 2) {
								Context.error("HtmlAttr.Static expects name and value arguments.", unwrapped.pos);
							} else {
								addTemplateSelectAttr(optionAttrs, htmlAttrs, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Static name must be a string literal."),
									quoteRubyStringForCode(expectTemplateString(params[1], "HtmlAttr.Static value must be a string literal.")));
							}
						case "Bool":
							if (params.length != 1) {
								Context.error("HtmlAttr.Bool expects one name argument.", unwrapped.pos);
							} else {
								addTemplateSelectAttr(optionAttrs, htmlAttrs, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Bool name must be a string literal."), "true");
							}
						case "Expr":
							if (params.length != 2) {
								Context.error("HtmlAttr.Expr expects name and value arguments.", unwrapped.pos);
							} else {
								addTemplateSelectAttr(optionAttrs, htmlAttrs, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Expr name must be a string literal."), printTemplateExpr(params[1], scope));
							}
						case other:
							Context.error('Unsupported HtmlAttr constructor "$other" for HtmlNode.FormSelect.', unwrapped.pos);
					}
				case _:
					Context.error("HtmlNode.FormSelect attrs must contain HtmlAttr constructor expressions.", unwrapped.pos);
			}
		}
		if (dataAttrs.length > 0) {
			htmlAttrs.push("data: {" + dataAttrs.join(", ") + "}");
		}
		if (ariaAttrs.length > 0) {
			htmlAttrs.push("aria: {" + ariaAttrs.join(", ") + "}");
		}
		return {options: optionAttrs, html: htmlAttrs};
	}

	static function addTemplateSelectAttr(optionAttrs:Array<String>, htmlAttrs:Array<String>, dataAttrs:Array<String>, ariaAttrs:Array<String>, name:String,
			value:String):Void {
		switch (name) {
			case "selected" | "prompt" | "include_blank" | "include-blank":
				optionAttrs.push(helperKwargName(name) + ": " + value);
			case _:
				addTemplateHelperAttr(htmlAttrs, dataAttrs, ariaAttrs, name, value);
		}
	}

	static function lowerTemplateFormFieldErrors(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, name);
		var fieldName = rubySymbolLiteral(expectTemplateFormFieldName(name, scope, "H.fieldErrors name must be a string literal or RailsHx model field ref."));
		var attrText = [
			for (attr in expectTemplateArray(attrs, "HtmlNode.FormFieldErrors attrs must be an array literal."))
				lowerTemplateAttr(attr, scope)
		].join("");
		var errors = "(" + form + ".object.respond_to?(:errors) ? " + form + ".object.errors[" + fieldName + "] : [])";
		return "<% " + errors + ".each do |message| %><p" + attrText + "><%= message %></p><% end %>";
	}

	static function lowerTemplateFormSubmit(text:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var form = requireFormBuilder(scope, text);
		var args = [printTemplateExpr(text, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= " + form + ".submit " + args.join(", ") + " %>";
	}

	static function requireFormBuilder(scope:RailsTemplateScope, expr:TypedExpr):String {
		if (scope.formBuilderName == null) {
			Context.error("Rails form field helpers must be used inside <form_with> or H.formWith(...).", expr.pos);
			return "form";
		}
		return scope.formBuilderName;
	}

	static function lowerTemplateLinkTo(label:TypedExpr, url:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(label, scope), printTemplateExpr(url, scope)];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (kwargs.length > 0) {
			args = args.concat(kwargs);
		}
		return "<%= link_to " + args.join(", ") + " %>";
	}

	static function lowerTemplateLinkToBlock(url:TypedExpr, attrs:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(url, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		var out = "<%= link_to " + args.join(", ") + " do %>";
		for (child in expectTemplateArray(childrenExpr, "HtmlNode.LinkToBlock children must be an array literal.")) {
			out += lowerTemplateNode(child, scope);
		}
		return out + "<% end %>";
	}

	static function lowerTemplateImageTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= image_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplatePictureTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= picture_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateFaviconLinkTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= favicon_link_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplatePreloadLinkTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= preload_link_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateJavascriptIncludeTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= javascript_include_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateJavascriptTag(content:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(content, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= javascript_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateAutoDiscoveryLinkTag(feedType:TypedExpr, url:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(feedType, "HtmlNode.AutoDiscoveryLinkTag feed type must be a string literal.")),
			printTemplateExpr(url, scope)
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= auto_discovery_link_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateAudioTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= audio_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateVideoTag(source:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(source, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= video_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateMailTo(email:TypedExpr, label:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		var args = [printTemplateExpr(email, scope)];
		if (isTemplateNull(label)) {
			if (kwargs.length > 0) {
				args.push("nil");
			}
		} else {
			args.push(printTemplateExpr(label, scope));
		}
		args = args.concat(kwargs);
		return "<%= mail_to " + args.join(", ") + " %>";
	}

	static function lowerTemplatePhoneTo(phone:TypedExpr, label:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		var args = [printTemplateExpr(phone, scope)];
		if (isTemplateNull(label)) {
			if (kwargs.length > 0) {
				args.push("nil");
			}
		} else {
			args.push(printTemplateExpr(label, scope));
		}
		args = args.concat(kwargs);
		return "<%= phone_to " + args.join(", ") + " %>";
	}

	static function lowerTemplateSmsTo(phone:TypedExpr, label:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		var args = [printTemplateExpr(phone, scope)];
		if (isTemplateNull(label)) {
			if (kwargs.length > 0) {
				args.push("nil");
			}
		} else {
			args.push(printTemplateExpr(label, scope));
		}
		args = args.concat(kwargs);
		return "<%= sms_to " + args.join(", ") + " %>";
	}

	static function lowerTemplatePluralize(count:TypedExpr, singular:TypedExpr, plural:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			printTemplateExpr(count, scope),
			quoteRubyStringForCode(expectTemplateString(singular, "HtmlNode.Pluralize singular must be a string literal."))
		];
		if (!isTemplateNull(plural)) {
			args.push(quoteRubyStringForCode(expectTemplateString(plural, "HtmlNode.Pluralize plural must be a string literal.")));
		}
		return "<%= pluralize " + args.join(", ") + " %>";
	}

	static function lowerTemplateSimpleFormat(text:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(text, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= simple_format " + args.join(", ") + " %>";
	}

	static function lowerTemplateTruncate(text:TypedExpr, length:TypedExpr, omission:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(text, scope)];
		if (!isTemplateNull(length)) {
			args.push("length: " + printTemplateExpr(length, scope));
		}
		if (!isTemplateNull(omission)) {
			args.push("omission: " + quoteRubyStringForCode(expectTemplateString(omission, "HtmlNode.Truncate omission must be a string literal.")));
		}
		return "<%= truncate " + args.join(", ") + " %>";
	}

	static function lowerTemplateExcerpt(text:TypedExpr, phrase:TypedExpr, radius:TypedExpr, omission:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(text, scope), printTemplateExpr(phrase, scope)];
		if (!isTemplateNull(radius)) {
			args.push("radius: " + printTemplateExpr(radius, scope));
		}
		if (!isTemplateNull(omission)) {
			args.push("omission: " + quoteRubyStringForCode(expectTemplateString(omission, "HtmlNode.Excerpt omission must be a string literal.")));
		}
		return "<%= excerpt " + args.join(", ") + " %>";
	}

	static function lowerTemplateHighlight(text:TypedExpr, phrase:TypedExpr, highlighter:TypedExpr, sanitize:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(text, scope), printTemplateExpr(phrase, scope)];
		if (!isTemplateNull(highlighter)) {
			args.push("highlighter: " + quoteRubyStringForCode(expectTemplateString(highlighter, "HtmlNode.Highlight highlighter must be a string literal.")));
		}
		if (!isTemplateNull(sanitize)) {
			args.push("sanitize: " + printTemplateExpr(sanitize, scope));
		}
		return "<%= highlight " + args.join(", ") + " %>";
	}

	static function lowerTemplateWordWrap(text:TypedExpr, lineWidth:TypedExpr, breakSequence:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(text, scope)];
		if (!isTemplateNull(lineWidth)) {
			args.push("line_width: " + printTemplateExpr(lineWidth, scope));
		}
		if (!isTemplateNull(breakSequence)) {
			args.push("break_sequence: "
				+ quoteRubyStringForCode(expectTemplateString(breakSequence, "HtmlNode.WordWrap breakSequence must be a string literal.")));
		}
		return "<%= word_wrap " + args.join(", ") + " %>";
	}

	static function lowerTemplateSanitize(html:TypedExpr, tags:TypedExpr, attributes:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(html, scope)];
		if (!isTemplateNull(tags)) {
			args.push("tags: " + printTemplateExpr(tags, scope));
		}
		if (!isTemplateNull(attributes)) {
			args.push("attributes: " + printTemplateExpr(attributes, scope));
		}
		return "<%= sanitize " + args.join(", ") + " %>";
	}

	static function lowerTemplateToSentence(items:TypedExpr, wordsConnector:TypedExpr, twoWordsConnector:TypedExpr, lastWordConnector:TypedExpr,
			scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(items, scope)];
		if (!isTemplateNull(wordsConnector)) {
			args.push("words_connector: "
				+ quoteRubyStringForCode(expectTemplateString(wordsConnector, "HtmlNode.ToSentence wordsConnector must be a string literal.")));
		}
		if (!isTemplateNull(twoWordsConnector)) {
			args.push("two_words_connector: "
				+ quoteRubyStringForCode(expectTemplateString(twoWordsConnector, "HtmlNode.ToSentence twoWordsConnector must be a string literal.")));
		}
		if (!isTemplateNull(lastWordConnector)) {
			args.push("last_word_connector: "
				+ quoteRubyStringForCode(expectTemplateString(lastWordConnector, "HtmlNode.ToSentence lastWordConnector must be a string literal.")));
		}
		return "<%= to_sentence " + args.join(", ") + " %>";
	}

	static function lowerTemplateSafeJoin(items:TypedExpr, separator:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(items, scope)];
		if (!isTemplateNull(separator)) {
			args.push(quoteRubyStringForCode(expectTemplateString(separator, "HtmlNode.SafeJoin separator must be a string literal.")));
		}
		return "<%= safe_join " + args.join(", ") + " %>";
	}

	static function lowerTemplateCycle(values:TypedExpr, name:TypedExpr, scope:RailsTemplateScope):String {
		var args = switch (unwrapTemplateExpr(values).expr) {
			case TArrayDecl(items):
				if (items.length == 0) {
					Context.error("HtmlNode.Cycle values must include at least one string.", values.pos);
				}
				[for (item in items) printTemplateExpr(item, scope)];
			case _:
				["*" + printTemplateExpr(values, scope)];
		}
		if (!isTemplateNull(name)) {
			args.push("name: " + quoteRubyStringForCode(expectTemplateString(name, "HtmlNode.Cycle name must be a string literal.")));
		}
		return "<%= cycle " + args.join(", ") + " %>";
	}

	static function lowerTemplateCurrentCycle(name:TypedExpr):String {
		var args:Array<String> = [];
		if (!isTemplateNull(name)) {
			args.push(quoteRubyStringForCode(expectTemplateString(name, "HtmlNode.CurrentCycle name must be a string literal.")));
		}
		return "<%= current_cycle" + (args.length == 0 ? "" : " " + args.join(", ")) + " %>";
	}

	static function lowerTemplateResetCycle(name:TypedExpr):String {
		var args:Array<String> = [];
		if (!isTemplateNull(name)) {
			args.push(quoteRubyStringForCode(expectTemplateString(name, "HtmlNode.ResetCycle name must be a string literal.")));
		}
		return "<% reset_cycle" + (args.length == 0 ? "" : " " + args.join(", ")) + " %>";
	}

	static function lowerTemplateTimeAgoInWords(fromTime:TypedExpr, includeSeconds:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(fromTime, scope)];
		if (!isTemplateNull(includeSeconds)) {
			args.push("include_seconds: " + printTemplateExpr(includeSeconds, scope));
		}
		return "<%= time_ago_in_words " + args.join(", ") + " %>";
	}

	static function lowerTemplateDistanceOfTimeInWords(fromTime:TypedExpr, toTime:TypedExpr, includeSeconds:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(fromTime, scope), printTemplateExpr(toTime, scope)];
		if (!isTemplateNull(includeSeconds)) {
			args.push("include_seconds: " + printTemplateExpr(includeSeconds, scope));
		}
		return "<%= distance_of_time_in_words " + args.join(", ") + " %>";
	}

	static function lowerTemplateTimeTag(time:TypedExpr, label:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(time, scope)];
		if (!isTemplateNull(label)) {
			args.push(printTemplateExpr(label, scope));
		}
		args = args.concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= time_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToCurrency(number:TypedExpr, unit:TypedExpr, precision:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(unit)) {
			args.push("unit: " + quoteRubyStringForCode(expectTemplateString(unit, "HtmlNode.NumberToCurrency unit must be a string literal.")));
		}
		if (!isTemplateNull(precision)) {
			args.push("precision: " + printTemplateExpr(precision, scope));
		}
		return "<%= number_to_currency " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToPercentage(number:TypedExpr, precision:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(precision)) {
			args.push("precision: " + printTemplateExpr(precision, scope));
		}
		return "<%= number_to_percentage " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToHuman(number:TypedExpr, precision:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(precision)) {
			args.push("precision: " + printTemplateExpr(precision, scope));
		}
		return "<%= number_to_human " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToHumanSize(number:TypedExpr, precision:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(precision)) {
			args.push("precision: " + printTemplateExpr(precision, scope));
		}
		return "<%= number_to_human_size " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberWithPrecision(number:TypedExpr, precision:TypedExpr, significant:TypedExpr, delimiter:TypedExpr, separator:TypedExpr,
			stripInsignificantZeros:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(precision)) {
			args.push("precision: " + printTemplateExpr(precision, scope));
		}
		if (!isTemplateNull(significant)) {
			args.push("significant: " + printTemplateExpr(significant, scope));
		}
		if (!isTemplateNull(delimiter)) {
			args.push("delimiter: "
				+ quoteRubyStringForCode(expectTemplateString(delimiter, "HtmlNode.NumberWithPrecision delimiter must be a string literal.")));
		}
		if (!isTemplateNull(separator)) {
			args.push("separator: "
				+ quoteRubyStringForCode(expectTemplateString(separator, "HtmlNode.NumberWithPrecision separator must be a string literal.")));
		}
		if (!isTemplateNull(stripInsignificantZeros)) {
			args.push("strip_insignificant_zeros: " + printTemplateExpr(stripInsignificantZeros, scope));
		}
		return "<%= number_with_precision " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberWithDelimiter(number:TypedExpr, delimiter:TypedExpr, separator:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(delimiter)) {
			args.push("delimiter: "
				+ quoteRubyStringForCode(expectTemplateString(delimiter, "HtmlNode.NumberWithDelimiter delimiter must be a string literal.")));
		}
		if (!isTemplateNull(separator)) {
			args.push("separator: "
				+ quoteRubyStringForCode(expectTemplateString(separator, "HtmlNode.NumberWithDelimiter separator must be a string literal.")));
		}
		return "<%= number_with_delimiter " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToDelimited(number:TypedExpr, delimiter:TypedExpr, separator:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(delimiter)) {
			args.push("delimiter: "
				+ quoteRubyStringForCode(expectTemplateString(delimiter, "HtmlNode.NumberToDelimited delimiter must be a string literal.")));
		}
		if (!isTemplateNull(separator)) {
			args.push("separator: "
				+ quoteRubyStringForCode(expectTemplateString(separator, "HtmlNode.NumberToDelimited separator must be a string literal.")));
		}
		return "<%= number_to_delimited " + args.join(", ") + " %>";
	}

	static function lowerTemplateNumberToPhone(number:TypedExpr, areaCode:TypedExpr, delimiter:TypedExpr, extension:TypedExpr, countryCode:TypedExpr,
			scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(number, scope)];
		if (!isTemplateNull(areaCode)) {
			args.push("area_code: " + printTemplateExpr(areaCode, scope));
		}
		if (!isTemplateNull(delimiter)) {
			args.push("delimiter: " + quoteRubyStringForCode(expectTemplateString(delimiter, "HtmlNode.NumberToPhone delimiter must be a string literal.")));
		}
		if (!isTemplateNull(extension)) {
			args.push("extension: " + quoteRubyStringForCode(expectTemplateString(extension, "HtmlNode.NumberToPhone extension must be a string literal.")));
		}
		if (!isTemplateNull(countryCode)) {
			args.push("country_code: " + printTemplateExpr(countryCode, scope));
		}
		return "<%= number_to_phone " + args.join(", ") + " %>";
	}

	static function lowerTemplateButtonTo(label:TypedExpr, url:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(label, scope), printTemplateExpr(url, scope)];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (kwargs.length > 0) {
			args = args.concat(kwargs);
		}
		return "<%= button_to " + args.join(", ") + " %>";
	}

	static function lowerTemplateButtonTag(content:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(content, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= button_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateSubmitTag(value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(value, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= submit_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateTextFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.TextFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= text_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateSearchFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.SearchFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= search_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateEmailFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.EmailFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= email_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateTelephoneFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.TelephoneFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= telephone_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateUrlFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.UrlFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= url_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateNumberFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.NumberFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= number_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateRangeFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.RangeFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= range_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateColorFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.ColorFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= color_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateDateFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.DateFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= date_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateTimeFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.TimeFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= time_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateDatetimeFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.DatetimeFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= datetime_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateMonthFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.MonthFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= month_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateWeekFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.WeekFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= week_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplatePasswordFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.PasswordFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= password_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateHiddenFieldTag(name:TypedExpr, value:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.HiddenFieldTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		return "<%= hidden_field_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateFileFieldTag(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.FileFieldTag name must be a string literal."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= file_field_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateTextAreaTag(name:TypedExpr, content:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.TextAreaTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(content) || kwargs.length > 0) {
			args.push(isTemplateNull(content) ? "nil" : printTemplateExpr(content, scope));
		}
		return "<%= text_area_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateCheckBoxTag(name:TypedExpr, value:TypedExpr, checked:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.CheckBoxTag name must be a string literal."))
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(value) || !isTemplateNull(checked) || kwargs.length > 0) {
			args.push(isTemplateNull(value) ? "nil" : printTemplateExpr(value, scope));
		}
		if (!isTemplateNull(checked) || kwargs.length > 0) {
			args.push(isTemplateNull(checked) ? "false" : printTemplateExpr(checked, scope));
		}
		return "<%= check_box_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateRadioButtonTag(name:TypedExpr, value:TypedExpr, checked:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			rubySymbolLiteral(expectTemplateString(name, "HtmlNode.RadioButtonTag name must be a string literal.")),
			printTemplateExpr(value, scope)
		];
		var kwargs = lowerTemplateHelperAttrs(attrs, scope);
		if (!isTemplateNull(checked) || kwargs.length > 0) {
			args.push(isTemplateNull(checked) ? "false" : printTemplateExpr(checked, scope));
		}
		return "<%= radio_button_tag " + args.concat(kwargs).join(", ") + " %>";
	}

	static function lowerTemplateButtonToBlock(url:TypedExpr, attrs:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var args = [printTemplateExpr(url, scope)].concat(lowerTemplateHelperAttrs(attrs, scope));
		var out = "<%= button_to " + args.join(", ") + " do %>";
		for (child in expectTemplateArray(childrenExpr, "HtmlNode.ButtonToBlock children must be an array literal.")) {
			out += lowerTemplateNode(child, scope);
		}
		return out + "<% end %>";
	}

	static function lowerTemplateContentFor(nameExpr:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var name = rubySymbolLiteral(expectTemplateString(nameExpr, "HtmlNode.ContentFor name must be a string literal."));
		var out = "<% content_for " + name + " do %>";
		for (child in expectTemplateArray(childrenExpr, "HtmlNode.ContentFor children must be an array literal.")) {
			out += lowerTemplateNode(child, scope);
		}
		return out + "<% end %>";
	}

	static function lowerTemplateStylesheetLinkTag(name:TypedExpr, attrs:TypedExpr, scope:RailsTemplateScope):String {
		var args = [
			quoteRubyStringForCode(expectTemplateString(name, "HtmlNode.StylesheetLinkTag name must be a string literal."))
		].concat(lowerTemplateHelperAttrs(attrs, scope));
		return "<%= stylesheet_link_tag " + args.join(", ") + " %>";
	}

	static function lowerTemplateTurboStreamFrom(stream:TypedExpr):String {
		return "<%= turbo_stream_from " + printParam([stream], 0) + " %>";
	}

	static function lowerTemplateTurboFrame(id:TypedExpr, attrs:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var children = expectTemplateArray(childrenExpr, "HtmlNode.TurboFrame children must be an array literal.");
		var staticId = templateStaticString(id);
		var out = "<turbo-frame id="
			+ (staticId == null ? "\"<%= " + printTemplateExpr(id, scope) + " %>\"" : RubyStringLiteral.quoteHtmlAttr(staticId, false));
		for (attr in expectTemplateArray(attrs, "HtmlNode.TurboFrame attrs must be an array literal.")) {
			out += lowerTemplateAttr(attr, scope);
		}
		out += ">";
		for (child in children) {
			out += lowerTemplateNode(child, scope);
		}
		return out + "</turbo-frame>";
	}

	static function lowerTemplateHelperAttrs(attrs:TypedExpr, scope:RailsTemplateScope):Array<String> {
		var out:Array<String> = [];
		var dataAttrs:Array<String> = [];
		var ariaAttrs:Array<String> = [];
		for (attr in expectTemplateArray(attrs, "HtmlNode.LinkTo attrs must be an array literal.")) {
			var unwrapped = unwrapTemplateExpr(attr);
			switch (unwrapped.expr) {
				case TCall(fn, params):
					switch (templateCtorName(fn, "HtmlAttr")) {
						case "Static":
							if (params.length != 2) {
								Context.error("HtmlAttr.Static expects name and value arguments.", unwrapped.pos);
							} else {
								addTemplateHelperAttr(out, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Static name must be a string literal."),
									quoteRubyStringForCode(expectTemplateString(params[1], "HtmlAttr.Static value must be a string literal.")));
							}
						case "Bool":
							if (params.length != 1) {
								Context.error("HtmlAttr.Bool expects one name argument.", unwrapped.pos);
							} else {
								addTemplateHelperAttr(out, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Bool name must be a string literal."), "true");
							}
						case "Expr":
							if (params.length != 2) {
								Context.error("HtmlAttr.Expr expects name and value arguments.", unwrapped.pos);
							} else {
								addTemplateHelperAttr(out, dataAttrs, ariaAttrs,
									expectTemplateString(params[0], "HtmlAttr.Expr name must be a string literal."), printTemplateExpr(params[1], scope));
							}
						case other:
							Context.error('Unsupported HtmlAttr constructor "$other" for HtmlNode.LinkTo.', unwrapped.pos);
					}
				case _:
					Context.error("HtmlNode.LinkTo attrs must contain HtmlAttr constructor expressions.", unwrapped.pos);
			}
		}
		if (dataAttrs.length > 0) {
			out.push("data: {" + dataAttrs.join(", ") + "}");
		}
		if (ariaAttrs.length > 0) {
			out.push("aria: {" + ariaAttrs.join(", ") + "}");
		}
		return out;
	}

	static function isTemplateNull(expr:TypedExpr):Bool {
		return switch (unwrapTemplateExpr(expr).expr) {
			case TConst(TNull):
				true;
			case _:
				false;
		}
	}

	static function addTemplateHelperAttr(out:Array<String>, dataAttrs:Array<String>, ariaAttrs:Array<String>, name:String, value:String):Void {
		if (StringTools.startsWith(name, "data-")) {
			var dataName = RubyNaming.toLocalName(name.substr("data-".length));
			dataAttrs.push(dataName + ": " + dataAttrValue(name, value));
			return;
		}
		if (StringTools.startsWith(name, "aria-")) {
			var ariaName = RubyNaming.toLocalName(name.substr("aria-".length));
			ariaAttrs.push(ariaName + ": " + value);
			return;
		}
		out.push(helperKwargName(name) + ": " + value);
	}

	static function dataAttrValue(name:String, value:String):String {
		if (name == "data-turbo" && value == quoteRubyStringForCode("false")) {
			return "false";
		}
		if (name == "data-turbo" && value == quoteRubyStringForCode("true")) {
			return "true";
		}
		return value;
	}

	static function lowerTemplatePartial(template:TypedExpr, locals:TypedExpr, scope:RailsTemplateScope):String {
		var path = extractTypedTemplatePath(template);
		if (path == null) {
			Context.error("HtmlNode.Partial expects Template.of(ViewClass), Template.existing(\"path\"), Template.named(\"path\"), or Template.external(\"path\") as the template argument.",
				template.pos);
			return "";
		}
		var localsHash = lowerTemplateLocalsHash(locals, scope, null, null);
		return "<%= render partial: " + quoteRubyStringForCode(path) + ", locals: " + localsHash + " %>";
	}

	static function lowerTemplateComponent(template:TypedExpr, locals:TypedExpr, slotNameExpr:TypedExpr, childrenExpr:TypedExpr,
			scope:RailsTemplateScope):String {
		var path = extractTypedTemplatePath(template);
		if (path == null) {
			Context.error("HtmlNode.Component expects Template.of(ViewClass), Template.existing(\"path\"), Template.named(\"path\"), or Template.external(\"path\") as the template argument.",
				template.pos);
			return "";
		}
		var slotName = expectTemplateString(slotNameExpr, "HtmlNode.Component slotName must be a string literal.");
		validateTemplateComponentSlotName(slotName, slotNameExpr.pos, "HtmlNode.Component");
		return lowerTemplateComponentRender(path, slotName, locals, childrenExpr, scope);
	}

	static function lowerTemplateComponentRef(component:TypedExpr, locals:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var ref = extractTypedComponentRef(component);
		if (ref == null) {
			Context.error("HtmlNode.ComponentRef expects Component.of(ViewClass, \"slot\"), Component.existing(\"path\", \"slot\"), Component.named(\"path\", \"slot\"), or Component.external(\"path\", \"slot\") as the component argument.",
				component.pos);
			return "";
		}
		return lowerTemplateComponentRender(ref.path, ref.slotName, locals, childrenExpr, scope);
	}

	static function lowerTemplateComponentRender(path:String, slotName:String, locals:TypedExpr, childrenExpr:TypedExpr, scope:RailsTemplateScope):String {
		var slotLocalName = "railshx_component_" + RubyNaming.toLocalName(slotName);
		var out = "<% " + slotLocalName + " = capture do %>";
		for (child in expectTemplateArray(childrenExpr, "HtmlNode.Component children must be an array literal.")) {
			out += lowerTemplateNode(child, scope);
		}
		out += "<% end %>";
		var localsHash = lowerTemplateLocalsHash(locals, scope, slotName, slotLocalName);
		return out + "<%= render partial: " + quoteRubyStringForCode(path) + ", locals: " + localsHash + " %>";
	}

	static function lowerTemplateLocalsHash(locals:TypedExpr, scope:RailsTemplateScope, slotName:Null<String>, slotBuffer:Null<String>):String {
		return switch (unwrapTemplateExpr(locals).expr) {
			case TObjectDecl(fields):
				if (fields.length == 0) {
					Context.error("HtmlNode.Partial locals must include at least one named local.", locals.pos);
					"{}";
				} else {
					var foundSlot = slotName == null;
					var out = [
						for (field in fields) {
							var value = if (slotName != null && field.name == slotName) {
								foundSlot = true;
								slotBuffer == null ? "nil" : slotBuffer;
							} else {
								printTemplateExpr(field.expr, scope);
							}
							RubyNaming.toLocalName(field.name) + ": " + value;
						}
					];
					if (!foundSlot) {
						Context.error('HtmlNode.Component locals must include a "$slotName" slot local.', locals.pos);
					}
					"{" + out.join(", ") + "}";
				}
			case _:
				Context.error("HtmlNode.Partial locals must be an object literal so Rails local names are explicit.", locals.pos);
				"{}";
		}
	}

	static function extractTypedTemplatePath(template:TypedExpr):Null<String> {
		var unwrapped = unwrapTemplateExpr(template);
		return switch (unwrapped.expr) {
			case TCall(callee, [path]) if (isTemplatePathCall(callee)):
				var value = expectTemplateString(path, "Template.named/external expects a string literal path.");
				validateRailsTemplatePath(value, path.pos, "Template.named/external");
				normalizeRailsRenderPath(value);
			case _:
				null;
		}
	}

	static function extractTypedComponentRef(component:TypedExpr):Null<RailsComponentRef> {
		var unwrapped = unwrapTemplateExpr(component);
		return switch (unwrapped.expr) {
			case TCall(callee, [path, slot]) if (isComponentPathCall(callee)):
				var value = expectTemplateString(path, "Component.named/external expects a string literal path.");
				var slotName = expectTemplateString(slot, "Component.named/external expects a string literal slot name.");
				validateRailsTemplatePath(value, path.pos, "Component.named/external");
				validateTemplateComponentSlotName(slotName, slot.pos, "Component.named/external");
				{path: normalizeRailsRenderPath(value), slotName: slotName};
			case _:
				null;
		}
	}

	static function isTemplatePathCall(callee:TypedExpr):Bool {
		return switch (unwrapTemplateExpr(callee).expr) {
			case TField(_, access): var name = fieldAccessName(access); name == "named" || name == "external";
			case _:
				false;
		}
	}

	static function isComponentPathCall(callee:TypedExpr):Bool {
		return switch (unwrapTemplateExpr(callee).expr) {
			case TField(_, FStatic(classRef, fieldRef)): var classType = classRef.get(); fullTypeName(classType.pack,
					classType.name) == "rails.action_view.Component" && ["named", "external"].indexOf(fieldRef.get().name) != -1;
			case _:
				false;
		}
	}

	static function cloneTemplateScope(scope:RailsTemplateScope):RailsTemplateScope {
		var localNames:Map<Int, String> = [];
		for (key in scope.localNames.keys()) {
			localNames.set(key, scope.localNames.get(key));
		}
		var localObjectNames:Map<Int, String> = [];
		for (key in scope.localObjectNames.keys()) {
			localObjectNames.set(key, scope.localObjectNames.get(key));
		}
		return {
			localNames: localNames,
			localObjectNames: localObjectNames,
			viewHelpers: scope.viewHelpers,
			formBuilderName: scope.formBuilderName,
			formScopeModel: scope.formScopeModel
		};
	}

	static function templateCtorName(fn:TypedExpr, enumName:String):Null<String> {
		var unwrapped = unwrapTemplateExpr(fn);
		return switch (unwrapped.expr) {
			case TField(_, FEnum(enumRef, fieldRef)):
				// `enumRef.get()` would re-encode the whole `HtmlNode` enum for
				// each template node; the reference path identifies it already.
				if (enumRef.toString() == "rails.action_view." + enumName) {
					fieldRef.name;
				} else {
					null;
				}
			case _:
				null;
		}
	}

	static function expectTemplateArray(expr:TypedExpr, message:String):Array<TypedExpr> {
		return switch (unwrapTemplateExpr(expr).expr) {
			case TArrayDecl(values): values;
			case _:
				Context.error(message, expr.pos);
				[];
		}
	}

	static function expectTemplateString(expr:TypedExpr, message:String):String {
		var value = templateStaticString(expr);
		if (value == null) {
			Context.error(message, expr.pos);
			return "";
		}
		return value;
	}

	static function expectTemplateMarkupName(expr:TypedExpr, label:String):String {
		var value = expectTemplateString(expr, label + " must be a string literal.");
		if (!RubyStringLiteral.isSafeMarkupName(value)) {
			Context.error(label + " must be a non-empty HTML name without whitespace, quotes, `<`, `>`, `/`, `=` or `%`.", expr.pos);
		}
		return value;
	}

	static function templateStaticString(expr:TypedExpr):Null<String> {
		var unwrapped = unwrapTemplateExpr(expr);
		return switch (unwrapped.expr) {
			case TConst(TString(value)):
				value;
			case TField(_, FStatic(_, fieldRef)):
				templateStaticFieldString(fieldRef.get());
			case _:
				null;
		}
	}

	static function templateStaticFieldString(field:ClassField):Null<String> {
		var expr = field.expr();
		if (expr != null) {
			var value = templateStaticString(expr);
			if (value != null) {
				return value;
			}
		}
		return null;
	}

	/**
		Field name of a form-builder tag. Besides resolving the Rails name, it
		rejects a model field ref that does not belong to the model of the
		enclosing typed `<form_with>` scope (`RailsFormScopePolicy`).
	**/
	static function expectTemplateFormFieldName(expr:TypedExpr, scope:RailsTemplateScope, message:String):String {
		var fieldName = expectTemplateFieldName(expr, message);
		reflaxe.ruby.rails.RailsFormScopePolicy.checkFieldRef(scope.formScopeModel, expr, fieldName);
		return fieldName;
	}

	static function expectTemplateFieldName(expr:TypedExpr, message:String):String {
		var unwrapped = unwrapTemplateExpr(expr);
		return switch (unwrapped.expr) {
			case TConst(TString(value)):
				RubyNaming.toMethodName(value);
			case TField(_, access):
				var value = fieldAccessRailsFieldName(access);
				if (value == null) {
					value = fieldAccessRailsAttachmentName(access);
				}
				if (value == null) {
					Context.error(message, expr.pos);
					"";
				} else {
					RubyNaming.toMethodName(value);
				}
			case _:
				Context.error(message, expr.pos);
				"";
		}
	}

	static function fieldAccessRailsFieldName(access:haxe.macro.Type.FieldAccess):Null<String> {
		var meta = switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().meta;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().meta;
			case FEnum(_, field): field.meta;
			case FDynamic(_): null;
		}
		return metaStringParam(meta, ":railsField", 0);
	}

	static function fieldAccessRailsAssociationName(access:haxe.macro.Type.FieldAccess):Null<String> {
		var meta = switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().meta;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().meta;
			case FEnum(_, field): field.meta;
			case FDynamic(_): null;
		}
		return metaStringParam(meta, ":railsAssociation", 0);
	}

	static function fieldAccessRailsAttachmentName(access:haxe.macro.Type.FieldAccess):Null<String> {
		var meta = switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().meta;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().meta;
			case FEnum(_, field): field.meta;
			case FDynamic(_): null;
		}
		return metaStringParam(meta, ":railsAttachment", 0);
	}

	static function printTemplateExpr(expr:TypedExpr, scope:RailsTemplateScope):String {
		var unwrapped = unwrapTemplateExpr(expr);
		var abstractValue = abstractIdentityBlockValue(unwrapped);
		if (abstractValue != null) {
			return printTemplateExpr(abstractValue, scope);
		}
		return switch (unwrapped.expr) {
			case TLocal(v) if (scope.localNames.exists(v.id)):
				scope.localNames.get(v.id);
			case TLocal(v):
				haxeSourceLocalName(v.name);
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, []) if (isSlotContentCall(classRef.get(), fieldRef.get())):
				Context.error("Slot.content() may only be used as the matching slot local for HtmlNode.Component.", unwrapped.pos);
				"nil";
			case TConst(TNull): "nil";
			case TConst(TBool(value)): value ? "true" : "false";
			case TConst(TInt(value)): Std.string(value);
			case TConst(TFloat(value)): value;
			case TConst(TString(value)): quoteRubyStringForCode(value);
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, []) if (isDateNowCall(classRef.get(), fieldRef.get())):
				"Time.now";
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, [value]) if (isStdStringCall(classRef.get(), fieldRef.get())):
				printTemplateExpr(value, scope) + ".to_s";
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, [])
				if (RailsTemplateExpressionLowering.flashExpr(classRef.get(), fieldRef.get()) != null):
				RailsTemplateExpressionLowering.flashExpr(classRef.get(), fieldRef.get());
			case TCall({expr: TField(_, FEnum(enumRef, ctor))}, _) | TField(_, FEnum(enumRef, ctor))
				if (RailsTemplateExpressionLowering.rejectMarkup(enumRef, ctor, unwrapped.pos)):
				"nil";
			case TField(_, FStatic(_, fieldRef)):
				var staticValue = templateStaticFieldString(fieldRef.get());
				if (staticValue != null) {
					quoteRubyStringForCode(staticValue);
				} else {
					simplifyTemplateRubyIdentityBegin(reflaxe.ruby.ast.RubyASTPrinter.printExpr(compileExpr(unwrapped)));
				}
			case TArray(target, index): printTemplateExpr(target, scope) + "[" + printTemplateExpr(index, scope) + "]";
			case TArrayDecl(values): "[" + [for (value in values) printTemplateExpr(value, scope)].join(", ") + "]";
			case TBinop(OpAdd, lhs, rhs) if (RubyStringConcatSemantics.isConcat(lhs, rhs)):
				RailsTemplateExpressionLowering.concat(unwrapped, operand -> printTemplateExpr(operand, scope), templateStaticString);
			case TBinop(op, lhs, rhs): printTemplateExpr(lhs, scope) + " " + binopToRuby(op) + " " + printTemplateExpr(rhs, scope);
			case TUnop(op, _, inner): unopToRuby(op) + printTemplateExpr(inner, scope);
			case TField({expr: TLocal(v)}, access) if (scope.localObjectNames.exists(v.id)):
				fieldAccessName(access);
			case TField(target, access): printTemplateExpr(target, scope) + "." + fieldAccessName(access);
			case TCall(callee = {expr: TField(_, FStatic(classRef, fieldRef))}, params):
				var extensionExpr = rubyExtensionExprCode(callee, params, expr -> printTemplateExpr(expr, scope));
				if (extensionExpr != null) {
					extensionExpr;
				} else {
					var helperExpr = templateViewHelperExpr(classRef.get(), fieldRef.get(), params, scope);
					if (helperExpr != null) {
						helperExpr;
					} else {
						var classType = classRef.get();
						var native = rubyNativeName(classType.meta);
						var receiver = native ?? rubyClassConstantPath(classType);
						var method = rubyFieldName(fieldRef.get().name, fieldRef.get().meta, classType);
						var args = [for (param in params) printTemplateExpr(param, scope)].join(", ");
						var hasRubyReceiver = native != null || classType.isExtern || !hasRubyNoEmit(classType.meta);
						RailsTemplateExpressionLowering.rejectUnemittedCall(classType, fieldRef.get(), unwrapped.t, hasRubyReceiver,
							unwrapped.pos) ? "nil" : (receiver == "self" ? method : receiver + "." + method) + "(" + args + ")";
					}
				}
			case TCall({expr: TField(target, access)}, params):
				printTemplateExpr(target, scope)
				+ "."
				+ fieldAccessName(access)
				+ "("
				+ [for (param in params) printTemplateExpr(param, scope)].join(", ") + ")";
			case TCall(callee, params):
				printTemplateExpr(callee, scope) + ".call(" + [for (param in params) printTemplateExpr(param, scope)].join(", ") + ")";
			case TIf(cond, eThen, eElse):
				templateConditionalExpr(printTemplateExpr(cond, scope), printTemplateExpr(eThen, scope),
					eElse == null ? "nil" : printTemplateExpr(eElse, scope));
			case _:
				simplifyTemplateRubyIdentityBegin(reflaxe.ruby.ast.RubyASTPrinter.printExpr(compileExpr(unwrapped)));
		}
	}

	static function simplifyTemplateRubyIdentityBegin(code:String):String {
		return simplifyRubyCompilerLocalNames(simplifyRubyIdentityBegin(code));
	}

	static function simplifyRubyCompilerLocalNames(code:String):String {
		return ~/\b([a-z][A-Za-z0-9_]*)__hx[0-9]+\b/g.replace(code, "$1");
	}

	static function templateViewHelperExpr(classType:ClassType, field:ClassField, params:Array<TypedExpr>, scope:RailsTemplateScope):Null<String> {
		var helper = scope.viewHelpers.get(templateViewHelperKey(fullTypeName(classType.pack, classType.name), field.name));
		if (helper == null) {
			return null;
		}
		if (isTemplateHtmlNodeType(helper.ret)) {
			Context.error('View-local helper ${helper.owner}.${helper.field.name} returns HtmlNode; use it as HHX child markup, not inside a text or attribute expression.',
				helper.field.pos);
			return "nil";
		}
		if (!isTemplateScalarType(helper.ret)) {
			Context.error('View-local helper ${helper.owner}.${helper.field.name} must return a known scalar display type such as String, Bool, Int, or Float for text/attribute use, or HtmlNode for HHX child markup.',
				helper.field.pos);
			return "nil";
		}
		var helperScope = templateViewHelperCallScope(helper, field, params, scope);
		if (helperScope == null) {
			return "nil";
		}
		validateTemplateViewHelperBody(helper, helperScope);
		return "(" + printTemplateExpr(helper.body, helperScope) + ")";
	}

	static function templateViewHelperNode(expr:TypedExpr, scope:RailsTemplateScope):Null<String> {
		var unwrapped = unwrapTemplateExpr(expr);
		return switch (unwrapped.expr) {
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, params):
				var classType = classRef.get();
				var field = fieldRef.get();
				var helper = scope.viewHelpers.get(templateViewHelperKey(fullTypeName(classType.pack, classType.name), field.name));
				if (helper == null || !isTemplateHtmlNodeType(helper.ret)) {
					null;
				} else {
					var helperScope = templateViewHelperCallScope(helper, field, params, scope);
					if (helperScope == null) {
						"";
					} else {
						validateTemplateViewHelperBody(helper, helperScope);
						// Markup helpers are compile-time HHX composition: their returned
						// HtmlNode is lowered here, so generated ERB stays Rails-native and
						// no helper runtime method leaks into app output.
						lowerTemplateNode(helper.body, helperScope);
					}
				}
			case _:
				null;
		}
	}

	static function templateViewHelperCallScope(helper:RailsTemplateHelper, field:ClassField, params:Array<TypedExpr>,
			scope:RailsTemplateScope):Null<RailsTemplateScope> {
		if (params.length != helper.args.length) {
			Context.error('View-local helper ${helper.owner}.${helper.field.name} expects ${helper.args.length} arguments, got ${params.length}.', field.pos);
			return null;
		}
		var helperScope = cloneTemplateScope(scope);
		for (index in 0...helper.args.length) {
			var arg = helper.args[index];
			if (arg.tvar != null) {
				helperScope.localNames.set(arg.tvar.id, "(" + printTemplateExpr(params[index], scope) + ")");
			}
		}
		return helperScope;
	}

	static function isTemplateScalarType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(ref, _): var abstractType = ref.get(); abstractType.pack.length == 0 && ["Bool", "Int", "Float"].indexOf(abstractType.name) != -1;
			case TInst(ref, _): var classType = ref.get(); classType.pack.length == 0 && classType.name == "String";
			case _:
				false;
		}
	}

	static function isTemplateHtmlNodeType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TEnum(ref, _): var enumType = ref.get(); enumType.pack.join(".") == "rails.action_view" && enumType.name == "HtmlNode";
			case _:
				false;
		}
	}

	static function validateTemplateViewHelperBody(helper:RailsTemplateHelper, scope:RailsTemplateScope):Void {
		reflaxe.ruby.rails.RailsTemplateStatementPolicy.rejectHelperStatement(helper.owner, helper.field.name, helper.droppedStatement);
		var allowedLocals:Map<Int, Bool> = [];
		for (arg in helper.args) {
			if (arg.tvar != null) {
				allowedLocals.set(arg.tvar.id, true);
			}
		}
		var invalidLocal:Null<TVar> = null;
		var unsafeCall:Null<{method:String, pos:Position}> = null;
		iterTypedExprRecursive(helper.body, function(expr:TypedExpr) {
			if (invalidLocal != null || unsafeCall != null) {
				return;
			}
			var unwrapped = unwrapTemplateExpr(expr);
			switch (unwrapped.expr) {
				case TLocal(v) if (!allowedLocals.exists(v.id)):
					invalidLocal = v;
				case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, _)
					if (isRailsModelType(classRef.get()) && isUnsafeTemplateViewHelperMethod(fieldRef.get().name)):
					unsafeCall = {method: fieldRef.get().name, pos: unwrapped.pos};
				case TCall({expr: TField(_, access)}, _) if (isUnsafeTemplateViewHelperMethod(fieldAccessRawName(access))):
					unsafeCall = {method: fieldAccessRawName(access), pos: unwrapped.pos};
				case _:
			}
		});
		if (invalidLocal != null) {
			Context.error('View-local helper ${helper.owner}.${helper.field.name} uses local "${invalidLocal.name}". The first RailsHx helper slice can only inline helpers whose return expression depends on helper arguments and constants.',
				helper.field.pos);
		}
		if (unsafeCall != null) {
			Context.error('View-local helper ${helper.owner}.${helper.field.name} calls "${unsafeCall.method}". View-local helpers must stay pure presentation logic; load data or mutate state in controllers/models/services and pass typed locals into the view.',
				unsafeCall.pos);
		}
	}

	static function isRailsModelType(classType:ClassType):Bool {
		return hasMeta(classType.meta, ":railsModel");
	}

	static function isUnsafeTemplateViewHelperMethod(name:String):Bool {
		return [
			"where",
			"whereNot",
			"whereIn",
			"whereBetween",
			"joins",
			"includes",
			"preload",
			"eagerLoad",
			"order",
			"reorder",
			"limit",
			"offset",
			"find",
			"findBy",
			"exists",
			"count",
			"create",
			"createBang",
			"save",
			"saveBang",
			"update",
			"updateBang",
			"destroy",
			"destroyBang",
			"delete",
			"deleteAll",
			"destroyAll",
			"__ruby__"
		].indexOf(name) != -1;
	}

	static function isStdStringCall(classType:ClassType, field:haxe.macro.Type.ClassField):Bool {
		return classType.pack.length == 0 && classType.name == "Std" && field.name == "string";
	}

	static function isDateNowCall(classType:ClassType, field:haxe.macro.Type.ClassField):Bool {
		// Rails DateHelper methods want Time-like Ruby values; template lowering
		// keeps Haxe Date.now() typed while emitting the Rails-native Time.now.
		return classType.pack.length == 0 && classType.name == "Date" && field.name == "now";
	}

	static function haxeSourceLocalName(name:String):String {
		var marker = name.lastIndexOf("__hx");
		if (marker <= 0) {
			return name;
		}
		var suffix = name.substr(marker + "__hx".length);
		return ~/^[0-9]+$/.match(suffix) ? name.substr(0, marker) : name;
	}

	static function isSlotContentCall(classType:ClassType, field:haxe.macro.Type.ClassField):Bool {
		return field.name == "content"
			&& ((classType.pack.join(".") == "rails.action_view" && classType.name == "Slot")
				|| (classType.pack.join(".") == "rails.action_view._Slot" && classType.name == "Slot_Impl_"));
	}

	static function helperKwargName(value:String):String {
		return ~/^[A-Za-z_][A-Za-z0-9_]*$/.match(value) ? value : quoteRubyStringForCode(value);
	}

	static function isVoidHtmlElement(name:String):Bool {
		return [
			"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"
		].indexOf(name) != -1;
	}

	static function railsTemplateOutputPath(path:String):String {
		return RailsArtifactPaths.templateOutputPath(path);
	}

	static function normalizeRailsRenderPath(path:String):String {
		return RailsArtifactPaths.normalizeRenderPath(path);
	}

	static function validateRailsTemplatePath(path:String, pos:haxe.macro.Expr.Position, context:String):Void {
		RailsArtifactPaths.validateTemplatePath(path, pos, context);
	}

	static function validateTemplateComponentSlotName(slotName:String, pos:haxe.macro.Expr.Position, context:String):Void {
		if (!~/^[A-Za-z_][A-Za-z0-9_]*$/.match(slotName)) {
			Context.error(context + " slot name must be a safe Haxe/Ruby local identifier.", pos);
		}
	}

	static function normalizeRailsTemplatePath(path:String):String {
		return RailsArtifactPaths.normalizeTemplatePath(path);
	}

	static function normalizeGeneratedText(value:String):String {
		var normalized = StringTools.replace(value == null ? "" : value, "\r\n", "\n").split("\r").join("\n");
		return StringTools.endsWith(normalized, "\n") ? normalized : normalized + "\n";
	}

	static function containsRawErb(value:String):Bool {
		return value != null && value.indexOf("<%") != -1;
	}

	function outputRelativeDir(dir:Null<String>, appOwned:Bool):Null<String> {
		var normalized = dir == null ? "" : dir;
		if (buildContext.railsMode && !appOwned) {
			return outputRelativePath(RailsStdSupport.stdDir(buildContext.usesRailsNativeLayout()) + (normalized == "" ? "" : "/" + normalized), true);
		}
		if (buildContext.railsMode) {
			if (buildContext.usesRailsNativeLayout()) {
				return normalized == "" ? RAILS_GENERATED_SUPPORT_ROOT : RAILS_GENERATED_SUPPORT_ROOT + "/" + normalized;
			}
			return normalized == "" ? buildContext.railsOutputRoot : buildContext.railsOutputRoot + "/" + normalized;
		}
		return normalized == "" ? null : normalized;
	}

	function outputRelativePath(path:String, runtimeOwned:Bool):String {
		if (buildContext.railsMode && runtimeOwned) {
			if (buildContext.usesRailsNativeLayout()) {
				return RAILS_VENDOR_RUNTIME_ROOT + "/" + path;
			}
			return buildContext.railsOutputRoot + "/" + path;
		}
		return path;
	}

	static function runtimeFileContent(name:String):String {
		var path = Path.join([findLibraryRoot(), "runtime", "hxruby", name]);
		if (!FileSystem.exists(path)) {
			Context.fatalError("Missing hxruby runtime file: " + path, Context.currentPos());
		}
		return File.getContent(path);
	}

	static function findLibraryRoot():String {
		var compilerPath = Context.resolvePath("reflaxe/ruby/RubyCompiler.hx");
		return Path.normalize(Path.join([Path.directory(compilerPath), "..", "..", ".."]));
	}

	static function isSysPrintCall(callee:TypedExpr):Bool {
		return switch (callee.expr) {
			case TField(_, FStatic(_, field)) | TField(_, FInstance(_, _, field)): var name = field.get().name; name == "print" || name == "println";
			case TField(_, FAnon(fieldRef)) | TField(_, FClosure(_, fieldRef)): var field = fieldRef.get(); field.name == "print" || field.name == "println";
			case _:
				false;
		}
	}

	static function fieldAccessName(access:haxe.macro.Type.FieldAccess):String {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field):
				var resolved = field.get();
				RubyCallableShape.validateNativeFieldName(resolved, resolved.pos);
				RubyMemberNames.forAccess(access) ?? rubyFieldName(resolved.name, resolved.meta);
			case FAnon(fieldRef) | FClosure(_, fieldRef):
				var resolved = fieldRef.get();
				RubyCallableShape.validateNativeFieldName(resolved, resolved.pos);
				RubyMemberNames.forAccess(access) ?? rubyFieldName(resolved.name, resolved.meta);
			case FDynamic(name): RubyNaming.toMethodName(name);
			case FEnum(_, field): rubyFieldName(field.name, field.meta);
		}
	}

	static function fieldAccessClassField(access:haxe.macro.Type.FieldAccess):Null<ClassField> {
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get();
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get();
			case FDynamic(_) | FEnum(_, _): null;
		}
	}

	static function fieldAccessRawName(access:haxe.macro.Type.FieldAccess):String {
		// `Ref<ClassField>.toString()` is the field name; `get().name` would first encode the
		// whole field for the macro interpreter, and this runs for most call/field lowerings.
		return switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.toString();
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.toString();
			case FDynamic(name): name;
			case FEnum(_, field): field.name;
		}
	}

	static function isArrayFieldAccess(access:haxe.macro.Type.FieldAccess):Bool {
		return switch (access) {
			case FInstance(classRef, _, _):
				var classType = classRef.get();
				fullTypeName(classType.pack, classType.name) == "Array";
			case _:
				false;
		}
	}

	static function isArrayReceiverFieldAccess(target:TypedExpr, access:haxe.macro.Type.FieldAccess):Bool {
		if (isArrayFieldAccess(access) || isArrayExpr(target)) {
			return true;
		}
		// A receiver without a static Array type can hold any value, so its member
		// name proves nothing: `HXRuby.reflect_field` looks at the value. Only these
		// two names keep the Array lowering, because their helpers take any value.
		return switch (access) {
			case FDynamic(name): name == "toString" || name == "keyValueIterator";
			case FAnon(_) | FClosure(_, _): fieldAccessRawName(access) == "keyValueIterator";
			case FInstance(_, _, _) | FStatic(_, _) | FEnum(_, _): false;
		}
	}

	static function isReflectiveFieldAccess(target:TypedExpr, access:haxe.macro.Type.FieldAccess):Bool {
		return RubyReflectiveFieldSemantics.isReflective(target, access, isArrayReceiverFieldAccess(target, access));
	}

	static function hasFieldAccessMeta(access:haxe.macro.Type.FieldAccess, name:String):Bool {
		var meta = switch (access) {
			case FInstance(_, _, field) | FStatic(_, field): field.get().meta;
			case FAnon(fieldRef) | FClosure(_, fieldRef): fieldRef.get().meta;
			case FEnum(_, field): field.meta;
			case FDynamic(_): null;
		}
		return hasMeta(meta, name);
	}

	static function moduleTypeName(moduleType:ModuleType):String {
		return switch (moduleType) {
			case TClassDecl(classRef):
				var classType = classRef.get();
				coreRubyTypeName(classType.pack, classType.name) ?? rubyNativeName(classType.meta) ?? rubyClassConstantPath(classType);
			case TEnumDecl(enumRef):
				var enumType = enumRef.get();
				rubyNativeName(enumType.meta) ?? rubyConstantPath(enumType.pack, enumType.name);
			case TTypeDecl(typeRef):
				var defType = typeRef.get();
				rubyNativeName(defType.meta) ?? rubyConstantPath(defType.pack, defType.name);
			case TAbstract(abstractRef):
				var abstractType = abstractRef.get();
				rubyNativeName(abstractType.meta) ?? rubyConstantPath(abstractType.pack, abstractType.name);
		}
	}

	static function coreRubyTypeName(pack:Array<String>, name:String):Null<String> {
		return switch (fullTypeName(pack, name)) {
			case "String": "String";
			case "Array": "Array";
			// The root Haxe Xml class coexists with the `haxe.xml` package. Use an
			// absolute constant so code inside Haxe::Xml or Haxe::Rtti cannot resolve
			// `Xml` lexically to the package module.
			case "Xml": "::Xml";
			case _: null;
		}
	}

	static function rubyConstantPath(pack:Array<String>, name:String):String {
		var parts = RubyNaming.modulePath(pack);
		parts.push(RubyNaming.toConstantName(name));
		return parts.join("::");
	}

	static function rubyClassConstantPath(classType:ClassType):String {
		if (activeBuildContext.usesRailsNativeLayout() && hasMeta(classType.meta, ":railsCableConnection")) {
			return "ApplicationCable::Connection";
		}
		var railsRoot = activeBuildContext.usesRailsNativeLayout() ? railsNativeRoot(classType) : null;
		if (railsRoot != null) {
			return RailsArtifactNamespace.constantPath(classType.pack, railsRoot, classType.name);
		}
		return RubyOutputLayout.classConstantOverride(classType.pack, classType.name) ?? rubyConstantPath(classType.pack, classType.name);
	}

	static function enumRubyConstantPath(enumType:EnumType):String {
		return rubyNativeName(enumType.meta) ?? rubyConstantPath(enumType.pack, enumType.name);
	}

	static function enumParameterFieldName(field:haxe.macro.Type.EnumField, index:Int):Null<String> {
		return switch (TypeTools.follow(field.type)) {
			case TFun(args, _) if (index >= 0 && index < args.length):
				RubyNaming.toLocalName(args[index].name);
			case _:
				null;
		}
	}

	/**
		The `app/<root>` directory that owns a Rails-native class, or null.
		`RailsArtifactNamespace` turns the packages below it into the Rails namespace.
	**/
	static function railsNativeRoot(classType:ClassType):Null<String> {
		return hasMeta(classType.meta,
			":railsModel") ? "models" : isRailsControllerType(classType) ? "controllers" : isRailsMailerType(classType) ? "mailers" : hasMeta(classType.meta,
				":railsJob") ? "jobs" : hasMeta(classType.meta, ":railsChannel") ? "channels" : null;
	}

	static function rubyFieldName(name:String, meta:Null<haxe.macro.Type.MetaAccess>, ?owner:ClassType):String {
		return RubyMemberNames.lookup(owner, name) ?? rubyNativeName(meta) ?? RubyNaming.toMethodName(name);
	}

	static function rubyNativeName(meta:Null<haxe.macro.Type.MetaAccess>):Null<String> {
		return RubyMemberNames.nativeNameOf(meta);
	}

	static function hasMeta(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Bool {
		return meta != null && meta.has != null && meta.has(name);
	}

	static function hasRubyNoEmit(meta:Null<haxe.macro.Type.MetaAccess>):Bool {
		// `@:rubyNoEmit` is the target-level contract for compile-time-only
		// authoring facades. `@:railsNoEmit` remains as a compatibility alias for
		// early RailsHx sources, but new code should prefer the Ruby-wide name.
		return hasMeta(meta, ":rubyNoEmit") || hasMeta(meta, ":railsNoEmit");
	}

	static function railsModelTableName(classType:ClassType):Null<String> {
		var explicit = metaStringValue(classType.meta, ":railsModel");
		if (explicit != null) {
			return explicit;
		}
		return RubyNaming.fileName(classType.name) + "s";
	}

	static function railsModelHasAttachments(classType:ClassType):Bool {
		for (field in classType.fields.get()) {
			if (hasMeta(field.meta, ":hasOneAttached") || hasMeta(field.meta, ":hasManyAttached")) {
				return true;
			}
		}
		return false;
	}

	static function metaStringValue(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<String> {
		return metaStringParam(meta, name, 0);
	}

	static function metaStringParam(meta:Null<haxe.macro.Type.MetaAccess>, name:String, index:Int):Null<String> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length <= index) {
			return null;
		}
		return switch (entries[0].params[index].expr) {
			case EConst(CString(value, _)) if (value.length > 0): value;
			case _: null;
		}
	}

	static function metaIntParam(meta:Null<haxe.macro.Type.MetaAccess>, name:String, index:Int):Null<Int> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length <= index) {
			return null;
		}
		return switch (entries[0].params[index].expr) {
			case EConst(CInt(value, _)): Std.parseInt(value);
			case _: null;
		}
	}

	static function metadataObject(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<Array<RubyMetadataField>> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(name);
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length != 1) {
			return null;
		}
		return switch (entries[0].params[0].expr) {
			case EObjectDecl(fields):
				[for (field in fields) {field: field.field, expr: field.expr}];
			case _:
				null;
		}
	}

	static function validateMetadataObjectKeys(fields:Array<RubyMetadataField>, allowed:Array<String>, metadataName:String, pos:Position):Void {
		for (field in fields) {
			if (allowed.indexOf(field.field) == -1) {
				Context.error('$metadataName does not support field "${field.field}".', field.expr.pos);
			}
		}
	}

	static function metadataObjectString(fields:Array<RubyMetadataField>, key:String, pos:Position, metadataName:String = "Target metadata"):String {
		for (field in fields) {
			if (field.field != key) {
				continue;
			}
			return switch (field.expr.expr) {
				case EConst(CString(value, _)): value;
				case _:
					Context.error('$metadataName field "$key" must be a string literal.', field.expr.pos);
					"";
			}
		}
		Context.error('$metadataName is missing required field "$key".', pos);
		return "";
	}

	static function metadataObjectOptionalString(fields:Array<RubyMetadataField>, key:String, pos:Position,
			metadataName:String = "Target metadata"):Null<String> {
		for (field in fields) {
			if (field.field != key) {
				continue;
			}
			return switch (field.expr.expr) {
				case EConst(CString(value, _)): value;
				case _:
					Context.error('$metadataName field "$key" must be a string literal.', field.expr.pos);
					null;
			}
		}
		return null;
	}

	static function metadataObjectInt(fields:Array<RubyMetadataField>, key:String, pos:Position, metadataName:String = "Target metadata"):Int {
		for (field in fields) {
			if (field.field != key) {
				continue;
			}
			return switch (field.expr.expr) {
				case EConst(CInt(value, _)): Std.parseInt(value);
				case _:
					Context.error('$metadataName field "$key" must be an integer literal.', field.expr.pos);
					0;
			}
		}
		Context.error('$metadataName is missing required field "$key".', pos);
		return 0;
	}

	static function metadataObjectOptionalInt(fields:Array<RubyMetadataField>, key:String, pos:Position, metadataName:String = "Target metadata"):Null<Int> {
		for (field in fields) {
			if (field.field != key) {
				continue;
			}
			return switch (field.expr.expr) {
				case EConst(CInt(value, _)): Std.parseInt(value);
				case _:
					Context.error('$metadataName field "$key" must be an integer literal.', field.expr.pos);
					null;
			}
		}
		return null;
	}

	static function validationTargetName(field:ClassVarData):String {
		var explicit = metaStringValue(field.field.meta, ":validates");
		if (explicit != null) {
			return RubyNaming.toMethodName(explicit);
		}
		var name = field.field.name;
		var suffix = "Validation";
		if (StringTools.endsWith(name, suffix) && name.length > suffix.length) {
			name = name.substr(0, name.length - suffix.length);
		}
		return RubyNaming.toMethodName(name);
	}

	static function validationOptions(meta:Null<haxe.macro.Type.MetaAccess>):Array<String> {
		if (meta == null || meta.extract == null) {
			return [];
		}
		var entries = meta.extract(":validates");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return [];
		}
		var params = entries[0].params;
		var options = switch (params[0].expr) {
			case EObjectDecl(_): params[0];
			case _ if (params.length > 1): params[1];
			case _: null;
		}
		return options == null ? [] : metadataObjectOptions(options, true);
	}

	static function railsEnumOptions(meta:Null<haxe.macro.Type.MetaAccess>):String {
		if (meta == null || meta.extract == null) {
			return "{}";
		}
		var entries = meta.extract(":railsEnum");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return "{}";
		}
		return metadataValueCode(entries[0].params[0]);
	}

	static function railsAssociationOptionsSuffix(meta:Null<haxe.macro.Type.MetaAccess>, name:String, type:Type):String {
		var entries = meta == null || meta.extract == null ? [] : meta.extract(name);
		var options = entries.length == 0
			|| entries[0].params == null
			|| entries[0].params.length == 0 ? [] : railsAssociationOptions(entries[0].params[0]);
		var target = activeBuildContext.usesRailsNativeLayout() ? RailsArtifactNamespace.associationClassName(type, options) : null;
		if (target != null) {
			options.push("class_name: " + quoteRubyStringForCode(target));
		}
		return options.length == 0 ? "" : ", " + options.join(", ");
	}

	static function railsAssociationOptions(expr:haxe.macro.Expr):Array<String> {
		return switch (expr.expr) {
			case EObjectDecl(fields):
				[for (field in fields) railsAssociationOption(field.field, field.expr)];
			case _:
				[];
		}
	}

	static function railsAssociationOption(name:String, expr:haxe.macro.Expr):String {
		var rubyName = RubyNaming.toMethodName(name);
		var value = switch (name) {
			case "dependent" | "inverseOf" | "through" | "source":
				railsSymbolOptionValue(expr);
			case "foreignKey":
				railsStringMethodOptionValue(expr);
			case "className":
				metadataValueCode(expr);
			case _:
				metadataValueCode(expr);
		}
		return rubyName + ": " + value;
	}

	static function railsSymbolOptionValue(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)):
				":" + RubyNaming.toMethodName(value);
			case _:
				metadataValueCode(expr);
		}
	}

	static function railsStringMethodOptionValue(expr:haxe.macro.Expr):String {
		return switch (expr.expr) {
			case EConst(CString(value, _)):
				quoteRubyStringForCode(RubyNaming.toMethodName(value));
			case _:
				metadataValueCode(expr);
		}
	}

	static function railsCallbackNames(meta:Null<haxe.macro.Type.MetaAccess>):Array<String> {
		if (meta == null || meta.extract == null) {
			return [];
		}
		var names:Array<String> = [];
		var callbackPairs:Array<{metaName:String, rubyName:String}> = [
			{metaName: ":beforeValidation", rubyName: "before_validation"},
			{metaName: ":afterValidation", rubyName: "after_validation"},
			{metaName: ":beforeSave", rubyName: "before_save"},
			{metaName: ":afterSave", rubyName: "after_save"},
			{metaName: ":beforeCreate", rubyName: "before_create"},
			{metaName: ":afterCreate", rubyName: "after_create"},
			{metaName: ":beforeUpdate", rubyName: "before_update"},
			{metaName: ":afterUpdate", rubyName: "after_update"},
			{metaName: ":beforeDestroy", rubyName: "before_destroy"},
			{metaName: ":afterDestroy", rubyName: "after_destroy"},
			{metaName: ":afterCommit", rubyName: "after_commit"},
			{metaName: ":afterRollback", rubyName: "after_rollback"}
		];
		for (callback in callbackPairs) {
			if (meta.extract(callback.metaName).length > 0) {
				names.push(callback.rubyName);
			}
		}
		for (entry in meta.extract(":railsCallback")) {
			if (entry.params != null && entry.params.length > 0) {
				switch (entry.params[0].expr) {
					case EConst(CString(value, _)):
						names.push(RubyNaming.toMethodName(value));
					case _:
				}
			}
		}
		return names;
	}

	static function metadataObjectOptions(expr:haxe.macro.Expr, railsValidationRegex:Bool = false):Array<String> {
		return switch (expr.expr) {
			case EObjectDecl(fields):
				[
					for (field in fields)
						RubyNaming.toMethodName(field.field) + ": " + metadataValueCode(field.expr, railsValidationRegex)
				];
			case _:
				[];
		}
	}

	static function metadataValueCode(expr:haxe.macro.Expr, railsValidationRegex:Bool = false):String {
		return switch (expr.expr) {
			case EConst(CIdent("true")): "true";
			case EConst(CIdent("false")): "false";
			case EConst(CIdent("null")): "nil";
			case EConst(CString(value, _)): quoteRubyStringForCode(value);
			case EConst(CInt(value, _)): value;
			case EConst(CFloat(value, _)): value;
			case EConst(CRegexp(pattern, options)): rubyRegexLiteral(pattern, options, railsValidationRegex);
			case EArrayDecl(values): "[" + [for (value in values) metadataValueCode(value, railsValidationRegex)].join(", ") + "]";
			case EObjectDecl(fields): "{" + [
					for (field in fields)
						RubyNaming.toMethodName(field.field) + ": " + metadataValueCode(field.expr, railsValidationRegex)
				].join(", ") + "}";
			case _: "nil";
		}
	}

	static function rubyRegexLiteral(pattern:String, options:String, railsValidationRegex:Bool = false):String {
		var flags = options == "i" ? "i" : "";
		if (railsValidationRegex) {
			pattern = railsValidationRegexPattern(pattern);
		}
		return "/" + RubyStringLiteral.regexSource(pattern) + "/" + flags;
	}

	static function railsValidationRegexPattern(pattern:String):String {
		if (StringTools.startsWith(pattern, "^")) {
			pattern = "\\A" + pattern.substr(1);
		}
		if (StringTools.endsWith(pattern, "$") && !hasEscapedFinalDollar(pattern)) {
			pattern = pattern.substr(0, pattern.length - 1) + "\\z";
		}
		return pattern;
	}

	static function hasEscapedFinalDollar(pattern:String):Bool {
		if (pattern.length < 2 || pattern.charAt(pattern.length - 1) != "$") {
			return false;
		}
		var slashCount = 0;
		var index = pattern.length - 2;
		while (index >= 0 && pattern.charAt(index) == "\\") {
			slashCount++;
			index--;
		}
		return slashCount % 2 == 1;
	}

	static function railsColumnBoolOption(meta:Null<haxe.macro.Type.MetaAccess>, name:String, fallback:Bool):Bool {
		var expr = railsColumnOption(meta, name);
		if (expr == null) {
			return fallback;
		}
		return switch (expr.expr) {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: fallback;
		}
	}

	static function railsColumnStringOption(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<String> {
		var expr = railsColumnOption(meta, name);
		if (expr == null) {
			return null;
		}
		return switch (expr.expr) {
			case EConst(CString(value, _)) if (value.length > 0): RubyNaming.toMethodName(value);
			case _: null;
		}
	}

	static function railsColumnIntOption(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<Int> {
		var expr = railsColumnOption(meta, name);
		if (expr == null) {
			return null;
		}
		return switch (expr.expr) {
			case EConst(CInt(value, _)): Std.parseInt(value);
			case _: null;
		}
	}

	static function railsColumnValueOption(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<String> {
		var expr = railsColumnOption(meta, name);
		return expr == null ? null : metadataValueCode(expr);
	}

	static function railsColumnOption(meta:Null<haxe.macro.Type.MetaAccess>, name:String):Null<haxe.macro.Expr> {
		if (meta == null || meta.extract == null) {
			return null;
		}
		var entries = meta.extract(":railsColumn");
		if (entries.length == 0 || entries[0].params == null || entries[0].params.length == 0) {
			return null;
		}
		return switch (entries[0].params[0].expr) {
			case EObjectDecl(fields):
				var found:Null<haxe.macro.Expr> = null;
				for (field in (fields : Array<RubyMetadataField>)) {
					if (field.field == name) {
						found = field.expr;
						break;
					}
				}
				found;
			case _:
				null;
		}
	}

	static function railsColumnTypeLabel(type:haxe.macro.Type):String {
		return switch (type) {
			case TType(ref, params) if (ref.get().name == "Null" && params.length == 1):
				railsColumnTypeLabel(params[0]);
			case TAbstract(ref, params) if (ref.get().name == "Null" && params.length == 1):
				railsColumnTypeLabel(params[0]);
			case TLazy(lazy):
				railsColumnTypeLabel(lazy());
			case _:
				typeLabel(type);
		}
	}

	static function isNullableType(type:haxe.macro.Type):Bool {
		return switch (type) {
			case TType(ref, _) if (ref.get().name == "Null"): true;
			case TAbstract(ref, _) if (ref.get().name == "Null"): true;
			case TLazy(lazy): isNullableType(lazy());
			case _: false;
		}
	}

	static function railsTypeName(haxeType:String):String {
		return switch (haxeType) {
			case "String": "string";
			case "Bool": "boolean";
			case "Int": "integer";
			case "Float": "float";
			case "Date": "date";
			case "Dynamic": "json";
			case _: RubyNaming.toMethodName(haxeType);
		}
	}

	static function typeLabel(type:haxe.macro.Type):String {
		return switch (type) {
			case TAbstract(ref, _): ref.get().name;
			case TInst(ref, _): ref.get().name;
			case TEnum(ref, _): ref.get().name;
			case TType(ref, _): ref.get().name;
			case TDynamic(_): "Dynamic";
			case TFun(_, _): "Function";
			case TAnonymous(_): "Anonymous";
			case TLazy(lazy): typeLabel(lazy());
			case TMono(_): "Unknown";
		}
	}

	static function rubySymbolLiteral(value:String):String {
		return ":" + (isSimpleRubySymbol(value) ? value : quoteRubyStringForCode(value));
	}

	static function isRubyBangOrPredicateMethodName(value:String):Bool {
		return value != null && ~/^[a-z_][a-z0-9_]*[!?]$/.match(value);
	}

	static function isSimpleRubySymbol(value:String):Bool {
		if (value == null || value.length == 0) {
			return false;
		}
		var first = value.charCodeAt(0);
		if (!isRubyIdentStart(first)) {
			return false;
		}
		var limit = value.length;
		var last = value.charAt(value.length - 1);
		if (last == "!" || last == "?" || last == "=") {
			limit--;
		}
		for (i in 1...limit) {
			if (!isRubyIdentPart(value.charCodeAt(i))) {
				return false;
			}
		}
		return true;
	}

	static function isRubyIdentStart(code:Int):Bool {
		return code == 95 || (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
	}

	static function isRubyIdentPart(code:Int):Bool {
		return isRubyIdentStart(code) || (code >= 48 && code <= 57);
	}

	static function withLocalNameScope<T>(args:Array<TVar>, build:Void->T):T {
		var previous = localNameScope;
		localNameScope = newLocalNameScope();
		for (arg in args) {
			localName(arg);
		}
		try {
			var result = build();
			localNameScope = previous;
			return result;
		} catch (e:Dynamic) {
			localNameScope = previous;
			throw e;
		}
	}

	/** Scopes one validated owned-method plan across recursive expression lowering. **/
	static function withActiveRubyCallableContext<T>(context:ActiveRubyCallableContext, build:Void->T):T {
		var previous = activeRubyCallableContext;
		activeRubyCallableContext = context;
		try {
			var result = build();
			activeRubyCallableContext = previous;
			return result;
		} catch (error:Dynamic) {
			// Haxe macro/compiler callbacks may throw non-Exception values. Keep the
			// untyped catch local to state restoration; it never enters generated code
			// or a public RubyHx API.
			activeRubyCallableContext = previous;
			throw error;
		}
	}

	/** Scopes the Haxe method identity used to validate native Ruby `super`. **/
	static function withActiveRubyMethodName<T>(name:String, build:Void->T):T {
		var previous = activeRubyMethodName;
		activeRubyMethodName = name;
		// Context.error aborts compilation, so successful restoration is sufficient;
		// unlike macro exception seams this helper needs no broad catch.
		var result = build();
		activeRubyMethodName = previous;
		return result;
	}

	static function newLocalNameScope():LocalNameScope {
		return {names: [], nextByBase: [], capturedSelfAliases: []};
	}

	static function localName(v:TVar):String {
		if (localNameScope == null) {
			localNameScope = newLocalNameScope();
		}
		var existing = localNameScope.names.get(v.id);
		if (existing != null) {
			return existing;
		}
		var base = RubyNaming.toLocalName(v.name);
		var next = localNameScope.nextByBase.exists(base) ? localNameScope.nextByBase.get(base) : 0;
		localNameScope.nextByBase.set(base, next + 1);
		var name = next == 0 && base != "self" ? base : base + "__hx" + Std.string(next);
		localNameScope.names.set(v.id, name);
		return name;
	}

	/** Reserves a Ruby-owned local such as a required keyword binding. **/
	static function reserveLocalName(name:String):Void {
		if (localNameScope == null) {
			localNameScope = newLocalNameScope();
		}
		if (!localNameScope.nextByBase.exists(name)) {
			localNameScope.nextByBase.set(name, 1);
		}
	}

	/** Allocates a meaningful compiler local while sharing Haxe collision rules. **/
	static function allocateSyntheticLocalName(base:String):String {
		if (localNameScope == null) {
			localNameScope = newLocalNameScope();
		}
		var normalized = RubyNaming.toLocalName(base);
		var next = localNameScope.nextByBase.exists(normalized) ? localNameScope.nextByBase.get(normalized) : 0;
		localNameScope.nextByBase.set(normalized, next + 1);
		return next == 0 && normalized != "self" ? normalized : normalized + "__hx" + Std.string(next);
	}

	static function markCapturedSelfAlias(v:TVar):Void {
		if (localNameScope == null) {
			localNameScope = newLocalNameScope();
		}
		localNameScope.capturedSelfAliases.set(v.id, true);
	}

	static function isCapturedSelfAlias(v:TVar):Bool {
		return localNameScope != null && localNameScope.capturedSelfAliases.exists(v.id);
	}

	static function isCapturedSelfAliasDeclaration(v:TVar, init:Null<TypedExpr>):Bool {
		if (init == null || !isCapturedSelfAliasName(v.name)) {
			return false;
		}
		return switch (unwrapTypedExpr(init).expr) {
			case TConst(TThis): true;
			case _: false;
		}
	}

	static function isCapturedSelfAliasName(name:String):Bool {
		return name == "gthis" || name == "_gthis";
	}

	static function compileBinaryOp(op:haxe.macro.Expr.Binop, lhs:TypedExpr, rhs:TypedExpr, ?resultType:haxe.macro.Type):RubyExpr {
		return switch (op) {
			case OpDiv:
				hxrubyCall(RubyRuntimeHelper.MathDivide, [compileExpr(lhs), compileExpr(rhs)]);
			case OpMod if (activeBuildContext.isPortable()):
				markCoreRuntimeUse();
				RubyNumericLowering.remainder(compileExpr(lhs), compileExpr(rhs));
			case OpAdd if (RubyStringConcatSemantics.isConcat(lhs, rhs)):
				RubyBinary("+", RubyStringConcatSemantics.operand(lhs, compileExpr, compileRubyStringifyParam),
					RubyStringConcatSemantics.operand(rhs, compileExpr, compileRubyStringifyParam));
			case OpAdd if (RubyDynamicValueSemantics.isDynamic(lhs) || RubyDynamicValueSemantics.isDynamic(rhs)):
				hxrubyCall(RubyRuntimeHelper.DynamicAdd, [compileExpr(lhs), compileExpr(rhs)]);
			// Haxe Int shifts use the low five count bits and a signed 32-bit left
			// operand. Ruby accepts arbitrary counts and grows Integer precision, so
			// direct `<<`/`>>` would silently diverge for counts such as 32 or 33.
			case OpShl: RubyInt32Lowering.shiftLeft(compileExpr(lhs), compileExpr(rhs));
			case OpShr: RubyInt32Lowering.shiftRight(compileExpr(lhs), compileExpr(rhs));
			case OpUShr: RubyInt32Lowering.shiftRightUnsigned(compileExpr(lhs), compileExpr(rhs));
			case OpEq | OpNotEq:
				RubyEqualityLowering.compare(op == OpNotEq, lhs, rhs, compileExpr(lhs), compileExpr(rhs), markCoreRuntimeUse);
			case _:
				clampInt32Result(resultType, RubyBinary(binopToRuby(op), compileExpr(lhs), compileExpr(rhs)));
		}
	}

	static function isInt32Type(type:Null<haxe.macro.Type>):Bool {
		return type != null && TypeTools.toString(type) == "haxe.Int32";
	}

	/**
		Report whether a typed producer has already enforced the `haxe.Int32` range.

		Int32 casts are result boundaries in Haxe, but blindly wrapping every nested
		boundary would emit repeated centered-modulo expressions around increments,
		assignments, and compiler-generated result blocks. Those producers already
		normalize from their Int32 type contract, so walking through transparent AST
		wrappers keeps the generated Ruby readable without weakening the range check.
	**/
	static function isNormalizedInt32Expr(expr:TypedExpr):Bool {
		if (isInt32Type(expr.t)) {
			return true;
		}
		return switch (expr.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _):
				isNormalizedInt32Expr(inner);
			case TUnop((OpIncrement | OpDecrement), _, inner):
				isInt32Type(inner.t);
			case TBinop(OpAssign, lhs, _):
				isInt32Type(lhs.t);
			case TBlock(expressions) if (expressions.length > 0):
				var last = expressions[expressions.length - 1];
				switch (last.expr) {
					case TLocal(returned):
						var normalized = false;
						for (candidate in expressions) {
							switch (candidate.expr) {
								case TVar(variable, init) if (variable.id == returned.id && init != null):
									normalized = isNormalizedInt32Expr(init);
								case _:
							}
						}
						normalized;
					case _:
						isNormalizedInt32Expr(last);
				}
			case _:
				false;
		}
	}

	static function clampInt32Result(type:Null<haxe.macro.Type>, value:RubyExpr):RubyExpr {
		return isInt32Type(type) ? RubyInt32Lowering.clamp(value) : value;
	}

	static function isArrayExpr(expr:TypedExpr):Bool {
		return switch (TypeTools.follow(expr.t)) {
			case TInst(classRef, _):
				var classType = classRef.get();
				fullTypeName(classType.pack, classType.name) == "Array";
			case _:
				false;
		}
	}

	/** Allocates the readable source-position loop temp without bypassing collision tracking. **/
	static function allocateLoopIteratorName(variableName:String, iterable:TypedExpr):String {
		var pos = Context.getPosInfos(iterable.pos);
		return allocateSyntheticLocalName("hx_iter_" + variableName + "_" + pos.min);
	}

	static function binopToRuby(op:haxe.macro.Expr.Binop):String {
		return switch (op) {
			case OpAdd: "+";
			case OpSub: "-";
			case OpMult: "*";
			case OpDiv: "/";
			case OpMod: "%";
			case OpEq: "==";
			case OpNotEq: "!=";
			case OpGt: ">";
			case OpGte: ">=";
			case OpLt: "<";
			case OpLte: "<=";
			case OpBoolAnd: "&&";
			case OpBoolOr: "||";
			case OpAnd: "&";
			case OpOr: "|";
			case OpXor: "^";
			case OpShl: "<<";
			case OpShr | OpUShr: ">>";
			case OpAssign: "=";
			case OpAssignOp(inner): binopToRuby(inner);
			case _: "+";
		}
	}

	static function unopToRuby(op:haxe.macro.Expr.Unop):String {
		return switch (op) {
			case OpNot: "!";
			case OpNeg: "-";
			case OpNegBits: "~";
			case OpIncrement | OpDecrement: "";
			case _: "";
		}
	}

	static function printInlineExpr(expr:TypedExpr):String {
		return reflaxe.ruby.ast.RubyASTPrinter.printExpr(compileExpr(expr));
	}

	static function templateConditionalExpr(cond:String, thenExpr:String, elseExpr:String):String {
		return "(" + cond + " ? " + thenExpr + " : " + elseExpr + ")";
	}

	static function quoteRubyStringForCode(value:String):String {
		return RubyStringLiteral.quote(value);
	}

	static function RubyNilStatement():RubyStatement {
		return RubyExprStatement(RubyNil);
	}
}
#else
class RubyCompiler {
	public function new() {}
}
#end
