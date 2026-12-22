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
	@:native("members") public static function members(account:Dynamic):String;
}

class Main {
	/** A method value would print as a function here, not as its Ruby address. **/
	static function show(value:Dynamic):String {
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
			Reflect.setField(tree.inner, "name", "lost");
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
	}
}
