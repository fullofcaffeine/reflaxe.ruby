package reflaxe.ruby.ast;

import reflaxe.ruby.ast.RubyPrintedLines.RubySourcePosition;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeUse;

/** Closed structural Ruby syntax between typed Haxe lowering and printing. **/
typedef RubyFile = {
	var modulePath:Array<String>;
	var statements:Array<RubyStatement>;
}

enum RubyStatement {
	RubyNoop;
	RubyComment(text:String);
	RubyRawStatement(code:String);
	RubyStatementSequence(body:Array<RubyStatement>);

	/**
		A statement of an executable body with its Haxe position. It prints as
		`statement` alone; the position goes to the source map (`RubyPrintedLines`).
		As the first statement of a method, `RubyLocated(position, RubyNoop)` is the
		position of the `def` line. The compiler makes this node only while it
		writes a map, so no lowering may need it.
	**/
	RubyLocated(position:RubySourcePosition, statement:RubyStatement);

	RubyModuleDecl(name:String, body:Array<RubyStatement>);
	RubyClassDecl(name:String, body:Array<RubyStatement>);
	RubyClassDeclWithSuper(name:String, superclass:String, body:Array<RubyStatement>);

	/**
		The singleton class of the enclosing class, printed as `class << self`
		and `end`. Its declaration body holds class-level members, such as the
		accessor of a static variable.
	**/
	RubySingletonClassDecl(body:Array<RubyStatement>);

	RubyMethodDecl(name:String, args:Array<RubyMethodParameter>, body:Array<RubyStatement>);

	/**
		A method of the enclosing class or module object, printed as
		`def self.name(args)`. `name` is the plain method name: the `self.`
		receiver is syntax, so the printer writes it and the validator rejects
		a dotted name.
	**/
	RubySingletonMethodDecl(name:String, args:Array<RubyMethodParameter>, body:Array<RubyStatement>);

	/**
		An attribute macro, printed as `attr_accessor :name`, `attr_reader :name`,
		or `attr_writer :name`, with a `protected ` prefix for protected methods.
	**/
	RubyAttributeDecl(kind:RubyAttributeKind, name:String, visibility:RubyMemberVisibility);

	/** Sets the visibility of a method defined above it, printed as `protected :name`. **/
	RubyVisibilityDecl(visibility:RubyMemberVisibility, name:String);

	/**
		Mixes a module into the enclosing class or module, printed as
		`include Comparable`, `prepend Audited`, or `extend ActiveSupport::Concern`.
		`module` is the Ruby module expression the compiler resolved.
	**/
	RubyModuleMixinDecl(kind:RubyMixinKind, module:String);

	/**
		Loads a library or a file, printed as `require "json"` or
		`require_relative "../haxe/ds/string_map"`. The printer quotes `path`.
	**/
	RubyRequireDecl(kind:RubyRequireKind, path:String);

	/**
		A call in a class or module body whose block declares members, printed as
		`class_methods do`, the body, and `end`. `method` is the plain name of the
		called method: the block has no parameters and the call no arguments.

		The block body has the declaration role, so the methods in it are checked
		like the members of a class body. A `@:rubyConcern` writes its static
		methods in `class_methods do`, which `ActiveSupport::Concern` evaluates
		as the body of the `ClassMethods` module.
	**/
	RubyDeclarationBlock(method:String, body:Array<RubyStatement>);

	/**
		Defines a method on the singleton class of `self` while the program runs,
		printed as `define_singleton_method(:name) do |args|`, the body, and `end`.

		The block is the body of a method, so its parameters are method
		parameters (`*args`), which a `RubyBlock` cannot express, and it prints in
		`do ... end` form even when the body is one line. It is an executable
		statement, not a declaration: it runs each time the enclosing code runs.
	**/
	RubyDefineSingletonMethod(name:String, args:Array<RubyMethodParameter>, body:Array<RubyStatement>);

	RubyExprStatement(expr:RubyExpr);
	RubyAssign(target:RubyExpr, value:RubyExpr);

	/**
		Gives a local its default when it holds `nil`, printed as
		`name = value if name.nil?`.

		Haxe applies an argument default to a received `null`; a Ruby default
		parameter applies only to an omitted argument. `nil?` rather than `||=`
		keeps an explicit `false`.
	**/
	RubyAssignIfNil(name:String, value:RubyExpr);

	RubyReturn(?value:RubyExpr);

	/** Returns `value` when `cond` holds, printed as `return value if cond`. Ruby evaluates `cond` first. **/
	RubyReturnIf(value:RubyExpr, cond:RubyExpr);

	RubyIfStmt(cond:RubyExpr, thenBody:Array<RubyStatement>, ?elseBody:Array<RubyStatement>);
	RubyWhileStmt(cond:RubyExpr, body:Array<RubyStatement>);

	/**
		A post-test loop, printed as `begin ... end while cond`.

		Haxe `do { } while (cond)` runs the body before the first test. Ruby's
		`begin/end while` modifier is the only native loop with that contract in
		which `next` still re-evaluates the condition, as Haxe `continue` requires.
	**/
	RubyDoWhileStmt(cond:RubyExpr, body:Array<RubyStatement>);

	/**
		The loop test of a block-form loop, printed as `break unless cond`.

		A loop whose pass locals are captured by a closure runs as a block
		(see `RubyLoopLowering`). Its test is this guard at the top of the block,
		the form a Ruby author writes for a `loop do` style loop.
	**/
	RubyBreakUnless(cond:RubyExpr);
}

enum RubyExpr {
	RubyNil;
	RubyBool(value:Bool);
	RubyInt(value:String);
	RubyFloat(value:String);
	RubyString(value:String);
	RubySymbol(value:String);

	/**
		A compiler-owned regular expression literal, printed as `/source/`.

		`source` is Ruby regexp source that the compiler writes itself, never
		program data: the validator rejects a line break and a `/` that is not
		escaped. The literal has no interpolation and no options, so Ruby builds
		it once when the file loads.
	**/
	RubyRegexp(source:String);

	RubyLocal(name:String);

	/**
		An instance variable of `self`, printed as `@name`. In a class body,
		`self` is the class, so it is the class-level variable behind the
		accessor of a static variable.
	**/
	RubyInstanceVariable(name:String);

	/**
		A validated Ruby constant such as `Main::Worker` or `::Math::PI`.

		Constants are separate from locals because both are leaf expressions in
		Ruby but obey different naming rules. Keeping the path structural prevents
		compiler-generated owners from becoming unchecked raw Ruby before printing.
	**/
	RubyConstantPath(path:String);

	RubyArray(values:Array<RubyExpr>);
	RubyHash(fields:Array<RubyHashField>);
	RubySymbolHash(fields:Array<RubyHashField>);
	RubyIndex(receiver:RubyExpr, index:RubyExpr);
	RubyMember(receiver:RubyExpr, name:String);

	/** `value&.to_f`: calls the method, or is nil when the value is nil. **/
	RubySafeMember(receiver:RubyExpr, name:String);

	RubyBinary(op:String, left:RubyExpr, right:RubyExpr);
	RubyUnary(op:String, expr:RubyExpr);
	RubyConditional(cond:RubyExpr, thenExpr:RubyExpr, elseExpr:RubyExpr);
	RubyBegin(body:Array<RubyStatement>);
	RubyBeginRescue(body:Array<RubyStatement>, rescues:Array<RubyRescueClause>);
	RubyLambda(args:Array<String>, body:Array<RubyStatement>);
	RubyCallableLambda(args:Array<RubyMethodParameter>, body:Array<RubyStatement>);
	RubyCall(?receiver:RubyExpr, name:String, args:Array<RubyExpr>);
	RubyCallableCall(?receiver:RubyExpr, name:String, args:Array<RubyCallArgument>, ?block:RubyBlock);
	RubyYield(args:Array<RubyExpr>);

	/**
		Ruby `case`. Without a scrutinee each `when` value is a condition of its
		own, as in `case` / `when type == String`.
	**/
	RubyCase(scrutinee:Null<RubyExpr>, branches:Array<RubyCaseBranch>, defaultBody:Null<Array<RubyStatement>>);

	RubyRuntimeCall(use:RubyRuntimeUse, args:Array<RubyExpr>);
	RubyRaise(?exception:RubyExpr);

	/** Native Ruby loop exit. Haxe `break` has no value payload. **/
	RubyBreak;

	/** Native Ruby loop continuation. Haxe `continue` lowers to payload-free `next`. **/
	RubyNext;

	RubyRawExpr(code:String);
}

/**
	Structured Ruby method parameters used by the callable ABI.

	Keeping parameter kinds nominal prevents keyword, rest, and block markers from
	being assembled as ambiguous strings in the compiler. The printer is the only
	owner of their Ruby punctuation.
**/
enum RubyMethodParameter {
	RubyRequiredParameter(name:String);
	RubyOptionalParameter(name:String, defaultValue:RubyExpr);
	RubyRestParameter(name:String);
	RubyRequiredKeywordParameter(name:String);
	RubyOptionalKeywordParameter(name:String, defaultValue:RubyExpr);
	RubyKeywordRestParameter(name:String);
	RubyBlockParameter(name:String);
}

/** The methods that an attribute macro defines. **/
enum RubyAttributeKind {
	RubyAttrAccessor;
	RubyAttrReader;
	RubyAttrWriter;
}

/**
	The Ruby visibility of a member that the compiler declares. Public is the
	default, so an attribute macro prints no prefix for it.
**/
enum RubyMemberVisibility {
	RubyPublicMember;
	RubyProtectedMember;
}

/** How a module joins the ancestors of the enclosing class or module. **/
enum RubyMixinKind {
	RubyIncludeModule;
	RubyPrependModule;
	RubyExtendModule;
}

/** `require` resolves a path through the load path; `require_relative` resolves it from the current file. **/
enum RubyRequireKind {
	RubyRequirePath;
	RubyRequireRelativePath;
}

/** Structured argument kinds for calls whose Ruby ABI is not purely positional. **/
enum RubyCallArgument {
	RubyPositionalArgument(value:RubyExpr);
	RubySplatArgument(value:RubyExpr);
	RubyKeywordArgument(name:String, value:RubyExpr);
	RubyKeywordSplatArgument(value:RubyExpr);
	RubyBlockPassArgument(value:RubyExpr);
}

/**
	A native Ruby block attached to a call.

	This is intentionally distinct from `RubyLambda`: a block participates in a
	method call and has Ruby block control/arity behavior, while a lambda is a
	first-class strict callable value.
**/
typedef RubyBlock = {
	var args:Array<String>;
	var body:Array<RubyStatement>;
}

typedef RubyHashField = {
	var key:String;
	var value:RubyExpr;
}

/** One structural Ruby case arm with one or more when values. **/
typedef RubyCaseBranch = {
	var values:Array<RubyExpr>;
	var body:Array<RubyStatement>;
}

/**
	One native Ruby `rescue` arm.

	Exception classes and the optional binding are syntax decisions. Haxe catch
	type dispatch remains structural inside `body` because Ruby rescues native
	exception carriers while Haxe dispatches over the possibly wrapped value.
**/
typedef RubyRescueClause = {
	var exceptionClasses:Array<String>;
	var binding:Null<String>;
	var body:Array<RubyStatement>;
}
