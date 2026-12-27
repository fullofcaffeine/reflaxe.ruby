package reflaxe.ruby;

#if macro
import haxe.macro.Compiler as MacroCompiler;
import reflaxe.BaseCompiler.BaseCompilerFileOutputType;
import reflaxe.ReflectCompiler;
import reflaxe.macros.TypingWarnings;
import reflaxe.ruby.compiler.RubyBuildContextResolver;
import reflaxe.ruby.compiler.RubyCheckOnlyOutput;
import reflaxe.ruby.compiler.RubyCompileServerPolicy;
import reflaxe.ruby.compiler.RubyExceptionLowering;
import reflaxe.ruby.compiler.RubyStageTimes;
import reflaxe.ruby.macros.BoundaryEnforcer;
import reflaxe.ruby.macros.RailsInlineMarkup;
import reflaxe.ruby.macros.RubyExtensionMacro;
import reflaxe.ruby.macros.StrictModeEnforcer;
import reflaxe.ruby.rails.RailsMigrationModelLoading;
import rails.macros.HotwireContractMacro;
#end

class CompilerInit {
	#if macro
	static var initialized = false;

	public static function Start():Void {
		if (!BuildDetection.isRubyBuild()) {
			return;
		}

		if (initialized) {
			return;
		}
		initialized = true;
		RubyStageTimes.install();

		CompilerBootstrap.Start();
		RubyCompileServerPolicy.separateProjects();
		// Custom-target builds still need a stable target define so libraries and
		// application code can use the conventional `#if ruby` branch.
		MacroCompiler.define("ruby");
		RailsInlineMarkup.enable();
		HotwireContractMacro.enable();
		MacroCompiler.addGlobalMetadata("", "@:build(reflaxe.ruby.macros.RubyExtensionMacro.build())", true, true, false);

		var buildContext = RubyBuildContextResolver.resolve();
		BoundaryEnforcer.init();
		if (buildContext.isPortable()) {
			MacroCompiler.define("ruby_portable");
		} else {
			MacroCompiler.define("ruby_first");
			MacroCompiler.define("ruby_idiomatic");
		}
		if (buildContext.strictUserBoundaries) {
			MacroCompiler.define(RubyBuildContextResolver.STRICT_DEFINE);
		}
		StrictModeEnforcer.init();

		RubyExceptionLowering.bridgeStdException();
		// Ruby output has files that depend on every type, so a compile server
		// must generate the whole program on each compile.
		RubyCompileServerPolicy.requireFullGeneration();
		// Before the generator, whose warnings come after those of typing.
		TypingWarnings.install();
		ReflectCompiler.Start();
		RailsMigrationModelLoading.install();
		var compiler = new RubyCompiler();
		RubyCheckOnlyOutput.install(compiler);
		ReflectCompiler.AddCompiler(compiler, {
			fileOutputExtension: ".rb",
			outputDirDefineName: buildContext.outputDirDefineName,
			fileOutputType: FilePerModule,
			targetCodeInjectionName: buildContext.targetCodeInjectionName,
			expressionPreprocessors: [],
			ignoreBodilessFunctions: false,
			ignoreExterns: true
		});
	}
	#else
	public static function Start():Void {}
	#end
}
