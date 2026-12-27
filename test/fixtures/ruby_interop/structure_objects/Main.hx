// Runtime fixture for `scripts/ci/ruby-interop-smoke.js`.
//
// Locks what ordinary Haxe code reads when a Ruby object stands for a
// structure (haxe_ruby-jlqg.95). A variable of a Ruby object is a method in
// Ruby, so a lookup by name alone finds a `Method`. The static type of the
// structure field decides what the read gives: a field that is no function
// gives the value, a field that can be anything gives the value only for a
// member that Ruby itself declares as data (a writer, or a Data member), and a
// function field or `Reflect.field` gives the method and never runs it.
//
// The `member names` part locks the Ruby name of a camel-case field
// (haxe_ruby-jlqg.96): `userId` is the member `user_id` of a Ruby object, as it
// is for a typed extern, unless the object has a member named `userId`.
//
// The `untyped writes` part locks a compound write through Dynamic
// (haxe_ruby-jlqg.99): the read half gives the value, as a structure type does,
// and a plain read still gives the method and does not run it.
//
// The `nested` part locks a member that untyped code reaches into
// (haxe_ruby-jlqg.101): `d.inner.name = x`, `d.inner.greet()`, and `d.items[0]`
// use the value of `inner` and `items` when Ruby declares them as data. A write
// into any other Ruby method is an error, and the method does not run.
//
// The `value` part locks each place where the code needs the value of an untyped
// member (haxe_ruby-jlqg.103): an operator, a comparison, a condition, a known
// type, or text. The `kept` part locks the places that keep the member itself,
// and the last word of each line names the Ruby methods that ran: none.
//
// The `callbacks` part locks a call of a member that holds a function
// (haxe_ruby-jlqg.97, haxe_ruby-jlqg.105): the arguments go to the function and
// not to its Ruby accessor. It also locks the number of arguments: a Haxe
// function and a lambda get null for a missing one, and a method that Ruby code
// defines raises, as in Ruby.

/** One Ruby object behind a structure type, as a parameter of ordinary code. **/
typedef User = {
	var name:String;
	var count:Int;
	var inner:{name:String};
}

typedef Written = {
	var name:String;
	var count:Int;
	var unset:String;
}

typedef Loose = {
	var name:Dynamic;
}

typedef Generic<T> = {
	var name:T;
}

/** Members that Ruby computes. **/
typedef Computed = {
	var label:String;
	var cached:String;
	@:optional var unset:Null<String>;
}

typedef Broken = {
	var broken:String;
}

/** Actions named without a function type, and with one. **/
typedef Action = {
	function destroy():String;
	var save:Void->String;
}

typedef LooseAction = {
	var destroy:Dynamic;
}

/** Haxe names for members that Ruby spells in snake case. **/
typedef Account = {
	var userId:Int;
	var homeAddress:{zipCode:String};
}

typedef LooseAccount = {
	var userId:Dynamic;
}

typedef LooseDelete = {
	var deleteAll:Dynamic;
}

typedef AccountActions = {
	var displayName:Void->String;
	function deleteAll():String;
	function greetWith(word:String):String;
}

typedef Unmatched = {
	var noSuchMember:Null<Int>;
}

/** The typed extern is the rule that a structure must agree with. **/
@:native("NativeObjects::PlainAccount")
extern class PlainAccount {
	public var userId:Int;
	public var homeAddress:{zipCode:String};
	public var runs(default, null):Int;
}

/** The extern gives the class of the value, and each function still sees a structure. **/
@:native("NativeObjects::PlainUser")
extern class PlainUser {
	public var name:String;
	public var count:Int;
	public var inner:{name:String};
	public var runs(default, null):Int;
	public function destroy():String;
}

@:rubyRequireRelative("./support/native_objects")
@:native("NativeObjects")
extern class NativeObjects {
	@:native("struct_user") public static function structUser():Dynamic;
	@:native("open_user") public static function openUser():Dynamic;
	@:native("data_user") public static function dataUser():Dynamic;
	@:native("plain_user") public static function plainUser():PlainUser;
	@:native("symbol_hash") public static function symbolHash():Dynamic;
	@:native("struct_account") public static function structAccount():Dynamic;
	@:native("open_account") public static function openAccount():Dynamic;
	@:native("data_account") public static function dataAccount():Dynamic;
	@:native("plain_account") public static function plainAccount():PlainAccount;
	@:native("exact_account") public static function exactAccount():Dynamic;
	@:native("tree") public static function tree():Dynamic;
	@:native("tree_state") public static function treeState(tree:Dynamic):String;
	@:native("entry") public static function entry():Dynamic;
	@:native("entry_log") public static function entryLog(entry:Dynamic):String;
	@:native("callbacks") public static function callbacks():Dynamic;
	@:native("data_callbacks") public static function dataCallbacks():Dynamic;
	@:native("callback_log") public static function callbackLog(callbacks:Dynamic):String;
	@:native("members") public static function members(account:Dynamic):String;
}

/** Functions that Ruby code keeps in a Struct. **/
typedef Callbacks = {
	var onChange:(value:Int, extra:Null<Int>) -> String;
	var onDone:Void->String;
	var title:Void->String;
	var greet:(word:String) -> String;
	var reset:Void->Void;
}

/** The accessor itself: its result is the function. **/
typedef CallbackReader = {
	var onChange:Void->Dynamic;
}

typedef Changed = {
	var onChange:Int->Int;
}

/** Known argument types that are reached through constructors. **/
class Holder {
	public final text:String;

	public function new(count:Int, member:Dynamic) {
		text = Main.show(count) + "," + Main.show(member);
	}
}

class NamedHolder extends Holder {
	public function new(entry:Dynamic) {
		super(entry.count, entry.destroy);
	}
}

class PlainHolder extends Holder {}

class Main {
	static var initial:Int = NativeObjects.entry().count;

	/** A method value would print as a function here, not as its Ruby address. **/
	public static function show(value:Dynamic):String {
		return Reflect.isFunction(value) ? "<function>" : Std.string(value);
	}

	static function reads(user:User):String {
		var inClosure = [1].map(_ -> user.name);
		return [show(user.name), show(user.count), show(user.inner.name), show(inClosure[0])].join(" ");
	}

	static function writes(user:User):String {
		user.name = "written";
		user.name += "!";
		user.count += 4;
		var before = user.count++;
		return [show(user.name), show(before), show(user.count)].join(" ");
	}

	static function loose(user:Loose):String {
		return show(user.name);
	}

	static function generic<T>(user:Generic<T>):T {
		return user.name;
	}

	static function computed(user:Computed):String {
		return [show(user.label), show(user.cached), show(user.cached), show(user.unset)].join(", ");
	}

	static function describe(label:String, user:Dynamic, writable:Bool):Void {
		Sys.println(label + " reads: " + reads(user));
		Sys.println(label + " open types: " + loose(user) + " " + show(generic((user : Generic<String>))));
		Sys.println(label + " reflection: " + show(Reflect.field(user, "name")) + " " + show(Reflect.getProperty(user, "name")) + " "
			+ Reflect.hasField(user, "name") + " " + Reflect.hasField(user, "nothing"));
		if (writable) {
			Sys.println(label + " writes: " + writes(user));
		}
	}

	static function accountReads(account:Account, loose:LooseAccount):String {
		return [show(account.userId), show(account.homeAddress.zipCode), show(loose.userId)].join(" ");
	}

	/** Each write is a different operation, and Ruby then shows its own members. A reflective write uses the exact Ruby `name`. **/
	static function accountWrites(account:Account, name = "user_id"):String {
		account.userId = 10;
		account.userId += 5;
		var before = account.userId++;
		--account.userId;
		account.homeAddress.zipCode += "-1";
		(account : Dynamic).userId = account.userId + 100;
		Reflect.setField(account, name, account.userId + 1000);
		Reflect.setProperty(account, name, account.userId + 10000);
		return before + " " + NativeObjects.members(account);
	}

	static function accountReflection(account:Dynamic):String {
		return [
			show(Reflect.field(account, "userId")),
			show(Reflect.getProperty(account, "userId")),
			show(account.userId),
			show(Reflect.hasField(account, "userId")),
			show(Reflect.hasField(account, "user_id")),
			show(Reflect.hasField(account, "noSuchMember"))
		].join(" ");
	}

	/** Haxe types `+= "!"` and `??=` as a plain assignment that reads the field again. **/
	static function untypedWrites(user:Dynamic):String {
		user.count += 4;
		var before = user.count++;
		var after = --user.count;
		user.count *= 2;
		user.name += "!";
		user.name ??= "not used";
		user.unset ??= "filled";
		var written:Written = user;
		return [
			show(before),
			show(after),
			show(written.count),
			show(written.name),
			show(written.unset)
		].join(" ");
	}

	/** An untyped field of a structure type. **/
	static function looseWrites(user:Loose):String {
		user.name += "!";
		user.name ??= "not used";
		return show(user.name);
	}

	static function untypedWriteCases():Void {
		Sys.println("untyped struct writes: " + untypedWrites(NativeObjects.structUser()));
		Sys.println("untyped open writes: " + untypedWrites(NativeObjects.openUser()));
		var plain = NativeObjects.plainUser();
		Sys.println("untyped plain writes: " + untypedWrites(plain) + " runs=" + plain.runs);
		Sys.println("untyped data writes: " + (try untypedWrites(NativeObjects.dataUser()) catch (error:haxe.Exception) "raised"));
		Sys.println("loose writes: " + looseWrites(NativeObjects.structUser()) + " " + looseWrites(cast NativeObjects.plainUser()));

		var account = NativeObjects.plainAccount();
		var untypedAccount:Dynamic = account;
		untypedAccount.userId += 5;
		untypedAccount.userId++;
		Sys.println("untyped member name: " + account.userId + " " + NativeObjects.members(account));

		// The author wrote this read, so it is a plain read of a method.
		var kept:Dynamic = NativeObjects.plainUser();
		kept.destroy = kept.destroy;
		var read:Dynamic = kept.label;
		Sys.println("untyped plain read: " + show(kept.destroy) + " " + show(read) + " runs=" + (cast kept : PlainUser).runs);
	}

	/** Runs one operation on a new tree, then shows what Ruby holds. **/
	static function nested(label:String, operation:(tree:Dynamic) -> Dynamic):Void {
		var tree = NativeObjects.tree();
		// The text of Ruby's own errors depends on the Ruby version.
		var result = try show(operation(tree)) catch (error:haxe.Exception) "raised"
			+ (StringTools.startsWith(error.message, "Cannot set field") ? " " + error.message : "");
		Sys.println("nested " + label + ": " + result + " | " + NativeObjects.treeState(tree));
	}

	static function nestedWrites():Void {
		nested("write", (tree:Dynamic) -> tree.inner.name = "new");
		nested("member name", (tree:Dynamic) -> tree.inner.userId = 2);
		nested("three levels", (tree:Dynamic) -> tree.inner.inner.name = "new");
		nested("append", (tree:Dynamic) -> tree.inner.name += "!");
		nested("add", (tree:Dynamic) -> tree.inner.count += 4);
		nested("step", (tree:Dynamic) -> tree.inner.count++);
		nested("default", (tree:Dynamic) -> tree.inner.name ??= "not used");
		nested("cast", (tree:Dynamic) -> (cast tree.inner : {name: String}).name = "new");
		nested("statements", (tree:Dynamic) -> {
			tree.inner.name = "new";
			tree.inner.name += "!";
			tree.inner.count += 4;
			tree.inner.inner.count--;
			tree.inner.items[0] = 7;
			tree.items[1] += 5;
			tree.items[0]++;
			return null;
		});
		nested("index write", (tree:Dynamic) -> tree.inner.items[0] = 7);
		nested("index add", (tree:Dynamic) -> tree.items[1] += 5);

		// Ruby declares no writer for these methods. They do not run.
		nested("computed", (tree:Dynamic) -> tree.profile.name = "lost");
		nested("action", (tree:Dynamic) -> tree.destroy.name = "lost");
		nested("action add", (tree:Dynamic) -> tree.destroy.count += 1);
		nested("local", (tree:Dynamic) -> {
			var inner:Dynamic = tree.inner;
			return inner.name = "lost";
		});
		nested("local fh", (tree:Dynamic) -> {
			var fh:Dynamic = tree.inner;
			fh.name += "lost";
			return null;
		});
		nested("reflected", (tree:Dynamic) -> {
			Reflect.setField(tree.inner, "name", "new");
			return null;
		});
		nested("reflected local", (tree:Dynamic) -> {
			var inner:Dynamic = tree.inner;
			Reflect.setField(inner, "name", "lost");
			return null;
		});
		nested("called", (tree:Dynamic) -> tree.profile().name = "new");
	}

	static function nestedReads():Void {
		nested("read", (tree:Dynamic) -> tree.inner.name);
		nested("read and call", (tree:Dynamic) -> tree.inner.name() + " " + tree.inner.inner.name());
		nested("text length", (tree:Dynamic) -> tree.inner.name.length);
		nested("method call", (tree:Dynamic) -> tree.inner.greet("Hello") + ", " + tree.inner.inner.name.toUpperCase());
		nested("index", (tree:Dynamic) -> tree.items[0] + tree.inner.items[1]);
		nested("array call", (tree:Dynamic) -> tree.inner.items.push(3));
		nested("plain read", (tree:Dynamic) -> show(tree.inner) + " " + show(tree.destroy));
		nested("ruby call", (tree:Dynamic) -> tree.name.call() + " " + tree.inner.name.call());
	}

	/** Runs one read on a new entry, then shows the Ruby methods that ran. **/
	static function read(label:String, operation:(entry:Dynamic) -> Dynamic):Void {
		var entry = NativeObjects.entry();
		var result = try show(operation(entry)) catch (_:haxe.Exception) "raised";
		Sys.println(label + ": " + result + " ran=" + NativeObjects.entryLog(entry));
	}

	static function typedReturn(entry:Dynamic):Int {
		return entry.count;
	}

	static function typedArgument(count:Int, member:Dynamic, ...rest:Int):String {
		return [show(count), show(member)].concat([for (value in rest) show(value)]).join(",");
	}

	static function same<T>(value:T):T {
		return value;
	}

	static function valueOperators():Void {
		read("value equal", (entry:Dynamic) -> entry.count == 2);
		read("value not equal", (entry:Dynamic) -> entry.count != 2);
		read("value equal members", (entry:Dynamic) -> entry.count == NativeObjects.entry().count);
		read("value null", (entry:Dynamic) -> entry.empty == null);
		read("value absent null", (entry:Dynamic) -> entry.missing == null);
		read("value present null", (entry:Dynamic) -> entry.count == null);
		read("value action null", (entry:Dynamic) -> entry.destroy == null);
		read("value action equal", (entry:Dynamic) -> entry.destroy == true);
		read("value computed equal", (entry:Dynamic) -> entry.total == 2);
		read("value compare", (entry:Dynamic) -> entry.count > 1 && entry.count <= entry.inner.count);
		read("value add", (entry:Dynamic) -> entry.count + 1);
		read("value add members", (entry:Dynamic) -> entry.count + entry.inner.count);
		read("value subtract", (entry:Dynamic) -> entry.count - 1);
		read("value divide", (entry:Dynamic) -> entry.inner.count / entry.count);
		read("value bits", (entry:Dynamic) -> (entry.count | 1) << entry.count);
		read("value negate", (entry:Dynamic) -> -entry.count);
		read("value not", (entry:Dynamic) -> !entry.flag);
		read("value or", (entry:Dynamic) -> entry.flag || entry.inner.flag);
		read("value append", (entry:Dynamic) -> {
			var text = "x";
			text += entry.name;
			return text;
		});
		read("value default", (entry:Dynamic) -> entry.empty ?? "default");
		read("value default unused", (entry:Dynamic) -> entry.name ?? "default");
		read("value safe", (entry:Dynamic) -> entry?.inner?.items.length);
	}

	static function valueText():Void {
		read("value concat", (entry:Dynamic) -> "x" + entry.name);
		read("value interpolation", (entry:Dynamic) -> 'a ${entry.name} b');
		read("value string", (entry:Dynamic) -> Std.string(entry.count));
		read("value buffer", (entry:Dynamic) -> {
			var buffer = new StringBuf();
			buffer.add(entry.name);
			return buffer.toString();
		});
		read("value json", (entry:Dynamic) -> haxe.Json.stringify({name: entry.name}));
		var print = haxe.Log.trace;
		haxe.Log.trace = (value, ?infos) -> Sys.println("value trace " + value + " " + infos.customParams);
		var entry:Dynamic = NativeObjects.entry();
		trace(entry.name, entry.count);
		haxe.Log.trace = print;
		Sys.println(entry.name);
	}

	static function valueConditions():Void {
		read("value if", (entry:Dynamic) -> {
			if (entry.flag) {
				return "yes";
			}
			return "no";
		});
		read("value ternary", (entry:Dynamic) -> entry.flag ? "yes" : "no");
		read("value while", (entry:Dynamic) -> {
			var turns = 0;
			while (entry.inner.flag && turns < 3) {
				entry.inner.flag = false;
				turns++;
			}
			return turns;
		});
		read("value switch", (entry:Dynamic) -> switch (entry.count) {
			case 2: "two";
			case _: "other";
		});
		read("value typed switch", (entry:Dynamic) -> switch (entry.count : Int) {
			case 1 | 2: "two";
			case other: "other " + other;
		});
		read("value array switch", (entry:Dynamic) -> switch (entry.items) {
			case [1, second]: second;
			case _: "other";
		});
		read("value pair switch", (entry:Dynamic) -> switch [entry.name, entry.count] {
			case ["entry", 2]: "pair";
			case _: "other";
		});
	}

	static function valueTypes():Void {
		read("value local", (entry:Dynamic) -> {
			var items:Array<Int> = entry.items;
			items[0] = 5;
			return entry.items[0];
		});
		read("value assignment", (entry:Dynamic) -> {
			var count = 0;
			count = entry.count;
			return count;
		});
		read("value check", (entry:Dynamic) -> (entry.items : Array<Int>).length);
		read("value cast", (entry:Dynamic) -> {
			var name:String = cast entry.name;
			return name.length;
		});
		read("value checked cast", (entry:Dynamic) -> cast(entry.name, String).length);
		read("value loop", (entry:Dynamic) -> [for (item in (entry.items : Array<Int>)) item * 2]);
		read("value iterable", (entry:Dynamic) -> [for (item in (entry.items : Iterable<Int>)) item * 2]);
		read("value branch", (entry:Dynamic) -> {
			var count:Int = entry.flag ? 0 : entry.count;
			return count;
		});
		read("value return", (entry:Dynamic) -> typedReturn(entry));
		read("value lambda", (entry:Dynamic) -> {
			var count:Void->Int = () -> entry.count;
			return count();
		});
		read("value arguments", (entry:Dynamic) -> typedArgument(entry.count, entry.destroy, entry.count, 4));
		read("value generic", (entry:Dynamic) -> Lambda.has([2], entry.count));
		read("value elements", (entry:Dynamic) -> {
			var counts:Array<Int> = [entry.count, 3];
			counts.push(entry.inner.count);
			return counts;
		});
		read("value fields", (entry:Dynamic) -> {
			var made:{count:Int, member:Dynamic} = {count: entry.count, member: entry.destroy};
			return show(made.count) + "," + show(made.member);
		});
		read("value map", (entry:Dynamic) -> {
			var counts = ["a" => 0];
			counts["b"] = entry.count;
			return counts["b"];
		});
		read("value constructor", (entry:Dynamic) -> new NamedHolder(entry).text + " " + new PlainHolder(entry.count, entry.destroy).text);
		read("value enum", (entry:Dynamic) -> {
			var count:haxe.ds.Option<Int> = Some(entry.count);
			return switch (count) {
				case Some(2): "two";
				case _: "other";
			}
		});
		read("value initial", (entry:Dynamic) -> initial);
		read("value index", (entry:Dynamic) -> ["a", "b", "c"][entry.count]);
		read("value action", (entry:Dynamic) -> {
			var text:String = entry.destroy;
			return text;
		});
	}

	static function valueLibrary():Void {
		read("value type test", (entry:Dynamic) -> Std.isOfType(entry.count, Int) && (entry.name is String));
		read("value order", (entry:Dynamic) -> Reflect.compare(entry.inner.count, entry.count));
		read("value reflect", (entry:Dynamic) -> Reflect.field(entry.items, "length"));
		read("value reflect name", (entry:Dynamic) -> Reflect.field(entry.inner, "count"));
		read("value thrown", (entry:Dynamic) -> try throw entry.name catch (text:String) "caught " + text);
	}

	static function keptMembers():Void {
		read("kept local", (entry:Dynamic) -> {
			var member:Dynamic = entry.count;
			return member;
		});
		read("kept return", (entry:Dynamic) -> entry.count);
		read("kept argument", (entry:Dynamic) -> show(entry.count) + show(same(entry.count)));
		read("kept action", (entry:Dynamic) -> {
			var action:Void->Bool = entry.destroy;
			return action == entry.destroy;
		});
		read("kept accessor", (entry:Dynamic) -> {
			var count:Void->Int = entry.count;
			return count() + 1;
		});
		read("kept same action", (entry:Dynamic) -> entry.destroy == entry.destroy);
		read("kept other action", (entry:Dynamic) -> entry.destroy == NativeObjects.entry().destroy);
		// A member that Ruby declares as data is compared by value, so a kept
		// accessor is no longer equal to a new read. A function type keeps it.
		read("kept then compared", (entry:Dynamic) -> {
			var member:Dynamic = entry.count;
			var accessor:Void->Int = entry.count;
			return (member == entry.count) + " " + (accessor == entry.count);
		});
		read("kept question", (entry:Dynamic) -> Reflect.isFunction(entry.count));
		read("kept statement", (entry:Dynamic) -> {
			entry.destroy;
			if (entry.count == 2)
				entry.destroy;
			return null;
		});
		read("kept call", (entry:Dynamic) -> entry.name.call() + entry.count());
		read("kept lambda call", (entry:Dynamic) -> entry.handler()(4));
	}

	/** Runs one operation on new callbacks, then shows what ran. **/
	static function callback(label:String, operation:(callbacks:Dynamic) -> Dynamic):Void {
		var callbacks = NativeObjects.callbacks();
		var result = try show(operation(callbacks)) catch (_:haxe.Exception) "raised";
		Sys.println("callbacks " + label + ": " + result + " ran=" + NativeObjects.callbackLog(callbacks));
	}

	static function runTyped(change:(Int, Null<Int>) -> String, done:Void->String):String {
		return change(1, 2) + " " + done();
	}

	static function callbackCases():Void {
		callback("untyped", (it:Dynamic) -> it.onChange(4, 5));
		callback("untyped few", (it:Dynamic) -> it.onChange(4));
		callback("untyped many", (it:Dynamic) -> it.onChange(4, 5, 6));
		callback("untyped reader", (it:Dynamic) -> it.onChange()(4, 5));
		callback("untyped no arguments", (it:Dynamic) -> it.onDone());
		callback("untyped value", (it:Dynamic) -> {
			var change:Dynamic = it.onChange;
			return change(6, 7);
		});
		callback("reflect", (it:Dynamic) -> Reflect.callMethod(it, Reflect.field(it, "onChange"), [8]));
		callback("text member", (it:Dynamic) -> it.title(1));
		callback("optional argument", (it:Dynamic) -> it.label() + ", " + it.label("a"));
		callback("ruby method", (it:Dynamic) -> it.greet("Hi"));
		callback("ruby method few", (it:Dynamic) -> it.greet());
		callback("ruby method many", (it:Dynamic) -> it.reset(1));

		callback("structure", (it:Callbacks) -> it.onChange(1, 2));
		callback("structure no arguments", (it:Callbacks) -> it.onDone());
		callback("structure reader", (it:CallbackReader) -> it.onChange()(3));
		callback("structure text", (it:Callbacks) -> it.title());
		callback("structure method", (it:Callbacks) -> it.greet("Hello"));
		callback("structure value", (it:Callbacks) -> {
			var change = it.onChange;
			return change(1, 2) + " " + (change == it.onChange);
		});
		callback("structure not run", (it:Callbacks) -> it.reset);
		callback("typed argument", (it:Dynamic) -> runTyped(it.onChange, it.onDone));
		callback("typed action", (it:Dynamic) -> {
			var reset:Void->Void = it.reset;
			return reset;
		});

		var data:Changed = NativeObjects.dataCallbacks();
		Sys.println("callbacks data: " + data.onChange(1) + " " + (data : Dynamic).onChange(2));
	}

	static function memberNames():Void {
		var accounts = [
			"struct" => NativeObjects.structAccount,
			"open" => NativeObjects.openAccount,
			"plain" => () -> (NativeObjects.plainAccount() : Dynamic),
			"exact" => NativeObjects.exactAccount
		];
		for (label in ["struct", "open", "plain", "exact"]) {
			var account = accounts[label]();
			Sys.println(label + " member names: " + accountReads(account, account));
			Sys.println(label + " member writes: " + accountWrites(account, label == "exact" ? "userId" : "user_id"));
			Sys.println(label + " member reflection: " + accountReflection(account));
		}

		var data = NativeObjects.dataAccount();
		Sys.println("data member names: " + accountReads(data, data));
		Sys.println("data member write: " + (try accountWrites(data) catch (error:haxe.Exception) "raised"));

		var typed = NativeObjects.plainAccount();
		var structure:Account = typed;
		structure.userId = 7;
		Sys.println("extern member names: " + typed.userId + " " + structure.userId);

		// An action under its Haxe name is found and runs only when it is called.
		var actions:AccountActions = cast typed;
		var looseDelete:LooseDelete = cast typed;
		var found:Array<Dynamic> = [
			actions.displayName,
			actions.deleteAll,
			looseDelete.deleteAll,
			(typed : Dynamic)
			.deleteAll,
			Reflect.field(typed, "deleteAll"),
			Reflect.getProperty(typed, "deleteAll")
		];
		Sys.println("named actions: " + found.map(show).join(" ") + " runs=" + typed.runs);
		Sys.println("named calls: " + [
			actions.displayName(),
			actions.deleteAll(),
			actions.greetWith("Hi"),
			(typed : Dynamic)
			.greetWith("Hello")
		].join(" ") + " runs=" + typed.runs);

		// Haxe code can add a field to a Ruby object. It never becomes another member.
		var unmatched:Unmatched = cast typed;
		var absent = show(unmatched.noSuchMember);
		unmatched.noSuchMember = 3;
		Reflect.setField(typed, "_userId", "marker");
		Sys.println("added fields: " + absent + " " + unmatched.noSuchMember + " " + Reflect.field(typed, "_userId") + " " + typed.userId);
	}

	static function main() {
		describe("hash", {name: "strings", count: 1, inner: {name: "inner strings"}}, true);
		describe("symbols", NativeObjects.symbolHash(), false);
		describe("struct", NativeObjects.structUser(), true);
		describe("open", NativeObjects.openUser(), true);
		describe("data", NativeObjects.dataUser(), false);
		describe("plain", NativeObjects.plainUser(), true);
		Sys.println("extern: " + reads(NativeObjects.plainUser()));
		Sys.println("computed: " + computed(cast NativeObjects.plainUser()));

		// A call of a Dynamic member runs the reader, as it did before.
		var dynamicUser:Dynamic = NativeObjects.structUser();
		Sys.println("dynamic call: " + dynamicUser.name() + " " + (dynamicUser : Loose).name());

		// An error inside a Ruby reader is not a missing field.
		var broken:Broken = cast NativeObjects.plainUser();
		Sys.println("broken: " + (try show(broken.broken) catch (error:haxe.Exception) "raised"));

		// Nothing but a call runs an action.
		var user = NativeObjects.plainUser();
		var action:Action = cast user;
		var looseAction:LooseAction = cast user;
		var found:Array<Dynamic> = [
			action.destroy,
			action.save,
			looseAction.destroy,
			(user : Dynamic)
			.destroy,
			Reflect.field(user, "destroy"),
			Reflect.field(user, "save"),
			Reflect.getProperty(user, "destroy")
		];
		Sys.println("actions: " + found.map(show).join(" ") + " runs=" + user.runs);
		var save = action.save;
		Sys.println("called: "
			+ save()
			+ " "
			+ action.destroy()
			+ " "
			+ Reflect.callMethod(user, Reflect.field(user, "destroy"), [])
			+ " runs="
			+ user.runs);

		memberNames();
		untypedWriteCases();
		nestedWrites();
		nestedReads();
		valueOperators();
		valueText();
		valueConditions();
		valueTypes();
		valueLibrary();
		keptMembers();
		callbackCases();
	}
}
