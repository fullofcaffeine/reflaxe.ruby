package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubySymbolLiteral.rubySymbolLiteral;
import reflaxe.ruby.compiler.RubyMetadataLiterals.fullTypeName;
import reflaxe.ruby.compiler.RubyMetadataLiterals.metaStringValue;
import reflaxe.ruby.compiler.RubyMetadataLiterals.unwrapTypedExpr;
import reflaxe.ruby.naming.RubyNaming;

/**
	Lowers the ActiveJob class macros of a `@:railsJob` class to Ruby lines.

	The canonical source is `static final lifecycle = { queueAs(...); retryOn(...);
	discardOn(...); }`. The `rails.macros.JobDsl` macros rewrite that block into
	`rails.active_job.LifecycleDecl` marker calls whose arguments are literals,
	and this module reads the markers back into `queue_as`, `retry_on`, and
	`discard_on` lines. The legacy `@:queueAs`, `@:retryOn`, and `@:discardOn`
	metadata lowers to the same lines for compatibility.

	Every input is a literal, so the module lowers no expression and keeps no
	state. It has no dependency on `RubyCompiler`. The root emits the job class
	and its methods and calls this module only for the class-macro lines.
**/
class RailsJobLifecycle {
	/**
		The class-macro lines of the legacy `@:queueAs`, `@:retryOn`, and `@:discardOn`
		metadata on a job class. The root appends them after `lifecycleLines`.
	**/
	public static function metadataLines(classType:ClassType):Array<String> {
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

	/**
		The class-macro lines of `static final lifecycle = { ... }`, in source order.

		Returns no lines when the job declares no `lifecycle` field. A field that
		is not static, has no initializer, or holds anything other than `JobDsl`
		marker calls is a compile error.
	**/
	public static function lifecycleLines(varFields:Array<ClassVarData>):Array<String> {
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

	/** True for the `lifecycle` declaration field, which the root must not emit as a Ruby member. **/
	public static function isLifecycleField(field:ClassVarData):Bool {
		return field.field.name == "lifecycle";
	}

	static function railsJobLifecycleEntries(expr:TypedExpr):Array<TypedExpr> {
		var unwrapped = unwrapTypedExpr(expr);
		return switch (unwrapped.expr) {
			case TBlock(entries):
				entries;
			case TArrayDecl(values) if (values.length == 0):
				[];
			// Haxe reduces a block with one expression to that expression, so
			// `{ queueAs("x"); }` arrives as the marker call itself. The controller
			// lifecycle, the cable identifiers, and the routes accept it the same
			// way; `railsJobLifecycleDecl` still rejects a call that is not a marker.
			case TCall(_, _):
				[unwrapped];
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

	/** Same rule as the root compiler helper of this name: a `::`-separated Ruby constant path. **/
	static function isSafeRubyConstantPath(value:String):Bool {
		return ~/^[A-Z][A-Za-z0-9_]*(::[A-Z][A-Za-z0-9_]*)*$/.match(value);
	}
}
#end
