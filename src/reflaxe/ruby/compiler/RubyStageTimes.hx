package reflaxe.ruby.compiler;

import haxe.macro.Type.ModuleType;
#if (macro && reflaxe_ruby_stage_times)
import haxe.Json;
import haxe.macro.Context;
import haxe.macro.Type.BaseType;
import reflaxe.helpers.ModuleTypeHelper;
import sys.io.File;
#end

/** A part of the compile that `RubyStageTimes` times wherever it runs. **/
enum abstract RubyStageSection(String) to String {
	/** `RubyExtensionMacro.build`, the build macro that the compiler adds to every type. **/
	var RubyExtensionBuild = "macro.ruby_extension";

	/** `RailsInlineMarkup.build`, the HHX build macro on every type. **/
	var RailsInlineMarkupBuild = "macro.rails_inline_markup";

	/** `rails.macros.ModelMacro.build`, once for each ActiveRecord model. **/
	var RailsModelBuild = "macro.rails_model";

	/** `RubyRequireCollector.collect`, once for each module that gets a file. **/
	var RequireCollection = "require_collector";

	/** `RubyASTValidator`: one read-only pass for each printed file, which also checks the subtrees embedded since the previous file. **/
	var AstValidation = "ast_validation";
}

/** A work counter of `RubyStageTimes`. The value is the index in its counter list. **/
enum abstract RubyStageCounter(Int) to Int {
	/** Calls of the expression lowering entry of `RubyCompiler`. **/
	var ExpressionsLowered = 0;

	/** Calls that asked the special-call table (`RubySpecialCalls`) for a matcher. **/
	var SpecialCallLookups = 1;

	/** Lookups that a matcher claimed. **/
	var SpecialCallClaims = 2;

	/** `RubyASTPrinter.printFile` and `printEmbeddedStatements` calls: each class and enum file, and each statement list that a Rails artifact prints. **/
	var PrintFileCalls = 3;

	/** Characters that those calls returned. **/
	var PrintedCharacters = 4;
}

/**
	Stage attribution for one compile, for `npm run benchmark:stages`.

	Why: a whole-compile time does not say where the time goes, and Haxe's
	`--times` table gives wrong absolute seconds on Apple Silicon (see
	`docs/performance.md`). This module reads the wall clock and the process
	CPU clock at the stage boundaries of the Reflaxe pipeline, and charges the
	time of a few named parts of the compile to those parts wherever they run.

	How: `-D reflaxe_ruby_stage_times=<file>` writes one JSON report to the
	file after the output is written. Without a value, or with `--no-output`,
	it prints a one-line summary instead. Without the define every function here is an empty
	inline function, so the calls in the compiler cost nothing and the
	generated Ruby does not change.

	- A phase (`phase`) starts at a boundary and ends where the next one
	  starts. `bootstrap` and `install` take the first two marks; the onAfterTyping
	  and onAfterGenerate callbacks that `install` registers take the mark
	  after typing and the end mark. The callback for the end runs after the one
	  that Reflaxe registered, so it sees the files written.
	- A section (`enter`/`leave`, `measure`, and `module` for each type that
	  Reflaxe visits) gets self time: a nested section pauses the outer one,
	  so the section times do not overlap. A section left open by an exception
	  is closed by the next `leave` of an outer section.
	- A counter (`count`) adds to one integer.

	The process that runs the compile cannot see its own start or exit, so the
	benchmark script measures the whole wall time outside and puts the time
	before the first mark and after the end mark in two more rows.
**/
class RubyStageTimes {
	#if (macro && reflaxe_ruby_stage_times)
	static inline final DEFINE = "reflaxe_ruby_stage_times";
	static final phases:Array<RubyStageMark> = [];
	static final frames:Array<RubyStageMark> = [];
	static final totals:Map<String, RubyStageTotal> = [];
	static final sectionOrder:Array<String> = [];
	static final counters:Array<Int> = [0, 0, 0, 0, 0];
	static var typeDepth = -1;
	static var clockReads = 0;
	static var typed = false;
	#end

	/** First mark: `CompilerBootstrap.Start`, before the compiler's own sources are typed. **/
	public static inline function bootstrap():Void {
		#if (macro && reflaxe_ruby_stage_times)
		markPhase("compiler_typing");
		#end
	}

	/** Second mark and the callbacks for the rest: `CompilerInit.Start`, for a Ruby build only. **/
	public static inline function install():Void {
		#if (macro && reflaxe_ruby_stage_times)
		installCallbacks();
		#end
	}

	/** Starts the named phase and ends the one before it. **/
	public static inline function phase(name:String):Void {
		#if (macro && reflaxe_ruby_stage_times)
		markPhase(name);
		#end
	}

	/** Opens a section. Returns the value that `leave` takes. **/
	public static inline function enter(section:RubyStageSection):Int {
		#if (macro && reflaxe_ruby_stage_times)
		return enterSection(section);
		#else
		return 0;
		#end
	}

	/** Closes the section that `enter` returned `depth` for, and any section that is still open inside it. **/
	public static inline function leave(depth:Int):Void {
		#if (macro && reflaxe_ruby_stage_times)
		leaveSection(depth);
		#end
	}

	/** Runs `run` as one section. Without the define this is a plain call of `run`. **/
	public static inline function measure<T>(section:RubyStageSection, run:() -> T):T {
		#if (macro && reflaxe_ruby_stage_times)
		var depth = enterSection(section);
		var result = run();
		leaveSection(depth);
		return result;
		#else
		return run();
		#end
	}

	/**
		Charges the time from now to the next call to the type that Reflaxe
		visits now (null: none). Called from `RubyCompiler.setupModule`.
	**/
	public static inline function module(type:Null<ModuleType>):Void {
		#if (macro && reflaxe_ruby_stage_times)
		switchModule(type);
		#end
	}

	/** Adds `amount` to a work counter. **/
	public static inline function count(counter:RubyStageCounter, amount:Int = 1):Void {
		#if (macro && reflaxe_ruby_stage_times)
		counters[counter] += amount;
		#end
	}

	#if (macro && reflaxe_ruby_stage_times)
	static function now():RubyStageMark {
		clockReads++;
		return {name: "", wall: Sys.time(), cpu: Sys.cpuTime()};
	}

	static function markPhase(name:String):Void {
		var time = now();
		time.name = name;
		phases.push(time);
	}

	static function installCallbacks():Void {
		markPhase("program_typing");
		// The first onAfterTyping callback runs before the checks that other
		// compiler modules register there. The onAfterGenerate callback is
		// registered here, after `ReflectCompiler.Start` registered its own,
		// so it runs after Reflaxe has written the files.
		Context.onAfterTyping(_ -> {
			if (!typed) {
				typed = true;
				markPhase("post_typing");
				Context.onAfterGenerate(finish);
			}
		});
	}

	static function enterSection(name:String):Int {
		var time = now();
		if (frames.length > 0) {
			charge(frames[frames.length - 1], time);
		}
		var total = totals.get(name);
		if (total == null) {
			total = {wall: 0.0, cpu: 0.0, calls: 0};
			totals.set(name, total);
			sectionOrder.push(name);
		}
		total.calls++;
		time.name = name;
		frames.push(time);
		return frames.length - 1;
	}

	/** Only the innermost frame runs; the frames under it were charged when they were paused. **/
	static function leaveSection(depth:Int):Void {
		if (frames.length <= depth) {
			return;
		}
		var time = now();
		charge(frames.pop(), time);
		while (frames.length > depth) {
			frames.pop();
		}
		if (frames.length > 0) {
			var resumed = frames[frames.length - 1];
			resumed.wall = time.wall;
			resumed.cpu = time.cpu;
		}
	}

	static function charge(frame:RubyStageMark, time:RubyStageMark):Void {
		var total = totals.get(frame.name);
		total.wall += time.wall - frame.wall;
		total.cpu += time.cpu - frame.cpu;
	}

	static function switchModule(type:Null<ModuleType>):Void {
		if (typeDepth >= 0) {
			leaveSection(typeDepth);
			typeDepth = -1;
		}
		if (type != null) {
			typeDepth = enterSection(typeSection(type));
		}
	}

	/** Rails artifact kinds by their metadata; other types by kind and by whether they come from a `std` directory. **/
	static function typeSection(type:ModuleType):String {
		return switch (type) {
			case TClassDecl(_): classSection(ModuleTypeHelper.getCommonData(type));
			case TEnumDecl(_): "type.enum." + origin(ModuleTypeHelper.getCommonData(type));
			case TTypeDecl(_): "type.typedef";
			case TAbstract(_): "type.abstract";
		}
	}

	static function classSection(base:BaseType):String {
		var meta = base.meta;
		return if (meta.has(":railsTemplate")) {
			"type.rails.template";
		} else if (meta.has(":railsModel")) {
			"type.rails.model";
		} else if (meta.has(":railsController") || meta.has(":railsApplicationController")) {
			"type.rails.controller";
		} else if (meta.has(":railsMigration")) {
			"type.rails.migration";
		} else if (meta.has(":railsRoutes")) {
			"type.rails.routes";
		} else if (meta.has(":railsTest")) {
			"type.rails.test";
		} else if (meta.has(":railsMailer") || meta.has(":railsMailerPreview") || meta.has(":railsJob") || meta.has(":railsChannel")
			|| meta.has(":railsCableConnection")) {
			"type.rails.other";
		} else {
			"type.class." + origin(base);
		}
	}

	static function origin(base:BaseType):String {
		var file = StringTools.replace(Context.getPosInfos(base.pos).file, "\\", "/");
		return file.indexOf("/std/") >= 0 || StringTools.startsWith(file, "std/") ? "std" : "app";
	}

	static function finish():Void {
		leaveSection(0);
		var end = now();
		var target = Context.definedValue(DEFINE);
		if (target == null || target == "" || target == "1" || RubyCheckOnlyOutput.requested()) {
			Context.info(summary(end), Context.currentPos());
			return;
		}
		var report = {
			schema: 1,
			clock: "wall: Sys.time(), seconds since the epoch; cpu: Sys.cpuTime(), CPU seconds of the Haxe process",
			phases: [for (mark in phases) {name: mark.name, wall: mark.wall, cpu: mark.cpu}],
			end: {wall: end.wall, cpu: end.cpu},
			sections: [
				for (name in sectionOrder) {
					var total = totals.get(name);
					{
						name: name,
						wallSeconds: total.wall,
						cpuSeconds: total.cpu,
						calls: total.calls
					};
				}
			],
			counters: {
				expressionsLowered: counters[RubyStageCounter.ExpressionsLowered],
				specialCallLookups: counters[RubyStageCounter.SpecialCallLookups],
				specialCallClaims: counters[RubyStageCounter.SpecialCallClaims],
				printFileCalls: counters[RubyStageCounter.PrintFileCalls],
				printedCharacters: counters[RubyStageCounter.PrintedCharacters]
			},
			clockReads: clockReads
		};
		File.saveContent(target, Json.stringify(report, null, "  ") + "\n");
	}

	static function summary(end:RubyStageMark):String {
		var parts = [];
		for (index in 0...phases.length) {
			var next = index + 1 < phases.length ? phases[index + 1] : end;
			parts.push(phases[index].name + " " + Math.round((next.wall - phases[index].wall) * 1000) + " ms");
		}
		return "[reflaxe-ruby-stage-times] " + parts.join(", ");
	}
	#end
}

#if (macro && reflaxe_ruby_stage_times)
/** A clock reading. A phase mark keeps its phase name; a section frame keeps its section name and the time it last resumed. **/
private typedef RubyStageMark = {
	var name:String;
	var wall:Float;
	var cpu:Float;
}

private typedef RubyStageTotal = {
	var wall:Float;
	var cpu:Float;
	var calls:Int;
}
#end
