package reflaxe.ruby.compiler;

import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyRuntimePlan.RubyRuntimeHelper;

/**
	A Haxe storage location after its receiver and index have been lowered.

	`NativePlace` is a Ruby assignment target: a local, `receiver.name`, or
	`receiver[index]`. `ReflectivePlace` is a field of a value whose Ruby class is
	not known at compile time. An anonymous structure is a Ruby Hash, but the same
	static type can also accept a class instance, so both its reads and its writes
	go through the hxruby field helpers and can never be `receiver.name = v`.
	`reader` is the helper that reads it, chosen from the static type of the field
	(RubyReflectiveFieldSemantics.reader).
	`HashPlace` is a field of a structure that only an object literal can make
	(RubyStructureFieldAccess decides): the String key of a Ruby Hash, read with
	`receiver["key"]` and written with `receiver["key"] = v`.
	`SendPlace` is an instance variable whose Ruby accessor is protected, reached
	where Ruby would refuse `receiver.name` (see RubyPrivateFields): it is read
	with `receiver.__send__(:name)` and written with
	`receiver.__send__(:name=, value)`, which bypass Ruby visibility.
**/
enum RubyPlace {
	NativePlace(target:RubyExpr);
	ReflectivePlace(receiver:RubyExpr, field:String, reader:RubyRuntimeHelper);
	SendPlace(receiver:RubyExpr, rubyName:String);
	HashPlace(receiver:RubyExpr, key:String);
}

/** Builds a compiler-selected hxruby call and records its runtime use. **/
typedef RubyPlaceRuntime = (helper:RubyRuntimeHelper, args:Array<RubyExpr>) -> RubyExpr;

/**
	Owns reads, writes, and in-place updates of a lowered storage location.

	`RubyCompiler` classifies the typed Haxe target and lowers its children. This
	service then guarantees two contracts that plain target printing cannot:

	- a write to a reflective place reaches the stored value, and raises when
	  the receiver is null (`set_field`; the reflection setter alone ignores null),
	  and
	- `++`/`--` evaluate the receiver and index of their target one time, and a
	  postfix form yields the value from before the update.

	A receiver or index that is not safe to evaluate again is bound to a compiler
	local first. Locals, constants, literals, and plain field or element reads of
	those are safe, so `count += 1`-style targets keep their direct Ruby form.
**/
class RubyPlaceLowering {
	/** The helpers that a reflective place can be read with. **/
	static final READERS = [
		RubyRuntimeHelper.ReflectField,
		RubyRuntimeHelper.ValueField,
		RubyRuntimeHelper.AttributeField,
		RubyRuntimeHelper.FunctionField
	];

	/** Reads the current value of a place. **/
	public static function read(place:RubyPlace, runtime:RubyPlaceRuntime):RubyExpr {
		return switch (place) {
			case NativePlace(target): target;
			case ReflectivePlace(receiver, field, reader): runtime(reader, [receiver, RubyString(field)]);
			case SendPlace(receiver, rubyName): RubyCall(receiver, "__send__", [RubySymbol(rubyName)]);
			case HashPlace(receiver, key): RubyIndex(receiver, RubyString(key));
		}
	}

	/**
		The function that a call without a static function type calls with `count`
		arguments, from the lowered callee.

		A called field is looked up as a member, whatever its declared type is, so
		`user.name()` on an untyped field of a Ruby object calls its `name` method.
		The value readers would call the method first and then call its result.
	**/
	public static function calledValue(callee:RubyExpr, count:Int, runtime:RubyPlaceRuntime):RubyExpr {
		var arguments = RubyInt(Std.string(count));
		return switch (callee) {
			case RubyRuntimeCall(use, args) if (READERS.contains(use.helper)): runtime(RubyRuntimeHelper.CalledField, args.concat([arguments]));
			case _: runtime(RubyRuntimeHelper.Callable, [callee, arguments]);
		}
	}

	/**
		The read half of `place += value` or `place++`, from the lowered read.

		The operation needs the value of the field, so an untyped field of a Ruby
		object is read as a typed one is: `d.count += 1` on a Struct adds to its
		count. A plain read of `d.count` gives the method and does not run it.
		The readers agree on every value that Haxe code can make.
	**/
	public static function currentValue(read:RubyExpr, runtime:RubyPlaceRuntime):RubyExpr {
		return switch (read) {
			case RubyRuntimeCall(use, args) if (READERS.contains(use.helper)): runtime(RubyRuntimeHelper.ValueField, args);
			case _: read;
		}
	}

	/**
		The value of an untyped member, from its lowered read, where the code needs
		the value (RubyValueReads gives the helper, or null for a plain read). Only
		a member that Ruby declares as data gives one: a comparison must not run
		`destroy`.
	**/
	public static function neededValue(read:RubyExpr, reader:Null<RubyRuntimeHelper>, runtime:RubyPlaceRuntime):RubyExpr {
		return switch (read) {
			case RubyRuntimeCall(use, args) if (reader != null && use.helper == RubyRuntimeHelper.ReflectField): runtime(reader, args);
			case _: read;
		}
	}

	/** Stores a value in statement position. **/
	public static function assign(place:RubyPlace, value:RubyExpr, runtime:RubyPlaceRuntime):RubyStatement {
		return switch (place) {
			case NativePlace(target): RubyAssign(target, value);
			case HashPlace(receiver, key): RubyAssign(RubyIndex(receiver, RubyString(key)), value);
			case ReflectivePlace(_, _, _) | SendPlace(_, _): RubyExprStatement(assignedValue(place, value, runtime));
		}
	}

	/** Stores a value and yields the stored value. **/
	public static function assignedValue(place:RubyPlace, value:RubyExpr, runtime:RubyPlaceRuntime):RubyExpr {
		return switch (place) {
			case NativePlace(target): RubyNumericLowering.assignedResult(target, value);
			case ReflectivePlace(receiver, field, _): runtime(RubyRuntimeHelper.SetField, [receiver, RubyString(field), value]);
			// The writer of `attr_accessor` returns the stored value.
			case SendPlace(receiver, rubyName): RubyCall(receiver, "__send__", [RubySymbol(rubyName + "="), value]);
			// A Ruby index assignment yields the assigned value and evaluates the receiver once.
			case HashPlace(receiver, key): RubyBinary("=", RubyIndex(receiver, RubyString(key)), value);
		}
	}

	/**
		Lowers `place++`/`place--` in statement position.

		`delta` is 1 or -1. `normalize` applies the caller's result contract for
		the target type, such as the fixed-width integer range.
	**/
	public static function stepStatement(place:RubyPlace, delta:Int, normalize:RubyExpr->RubyExpr, allocate:String->String,
			runtime:RubyPlaceRuntime):RubyStatement {
		var prelude:Array<RubyStatement> = [];
		var stable = stabilize(place, prelude, allocate);
		var write = assign(stable, stepped(currentValue(read(stable, runtime), runtime), delta, normalize), runtime);
		if (prelude.length == 0) {
			return write;
		}
		prelude.push(write);
		return RubyStatementSequence(prelude);
	}

	/**
		Lowers `++place`, `place++`, and the `--` forms in value position.

		Returns null for a native place that needs no binding. The caller keeps
		its direct one-line form for that case, which this structural service
		cannot print without an assignment expression node.
	**/
	public static function stepValue(place:RubyPlace, delta:Int, normalize:RubyExpr->RubyExpr, postFix:Bool, allocate:String->String,
			runtime:RubyPlaceRuntime):Null<RubyExpr> {
		var body:Array<RubyStatement> = [];
		var stable = stabilize(place, body, allocate);
		var isNative = switch (stable) {
			case NativePlace(_): true;
			case ReflectivePlace(_, _, _) | SendPlace(_, _) | HashPlace(_, _): false;
		}
		if (isNative && body.length == 0) {
			return null;
		}
		if (!postFix) {
			// A Ruby assignment, the hxruby setter, and a `__send__` writer all
			// yield the stored value, so the write is also the value of the block.
			body.push(assign(stable, stepped(currentValue(read(stable, runtime), runtime), delta, normalize), runtime));
			return switch (body) {
				case [RubyExprStatement(stored)]: stored;
				case [RubyAssign(target, value)]: RubyBinary("=", target, value);
				case _: RubyBegin(body);
			}
		}
		var previous = RubyLocal(allocate("step_previous"));
		body.push(RubyAssign(previous, currentValue(read(stable, runtime), runtime)));
		body.push(assign(stable, stepped(previous, delta, normalize), runtime));
		body.push(RubyExprStatement(previous));
		return RubyBegin(body);
	}

	/**
		Builds the body of a block whose value is a trailing `place++`/`place--`.

		Haxe builds such a block when it binds the receiver of `call().field++`.
		The statement form of the step would yield the stored value, so the caller
		lowers the step in value position and passes it as `last`. A step that is
		itself a block is spliced in, which avoids a nested `begin`.
	**/
	public static function blockValue(leading:Array<RubyStatement>, last:RubyExpr):Array<RubyStatement> {
		var body = [for (statement in leading) if (statement != RubyNoop) statement];
		switch (last) {
			case RubyBegin(inner):
				for (statement in inner) {
					body.push(statement);
				}
			case _:
				body.push(RubyExprStatement(last));
		}
		return body;
	}

	static function stepped(current:RubyExpr, delta:Int, normalize:RubyExpr->RubyExpr):RubyExpr {
		return normalize(RubyBinary(delta > 0 ? "+" : "-", current, RubyInt("1")));
	}

	/**
		Rebuilds a place so that every part can be printed more than once.

		The receiver is bound before the index, which keeps Haxe's left-to-right
		evaluation order.
	**/
	static function stabilize(place:RubyPlace, prelude:Array<RubyStatement>, allocate:String->String):RubyPlace {
		function bind(part:RubyExpr, base:String):RubyExpr {
			if (isRepeatable(part)) {
				return part;
			}
			var local = RubyLocal(allocate(base));
			prelude.push(RubyAssign(local, part));
			return local;
		}
		return switch (place) {
			case NativePlace(RubyIndex(receiver, index)):
				var boundReceiver = bind(receiver, "step_receiver");
				NativePlace(RubyIndex(boundReceiver, bind(index, "step_index")));
			case NativePlace(RubyMember(receiver, name)):
				NativePlace(RubyMember(bind(receiver, "step_receiver"), name));
			case NativePlace(_):
				place;
			case ReflectivePlace(receiver, field, reader):
				ReflectivePlace(bind(receiver, "step_receiver"), field, reader);
			case SendPlace(receiver, rubyName):
				SendPlace(bind(receiver, "step_receiver"), rubyName);
			case HashPlace(receiver, key):
				HashPlace(bind(receiver, "step_receiver"), key);
		}
	}

	/**
		Reports whether evaluating an expression again has no visible effect.

		Unknown shapes answer false, so a new expression kind is bound to a local
		until it is proven safe here.
	**/
	static function isRepeatable(expr:RubyExpr):Bool {
		return switch (expr) {
			case RubyNil | RubyBool(_) | RubyInt(_) | RubyFloat(_) | RubyString(_) | RubySymbol(_) | RubyRegexp(_) | RubyLocal(_) | RubyConstantPath(_):
				true;
			case RubyMember(receiver, _):
				isRepeatable(receiver);
			case RubyIndex(receiver, index): isRepeatable(receiver) && isRepeatable(index);
			case RubyRuntimeCall(use, [receiver, RubyString(_)]) if (READERS.contains(use.helper)):
				isRepeatable(receiver);
			case _:
				false;
		}
	}
}
