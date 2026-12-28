package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import reflaxe.ruby.naming.RubyNativePath;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyASTChildren;
import reflaxe.ruby.naming.RubyMemberNames;

/** How `RubyCompiler` names types in Ruby. **/
typedef RubyConstantNames = {
	/** The full Ruby constant path of a class and of an enum that this build writes. **/
	final ofClass:ClassType->String;

	final ofEnum:EnumType->String;

	/** The path of the empty module that an abstract gets, or null when the build does not write it. **/
	final ofShell:AbstractType->Null<String>;

	/** True for a class that is written in the compact form `class Admin::Post`, so its modules are not open around the code. **/
	final isCompact:ClassType->Bool;
}

/**
	Finds the constant paths that Ruby would resolve to the wrong type, and
	writes those with a leading `::`.

	The compiler always emits a full path from the top level (`Std`,
	`Haxe::Ds::List`), but Ruby looks for the first name in the open modules
	first, then in the class and its superclasses. A Haxe package with its own
	`Std` therefore hides the root `Std`: in `module Foo`, the `Std.int(x)` of
	Haxe `std.Std.int(x)` called `Foo::Std`, which has no `int`
	(haxe_ruby-jlqg.40). A package part named `haxe` or `sys`, a repeated part
	(`app.app`), and a private type of the module of the class hide names in the
	same way.

	A path changes only when its first name is hidden for the class that is
	being compiled, so all other output keeps the plain form. `enter` sets that
	class. Code that is printed for a raw Ruby node goes through `path` in the
	printer; the rest of the class declaration goes through `qualify`.

	Not covered: a constant that only Ruby code defines, such as one of an
	extern superclass, and the module of an abstract that a build with pruned
	type shells, or Rails output, writes only because the code names it.
**/
class RubyConstantScope {
	static var types:Array<ModuleType> = [];
	static var names:Null<RubyConstantNames> = null;

	/** For each module or class path, the names of the constants that this build defines in it. Built on first use. **/
	static var members:Null<Map<String, Map<String, Bool>>> = null;

	/** The first name of each path that generated code can use, and what makes it absolute: `::`, or the namespace root. **/
	static var roots:Map<String, String> = [];

	/** Hidden names and their prefixes for code in the body of the current class; null when nothing is hidden. **/
	static var inBody:Null<Map<String, String>> = null;

	/** The same for the `class` line, where the class itself is not open yet. **/
	static var inHeader:Null<Map<String, String>> = null;

	public static function reset(moduleTypes:Array<ModuleType>, constantNames:RubyConstantNames):Void {
		types = moduleTypes;
		names = constantNames;
		members = null;
		roots = [];
		leave();
	}

	/** No class is open: every path is printed as it is. **/
	public static function leave():Void {
		inBody = inHeader = null;
	}

	/** Starts the code of `type`. A template, a migration, and a route file have no Ruby class around their code. **/
	public static function enter(type:ClassType):Void {
		leave();
		if (names == null || type.meta.has(":railsTemplate") || type.meta.has(":railsMigration") || type.meta.has(":railsRoutes")) {
			return;
		}
		if (members == null) {
			index();
		}
		var own = names.ofClass(type);
		if (!names.isCompact(type)) {
			var end = own.indexOf("::");
			while (end != -1) {
				inHeader = hiddenBy(own.substr(0, end), inHeader);
				end = own.indexOf("::", end + 2);
			}
		}
		inBody = inHeader == null ? null : inHeader.copy();
		var current:Null<ClassType> = type;
		while (current != null && !current.isExtern) {
			inBody = hiddenBy(names.ofClass(current), inBody);
			for (implemented in current.interfaces) {
				inBody = hiddenBy(names.ofClass(RubyTypeSnapshots.classOf(implemented.t)), inBody);
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
	}

	/** `path`, or its absolute form when the current class body hides its first name. **/
	public static inline function path(path:String):String {
		return inBody == null ? path : absolute(path, inBody);
	}

	/**
		`declaration`, the class that `enter` named, with each hidden path in its
		absolute form. The body stays the same array: `RubyStaticInitOrder` adds
		the requires of nested files to it when the build ends.
	**/
	public static function qualify(declaration:RubyStatement):RubyStatement {
		if (inBody == null) {
			return declaration;
		}
		return switch (declaration) {
			case RubyClassDeclWithSuper(name, superclass, body):
				mapBody(body);
				RubyClassDeclWithSuper(name, inHeader == null ? superclass : absolute(superclass, inHeader), body);
			case RubyClassDecl(_, body) | RubyModuleDecl(_, body):
				mapBody(body);
				declaration;
			case _: mapStatement(declaration);
		}
	}

	static function mapBody(body:Array<RubyStatement>):Void {
		for (index => statement in body) {
			body[index] = mapStatement(statement);
		}
	}

	static function absolute(path:String, hidden:Map<String, String>):String {
		var end = path.indexOf("::");
		var prefix = hidden.get(end == -1 ? path : path.substr(0, end));
		return prefix == null ? path : prefix + path;
	}

	static function mapStatement(statement:RubyStatement):RubyStatement {
		return switch (statement) {
			case RubyModuleMixinDecl(kind, module): RubyModuleMixinDecl(kind, path(module));
			// A bare constant on the left declares a name in this module.
			// Only the initializer looks up names in enclosing scopes.
			case RubyAssign(target = RubyConstantPath(name), value) if (name.indexOf("::") == -1):
				RubyAssign(target, mapExpr(value));
			case _: RubyASTChildren.mapStatementImmediate(statement, mapExpr, (child, _) -> mapStatement(child));
		}
	}

	static function mapExpr(expr:RubyExpr):RubyExpr {
		return switch (RubyASTChildren.mapExprImmediate(expr, mapExpr, (statement, _) -> mapStatement(statement))) {
			case RubyConstantPath(value): RubyConstantPath(path(value));
			case RubyBeginRescue(body, rescues):
				RubyBeginRescue(body, [
					for (clause in rescues)
						{exceptionClasses: clause.exceptionClasses.map(name -> path(name)), binding: clause.binding, body: clause.body}
				]);
			case mapped: mapped;
		}
	}

	/** Adds to `hidden` the root names that `owner` has as its own constants. **/
	static function hiddenBy(owner:String, hidden:Null<Map<String, String>>):Null<Map<String, String>> {
		var own = members.get(owner);
		if (own != null) {
			for (name in own.keys()) {
				var prefix = roots.get(name);
				if (prefix != null) {
					hidden = hidden ?? [];
					hidden.set(name, prefix);
				}
			}
		}
		return hidden;
	}

	static function index():Void {
		members = [];
		for (type in types) {
			switch (type) {
				case TClassDecl(RubyTypeSnapshots.classOf(_) => found):
					indexType(found, () -> names.ofClass(found));
				case TEnumDecl(RubyTypeSnapshots.enumOf(_) => found):
					indexType(found, () -> names.ofEnum(found));
				case TAbstract(_.get() => found) if (names.ofShell(found) != null):
					add(names.ofShell(found));
				case _:
			}
		}
	}

	/** Erased native types refer to Ruby roots but do not define members in the current module. **/
	static function indexType(type:BaseType, path:() -> String):Void {
		if (RubyErasedTypeUses.isCompileTimeOnly(type))
			return;
		if (!RubyNativePath.namesDefinition(type)) {
			addExtern(RubyMemberNames.nativeNameOf(type.meta) ?? path());
		} else if (!type.meta.has(":railsTemplate") && !type.meta.has(":railsRoutes") && !type.meta.has(":railsMigration")) {
			add(path());
		}
	}

	static function addExtern(path:String):Void {
		var first = path.split("::")[0];
		if (first != "" && first != "self" && !roots.exists(first)) {
			roots.set(first, "::");
		}
	}

	static function add(path:String):Void {
		var parts = path.split("::");
		if (parts[0] == "" || parts[0] == "self") {
			return;
		}
		roots.set(parts[0], "::" + RubyNamespaceRoot.qualify(""));
		var owner = parts[0];
		for (part in parts.slice(1)) {
			var own = members.get(owner);
			if (own == null) {
				members.set(owner, own = []);
			}
			own.set(part, true);
			owner += "::" + part;
		}
	}
}
#else

/** Outside a compiler build, such as in the tests of the AST printer, there are no typed classes and nothing is hidden. **/
class RubyConstantScope {
	public static inline function path(path:String):String {
		return path;
	}
}
#end
