// Runtime fixture for `scripts/ci/ruby-interop-smoke.js`.
//
// Locks what ordinary Haxe code reads when a Ruby object stands for a
// structure (haxe_ruby-jlqg.95). A variable of a Ruby object is a method in
// Ruby, so a lookup by name alone finds a `Method`. The static type of the
// structure field decides what the read gives: a field that is no function
// gives the value, a field that can be anything gives the value only for a
// member that Ruby itself declares as data (a writer, or a Data member), and a
// function field or `Reflect.field` gives the method and never runs it.

/** One Ruby object behind a structure type, as a parameter of ordinary code. **/
typedef User = {
	var name:String;
	var count:Int;
	var inner:{name:String};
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
	}
}
