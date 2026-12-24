package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyRuntimePlan;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/** How one Haxe `==` must compare its operands in Ruby. **/
enum RubyEqualityKind {
	/** Ruby `==` already has the Haxe meaning, or Ruby owns the meaning. **/
	RubyEquals;

	/** Haxe compares by identity and Ruby `==` would compare contents. **/
	Identity;

	/** No static type decides; `HXRuby.dynamic_equal?` looks at the left value. **/
	Runtime;
}

/** What the static type of one operand proves about its Ruby value. **/
private enum OperandClass {
	/** Int, Bool, String, functions, and enums without arguments. **/
	Value;

	/** Float is a value, but Ruby `include?` finds a NaN by identity. **/
	FloatValue;

	/** A Ruby- or Rails-owned object: its own `==` is the contract. **/
	Native;

	/** Array, structure, or Haxe-owned class instance. **/
	Reference;

	/** An enum where at least one constructor has arguments. **/
	EnumWithArguments;

	/** Dynamic, a type parameter, or an unresolved type. **/
	Unknown;
}

/**
	Chooses the Ruby comparison for Haxe `==`, `!=`, and `Array.contains`.

	Haxe compares arrays, structures, class instances, and enum values that carry
	arguments by identity. Ruby `Array#==`, `Hash#==`, and `Data#==` compare
	contents, so a direct `==` silently gives `true` for two separate values.
	The static type decides the Ruby shape where it can: `==` for value types,
	`equal?` for reference types. Only operands without a deciding static type
	go through the runtime helper, so typed code gains no helper call.

	Ruby-owned types keep Ruby `==` in both profiles. An ActiveRecord model
	compares by primary key, and a Haxe program that uses a Rails or extern type
	asked for that Ruby contract. Functions also keep `==`: a Ruby lambda already
	compares by identity, and two `Method` objects for one static function are
	separate objects that Haxe treats as equal.
**/
class RubyEqualityLowering {
	/** Decides the comparison for the two operands of a Haxe `==` or `!=`. **/
	public static function kindOf(lhs:TypedExpr, rhs:TypedExpr):RubyEqualityKind {
		if (isNullConstant(lhs) || isNullConstant(rhs)) {
			return RubyEquals;
		}
		var kind = combine(classify(lhs.t), classify(rhs.t));
		// `value == Dot` is safe as Ruby `==`: a constructor without arguments
		// has no contents, so `Data#==` is true only for the same constructor.
		if (kind == Runtime && (isPlainEnumConstructor(lhs) || isPlainEnumConstructor(rhs))) {
			return RubyEquals;
		}
		return kind;
	}

	/**
		Reports a type whose values have a text in Haxe and none in Ruby: an
		instance of a Haxe-owned class, and an enum value. Ruby prints
		`#<Name:0x...>` for them. `Date` is left out: its Ruby class has `to_s`.
	**/
	public static function hasOnlyHaxeText(type:Type):Bool {
		return switch (TypeTools.followWithAbstracts(type)) {
			case TInst(RubyTypeSnapshots.classOf(_) => classType, _): classifyClass(classType) == Reference && !(classType.pack.length == 0
					&& (classType.name == "Array" || classType.name == "Date"));
			case TEnum(_.get() => enumType, _): classifyEnum(enumType) != Native;
			case _: false;
		}
	}

	/** Reports an anonymous structure type. In a view its value can be a Rails model (docs/railshx-typed-views.md, "Structure-Typed Locals"). **/
	public static function isStructure(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.toString() => "Null", [inner]): isStructure(inner);
			case TAnonymous(_): classify(type) == Reference;
			case _: false;
		}
	}

	/**
		Builds the Ruby expression for a Haxe `==` (`negate` false) or `!=`.

		`onRuntimeHelper` runs only when the helper is emitted, so the compiler
		ships `hxruby/core.rb` only to programs that need it.
	**/
	public static function compare(negate:Bool, lhs:TypedExpr, rhs:TypedExpr, left:RubyExpr, right:RubyExpr, onRuntimeHelper:() -> Void):RubyExpr {
		return compareAs(kindOf(lhs, rhs), negate, left, right, onRuntimeHelper);
	}

	/** `compare` for a comparison that the caller has decided. **/
	public static function compareAs(kind:RubyEqualityKind, negate:Bool, left:RubyExpr, right:RubyExpr, onRuntimeHelper:() -> Void):RubyExpr {
		return switch (kind) {
			case RubyEquals:
				RubyBinary(negate ? "!=" : "==", left, right);
			case Identity:
				var same = RubyCall(left, "equal?", [right]);
				negate ? RubyUnary("!", same) : same;
			case Runtime:
				onRuntimeHelper();
				var same = RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.DynamicEqual), [left, right]);
				negate ? RubyUnary("!", same) : same;
		}
	}

	/**
		Builds the Ruby expression for `array.contains(needle)`.

		`include?` is kept where Ruby `==` is the Haxe comparison. Identity uses
		a native `any?` block when the needle is a plain local, because a block
		evaluates its body once per element and must not repeat a needle that
		has an effect. Every other case asks `HXRuby.array_index_of`, which
		chooses the comparison once from the needle value.
	**/
	public static function contains(array:TypedExpr, needle:TypedExpr, receiver:RubyExpr, value:RubyExpr, onRuntimeHelper:() -> Void):RubyExpr {
		var elementClass = classify(arrayElementType(array.t));
		var needleClass = needleClassOf(needle);
		var kind = combine(elementClass, needleClass);
		// Ruby `include?` tests identity before `==`, so it finds a NaN that Haxe
		// does not find. Floats therefore take the element-by-element helper.
		if (kind == RubyEquals && elementClass != FloatValue && needleClass != FloatValue) {
			return RubyCall(receiver, "include?", [value]);
		}
		if (kind == Identity) {
			switch (value) {
				case RubyLocal(name):
					// A block parameter shadows an outer local of the same name, so
					// pick a name that cannot hide the needle.
					var item = name == "item" ? "element" : "item";
					var body:Array<RubyStatement> = [RubyExprStatement(RubyCall(RubyLocal(item), "equal?", [value]))];
					return RubyCallableCall(receiver, "any?", [], {args: [item], body: body});
				case _:
			}
		}
		onRuntimeHelper();
		var index = RubyRuntimeCall(RubyRuntimePlan.select(RubyRuntimeHelper.ArrayIndexOf), searchArguments(array, needle, [receiver, value, RubyNil]));
		return RubyBinary("!=", index, RubyInt("-1"));
	}

	/**
		Completes the arguments of `HXRuby.array_index_of`, `array_last_index_of`,
		or `array_remove` with the comparison the static types prove.

		`true` selects identity and `false` selects Ruby `==`. Without the
		argument the helper decides from the needle value: that is exact for
		value types and is the only choice for Dynamic and type parameters, so
		those calls keep their short form.
	**/
	public static function searchArguments(array:TypedExpr, needle:TypedExpr, arguments:Array<RubyExpr>):Array<RubyExpr> {
		var elementClass = classify(arrayElementType(array.t));
		var needleClass = needleClassOf(needle);
		return switch (combine(elementClass, needleClass)) {
			case Identity: arguments.concat([RubyBool(true)]);
			case RubyEquals if (elementClass == Native || needleClass == Native): arguments.concat([RubyBool(false)]);
			case _: arguments;
		}
	}

	static function needleClassOf(needle:TypedExpr):OperandClass {
		return isNullConstant(needle) ? Value : classify(needle.t);
	}

	static function combine(left:OperandClass, right:OperandClass):RubyEqualityKind {
		if (isRubyEquals(left) || isRubyEquals(right)) {
			return RubyEquals;
		}
		if (left == Reference || right == Reference) {
			return Identity;
		}
		return Runtime;
	}

	static function isRubyEquals(operand:OperandClass):Bool {
		return operand == Value || operand == FloatValue || operand == Native;
	}

	static function isNullConstant(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TConst(TNull): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): isNullConstant(inner);
			case _: false;
		}
	}

	static function isPlainEnumConstructor(expr:TypedExpr):Bool {
		return switch (expr.expr) {
			case TField(_, FEnum(_, field)):
				switch (TypeTools.follow(field.type)) {
					case TFun(_, _): false;
					case _: true;
				}
			case TParenthesis(inner) | TMeta(_, inner): isPlainEnumConstructor(inner);
			case _: false;
		}
	}

	static function arrayElementType(type:Type):Null<Type> {
		return switch (TypeTools.follow(type)) {
			case TInst(_, [element]): element;
			case TAbstract(_, [element]): element;
			case _: null;
		}
	}

	static function classify(type:Null<Type>):OperandClass {
		if (type == null) {
			return Unknown;
		}
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): classifyClass(RubyTypeSnapshots.classOf(classRef));
			case TAbstract(abstractRef, params): classifyAbstract(abstractRef.get(), params);
			case TEnum(enumRef, _): classifyEnum(enumRef.get());
			case TAnonymous(anonRef):
				switch (anonRef.get().status) {
					// `Box`, `Shape`, and abstract statics are Ruby constants.
					case AClassStatics(_) | AEnumStatics(_) | AAbstractStatics(_): Native;
					case _: Reference;
				}
			case TFun(_, _): Value;
			case TDynamic(_) | TMono(_) | TLazy(_) | TType(_, _): Unknown;
		}
	}

	static function classifyClass(classType:ClassType):OperandClass {
		return switch (classType.kind) {
			case KTypeParameter(_): Unknown;
			case _:
				if (classType.pack.length == 0 && classType.name == "String") {
					Value;
				} else if (classType.pack.length == 0 && classType.name == "Array") {
					Reference;
				} else if (isRubyOwnedClass(classType)) {
					Native;
				} else {
					Reference;
				}
		}
	}

	/**
		Reports whether Ruby or Rails owns the equality of a class.

		Externs, compile-time-only facades, `ruby.*` and `rails.*` std types, and
		Rails artifacts (`@:railsModel` and similar) name Ruby classes whose `==`
		is part of their contract. A Haxe class that extends one inherits it.
	**/
	static function isRubyOwnedClass(classType:ClassType):Bool {
		if (classType.isExtern || isRubyOwnedPack(classType.pack) || hasRubyOwnedMeta(classType.meta)) {
			return true;
		}
		for (implemented in classType.interfaces) {
			if (RubyTypeSnapshots.classOf(implemented.t).isExtern) {
				return true;
			}
		}
		return classType.superClass != null && isRubyOwnedClass(RubyTypeSnapshots.classOf(classType.superClass.t));
	}

	static function isRubyOwnedPack(pack:Array<String>):Bool {
		return pack.length > 0 && (pack[0] == "ruby" || pack[0] == "rails");
	}

	static function hasRubyOwnedMeta(meta:MetaAccess):Bool {
		for (entry in meta.get()) {
			if (entry.name == ":rubyNoEmit" || StringTools.startsWith(entry.name, ":rails")) {
				return true;
			}
		}
		return false;
	}

	static function classifyAbstract(abstractType:AbstractType, params:Array<Type>):OperandClass {
		var name = abstractType.pack.concat([abstractType.name]).join(".");
		return switch (name) {
			case "Int" | "Bool" | "Void": Value;
			case "Float" | "Single": FloatValue;
			case "Null": classify(params[0]);
			case "Class" | "Enum": Native;
			// An enum value of an unknown enum: only its runtime shape decides.
			case "EnumValue": Unknown;
			// Vector keeps Array identity; its Ruby storage is a plain Array.
			case "haxe.ds.Vector": Reference;
			case _:
				if (abstractType.meta.has(":coreType") || isRubyOwnedPack(abstractType.pack) || hasRubyOwnedMeta(abstractType.meta)) {
					Native;
				} else {
					classify(TypeTools.applyTypeParameters(abstractType.type, abstractType.params, params));
				}
		}
	}

	static function classifyEnum(enumType:EnumType):OperandClass {
		if (enumType.isExtern || isRubyOwnedPack(enumType.pack)) {
			return Native;
		}
		for (constructor in enumType.constructs) {
			switch (constructor.type) {
				case TFun(_, _):
					return EnumWithArguments;
				case _:
			}
		}
		return Value;
	}
}
#end
