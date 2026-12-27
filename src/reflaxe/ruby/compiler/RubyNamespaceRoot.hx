package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.naming.RubyNaming;

/**
	Owns the opt-in namespace root of pure Ruby output.

	By default the compiler declares every Haxe root type, every package module
	(`Haxe`, `Ruby`, `Sys`) and the hxruby runtime (`HXRuby`, `HxException`) at
	Ruby's top level. That is fine for a program, but a library that a host
	application requires then defines `::Std`, `::Type`, `::Haxe` and `::Ruby`
	in the host process. `-D reflaxe_ruby_namespace_root=MyLib` nests all of it
	below one module, so the output defines exactly one top-level constant.

	How it works: Ruby resolves a constant in the enclosing `module` bodies
	before `Object`. Each generated declaration is wrapped in `module MyLib`,
	so the references that the compiler already emits (`Std.string`,
	`Haxe::Ds::StringMap.new`, `HXRuby.stringify`) find the nested constants
	without a prefix. Only code outside every module needs the full name: the
	`Main.main` call of `run.rb` and the deferred static initializer calls of
	`hx_loader.rb` (`qualify`).

	The runtime files are nested as text (`runtimeFile`). A top-level name of
	a runtime constant (`::HxException`) gets the root. `core.rb` also looks
	Haxe types up by name from `Object` in three places (`Std.isOfType` type
	tokens and `Type.resolveClass`/`resolveEnum`); those lines are rewritten
	to start at the root. Each of the three rewrites names the exact source
	line and stops the build when `runtime/hxruby/core.rb` no longer contains
	it, so a runtime edit cannot silently leave a lookup at the top level.
	The load guard above the first declaration of `core.rb` and
	`hx_exception.rb` stays outside the root modules: it ends the file with a
	top-level `return` when the same text is already loaded, and Ruby rejects
	`return` in a `module` body. Its constant names get the root, so it sees
	only an output with the same root.

	The loader of a rooted output does not add its directory to `$LOAD_PATH`
	(`RubyOutputLayout.runnerPrelude`). Generated files load each other with
	`require_relative`; on the load path, `std.rb` or `report.rb` would answer
	`require "std"` of the host or of another output.
	`npm run test:ruby-namespace-root` runs these paths.

	The default (no define) leaves every statement and runtime file unchanged.
	Rails output is not affected and rejects the define: Rails output defines
	no std constant at the top level, and Zeitwerk owns its constant names.
**/
class RubyNamespaceRoot {
	public static inline final DEFINE = "reflaxe_ruby_namespace_root";

	/** Runtime files that define Haxe-facing constants. `data_define.rb` only extends Ruby's own `Data`. **/
	static final NESTED_RUNTIME_FILES = ["core.rb", "hx_exception.rb", "source_map.rb"];

	/** Constants that the nested files define. The runtime names some of them from the top level (`::HxException`). **/
	static final NESTED_RUNTIME_CONSTANTS = ["HXRuby", "HxException", "HxValueException"];

	static inline final OBJECT_LOOKUP_RENAMED = "    return (Object.const_get(renamed) if Object.const_defined?(renamed, false)) if renamed\n";
	static inline final OBJECT_LOOKUP_TOKEN = "    Object.const_defined?(name, false) && type.equal?(Object.const_get(name, false))\n";
	static inline final OBJECT_LOOKUP_PATH = "    resolve_constant_path(name.to_s.split(\".\").map { |part| haxe_constant_part(part) })\n";

	/** Module names from the outermost; empty when the define is not set. **/
	static var parts:Array<String> = [];

	/** Reads and checks the define; the compiler calls this at the start of each build. **/
	public static function reset(railsMode:Bool):Void {
		parts = [];
		var raw = Context.definedValue(DEFINE);
		if (raw == null) {
			return;
		}
		if (railsMode) {
			Context.fatalError("`-D "
				+ DEFINE
				+
				"` applies to pure Ruby output only. Rails output defines no Haxe std constant at the top level and Rails names its own classes; remove the define.",
				Context.currentPos());
		}
		var value = StringTools.trim(raw);
		var names = value.split("::");
		for (name in names) {
			if (!~/^[A-Z][A-Za-z0-9_]*$/.match(name)) {
				Context.fatalError("Invalid `-D " + DEFINE + "` value \"" + raw + "\". Give a Ruby module name such as MyLib or MyCompany::MyLib.",
					Context.currentPos());
			}
		}
		if (RubyNaming.isReservedConstant(names[0])) {
			Context.fatalError("`-D "
				+ DEFINE
				+ "="
				+ value
				+ "` would reopen Ruby's own `"
				+ names[0]
				+ "`. Choose a module name that Ruby and the hxruby runtime do not define.",
				Context.currentPos());
		}
		parts = names;
	}

	public static inline function active():Bool {
		return parts.length > 0;
	}

	/** Nests one top-level declaration below the root modules. **/
	public static function wrap(statement:RubyStatement):RubyStatement {
		var wrapped = statement;
		var i = parts.length - 1;
		while (i >= 0) {
			wrapped = RubyModuleDecl(parts[i], [wrapped]);
			i -= 1;
		}
		return wrapped;
	}

	/** Full name of a generated constant for code that is outside every module. **/
	public static function qualify(constantPath:String):String {
		return active() ? parts.join("::") + "::" + constantPath : constantPath;
	}

	/**
		Returns the text of runtime file `name` for this build: `content`
		itself without a root, and for a file that defines Haxe-facing
		constants the same Ruby nested below the root. The body is not
		indented again, so heredocs and line numbers stay as in the source.
	**/
	public static function runtimeFile(name:String, content:String):String {
		if (!active() || NESTED_RUNTIME_FILES.indexOf(name) == -1) {
			return content;
		}
		var root = parts.join("::");
		var absolute = "::" + root;
		var body = content;
		for (constant in NESTED_RUNTIME_CONSTANTS) {
			body = StringTools.replace(body, "::" + constant, absolute + "::" + constant);
		}
		if (name == "core.rb") {
			var rootPath = "[" + [for (part in parts) "\"" + part + "\""].join(", ") + "]";
			body = replaceOnce(body, OBJECT_LOOKUP_RENAMED, StringTools.replace(OBJECT_LOOKUP_RENAMED, "Object", absolute));
			body = replaceOnce(body, OBJECT_LOOKUP_TOKEN, StringTools.replace(OBJECT_LOOKUP_TOKEN, "Object", absolute));
			// A name that is not below the root is still looked up from the top
			// level, so `Type.resolveClass("String")` keeps its answer.
			body = replaceOnce(body, OBJECT_LOOKUP_PATH,
				"    parts = name.to_s.split(\".\").map { |part| haxe_constant_part(part) }\n"
				+ "    resolve_constant_path("
				+ rootPath
				+ " + parts) || resolve_constant_path(parts)\n");
		}
		// A magic comment is valid only in the first lines of a file.
		var magic = "# frozen_string_literal: true\n";
		var head = "";
		if (StringTools.startsWith(body, magic)) {
			head = magic;
			body = body.substr(magic.length);
		}
		// The load guard before the first declaration stops the file with a
		// top-level `return`, which Ruby rejects inside a `module` body, so it
		// stays outside the root. It defines no constant.
		var declaration = firstDeclaration(name, body);
		var guard = body.substr(0, declaration);
		body = body.substr(declaration);
		var opening = [for (part in parts) "module " + part].join("; ");
		var closing = [for (_ in parts) "end"].join("; ");
		return head
			+ "# Generated by reflaxe.ruby: -D "
			+ DEFINE
			+ "="
			+ root
			+ " nests the hxruby runtime below "
			+ root
			+ ",\n# so this output defines no other top-level constant. The body is runtime/hxruby/"
			+ name
			+ ".\n"
			+ guard
			+ opening
			+ "\n"
			+ body
			+ (StringTools.endsWith(body, "\n") ? "" : "\n")
			+ closing
			+ "\n";
	}

	/** Offset of the first top-level `module` or `class` line of a runtime file; the build stops without one. **/
	static function firstDeclaration(name:String, body:String):Int {
		var pattern = ~/^(module|class) /m;
		if (!pattern.match(body)) {
			Context.fatalError("`-D "
				+ DEFINE
				+ "` cannot nest runtime/hxruby/"
				+ name
				+ ": it has no top-level `module` or `class` line. Update RubyNamespaceRoot together with the runtime.",
				Context.currentPos());
		}
		return pattern.matchedPos().pos;
	}

	static function replaceOnce(content:String, from:String, to:String):String {
		var at = content.indexOf(from);
		if (at == -1 || content.indexOf(from, at + from.length) != -1) {
			Context.fatalError("`-D "
				+ DEFINE
				+ "` cannot nest runtime/hxruby/core.rb: expected exactly one line `"
				+ StringTools.trim(from)
				+ "`. Update RubyNamespaceRoot together with the runtime.",
				Context.currentPos());
		}
		return content.substr(0, at) + to + content.substr(at + from.length);
	}
}
#end
