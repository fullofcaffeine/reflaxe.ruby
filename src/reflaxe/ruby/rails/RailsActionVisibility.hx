package reflaxe.ruby.rails;

#if (macro || reflaxe_runtime)
import haxe.macro.Context;
import haxe.macro.Type.ClassField;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.FieldAccess;
import haxe.macro.Type.VarAccess;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.ruby.ast.RubyAST.RubyAttributeKind;
import reflaxe.ruby.ast.RubyAST.RubyCallArgument;
import reflaxe.ruby.ast.RubyAST.RubyExpr;
import reflaxe.ruby.ast.RubyAST.RubyMemberVisibility;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.compiler.RubyPlaceLowering.RubyPlace;
import reflaxe.ruby.compiler.RubyPrivateFields;
import reflaxe.ruby.compiler.RubyTypeSnapshots;
import reflaxe.ruby.naming.RubyMemberNames;
import reflaxe.ruby.rails.RailsArtifactConstructors.RailsConstructedArtifact;

/**
	Keeps the private Haxe instance methods, and the accessors of the private
	Haxe instance variables, of a Rails controller, mailer, mailer preview, or
	ActionCable channel out of the methods that Rails runs by name.

	Why: Rails treats each public instance method of these classes as an
	action. AbstractController's `action_methods` decides which methods a
	route (also a dynamic `:action` segment) and `Mailer.name(...)` can run,
	ActionCable's `action_methods` decides which methods a client `perform`
	can run, and `ActionMailer::Preview.emails` lists the previews. Earlier
	releases emitted every Haxe method as a public Ruby method, so a private
	helper such as `requireAdmin` was an action, and a request to it skipped the
	filters that `only:` scopes to the real actions (haxe_ruby-fj0j.41).

	How: `memberLines` emits each private Haxe instance method below one Ruby
	`private` line at the end of the class body, the Rails convention. Rails
	calls filters (`before_action :name`), `rescue_from ... with: :name`,
	`helper_method` helpers, and the ActionCable `subscribed`/`unsubscribed`
	callbacks through `send` or without a receiver, which a private method
	allows. The compiler writes calls on the current object as
	`self.name(...)`, which Ruby allows for a private method (Ruby 2.7 and
	later; the gem requires 3.3).

	ActionCable's lifecycle callbacks `subscribed` and `unsubscribed` are
	private Ruby methods in each channel, also when the Haxe method is public
	(haxe_ruby-fj0j.42). Rails declares both private in
	`ActionCable::Channel::Base`, but `action_methods` lists every public
	method that a channel defines, so a public `def subscribed` (as in a
	channel from the Rails generator) is an action: a client could
	`perform("unsubscribed")` to run the cleanup code while it stays
	subscribed, or `perform("subscribed")` to run the subscription code again
	without the `before_subscribe` callbacks. ActionCable calls both without a
	receiver (`subscribe_to_channel` and `unsubscribe_from_channel` in
	actioncable `channel/base.rb`), so a private method still runs. The
	`ChannelMacro` check asks for `public function subscribed()`, so the
	canonical channels declare it public; the Haxe visibility only decides
	which Haxe code may call it. `receive` is not changed: it is the action
	that ActionCable runs for a client message without an action name.

	Haxe also allows a call of a private method on another receiver: in a
	static method of the class, in a class that `@:access`, `@:allow`, or
	`@:privateAccess` opens, through a public property whose getter is
	private, and in an `inline` method expanded in another class. `reach`
	lowers such a call to `receiver.__send__(:name, ...)`, and also a call of
	a public `subscribed` or `unsubscribed` on another channel object.
	`__send__` and not `send`, because a Haxe class may declare its own `send`.

	Why `private` and not `protected`: both keep a method out of the action
	list. `protected` also accepts a call on another instance of the class from
	an instance method, but none of the other receivers above, so `reach` is
	needed in both cases. `private` is the visibility of Rails' own base-class
	callbacks and the one Rails authors write.

	Instance variables (haxe_ruby-fj0j.43): the compiler declares each one
	with `attr_accessor`, and the reader and the writer are methods too.
	Earlier releases declared them public, so a private Haxe variable `count`
	of a channel put `count` and `count=` in `action_methods`, and a client
	`perform("count=", ...)` replaced the value with the client's data Hash;
	a mailer listed `product_name=` as a mail action, and a controller listed
	both accessors as actions. `memberLines` declares the accessor of a
	variable below the `private` line when Haxe keeps it from other classes:
	the reader of a private variable or of one whose read access is `null`,
	`never`, or `get` (the storage of a property), and the writer of a private
	variable or of one whose write access is `null`, `never`, `set`, or `ctor`
	(`final`). A public `(default, null)` variable keeps a public
	`attr_reader` and gets a private `attr_writer`. A public variable with
	public reads and writes stays public: that is the user's choice, and
	earlier releases emitted it the same way. For a controller, mailer, or
	channel its writer is an action, so the compiler warns (RHX2033;
	`-D reflaxe_ruby_strict_public_artifact_variables` makes it an error).
	Views and mail templates read `@name` and still see the value.

	Jobs and ActionCable connections keep public accessors by default. Rails
	runs none of their methods by name for a client, so there is no exposure,
	and Ruby code may call the accessors today (1.x). The opt-in
	`-D reflaxe_ruby_private_members` (`RubyPrivateFields`), which makes
	everything that Haxe keeps private non-public in the other classes, also
	applies this accessor rule to them.

	The compiler writes an access on the current object as `self.count` and
	`self.count = 1`, which Ruby allows for a private accessor (Ruby 2.7 and
	later). `reachVariable` lowers an access on another receiver, which Haxe
	allows in the class and its subclasses (`other.count`), in a static
	method, and where `@:access` or `@:privateAccess` opens the class, to
	`receiver.__send__(:count)` and `receiver.__send__(:count=, value)`.

	Not affected:

	- Static methods and static variables. Rails dispatches instance methods
	  only, and an instance method reaches a static through the class
	  constant.
	- Jobs. ActiveJob calls `perform` without a receiver and no client chooses
	  a job method by name. Their variables follow the rule above only under
	  `-D reflaxe_ruby_private_members`.
	- ActionCable connections. ActionCable calls `connect` and `disconnect`
	  only when `respond_to?` is true, and `respond_to?` is false for a private
	  method: a private `connect` would silently skip authentication, so their
	  methods stay public, also under that define. Their variables follow the
	  rule above only under it.
	- Models, tests, and other classes: no Rails dispatch by public name. The
	  opt-in accessor rule for other classes is `RubyPrivateFields`.
	- Reflection: hxruby's `Reflect.field` and `Reflect.getProperty` look up
	  public methods, so they do not see a private method of these classes;
	  hxruby reads and writes a variable through its instance variable, so
	  `Reflect.field` and `Reflect.setField` still reach it.
**/
class RailsActionVisibility {
	/**
		The Ruby names of the instance methods that ActionCable calls on a
		channel only from inside the channel object. Each one is private,
		whatever its Haxe visibility.
	**/
	static final CHANNEL_CALLBACKS = ["subscribed", "unsubscribed"];

	/** Makes the RHX2033 warning about a public writer of a dispatch class an error. **/
	public static inline final STRICT_PUBLIC_VARIABLES_DEFINE = "reflaxe_ruby_strict_public_artifact_variables";

	/** True for a class whose instance methods Rails dispatches by public name; set by `reset`. **/
	static var dispatchesByName:ClassType->Bool = _ -> false;

	/** True under `-D reflaxe_ruby_private_members`: jobs and connections get private accessors too; set by `reset`. **/
	static var privateMembersOptIn:Bool = false;

	/** Called at the start of each build with the compiler's test for controllers, mailers, mailer previews, and channels. **/
	public static function reset(isDispatchClass:ClassType->Bool):Void {
		dispatchesByName = isDispatchClass;
		privateMembersOptIn = Context.defined(RubyPrivateFields.MEMBERS_DEFINE);
	}

	/**
		True when `field`, a method that a dispatch class emits, is a private
		Ruby method: an instance method that is not public in Haxe, or a
		channel lifecycle callback. The methods of a job or a connection keep
		their Ruby visibility.
	**/
	public static function isPrivate(field:ClassFuncData):Bool {
		return !field.isStatic
			&& dispatchesByName(field.classType)
			&& (!field.field.isPublic || isChannelCallback(field.classType, field.field.name));
	}

	/** `memberLines` for a class that declares no variables: a mailer preview. **/
	public static function methodLines(fields:Array<ClassFuncData>, render:ClassFuncData->Array<String>, after:() -> Array<String>):Array<String> {
		return memberLines([], _ -> [], _ -> [], fields, render, after);
	}

	/**
		The Ruby lines of the members of a Rails artifact: the public variable
		accessors and the static variables, the public methods in source
		order, then `after` (the late static initializers, which may call a
		static method), then a `private` line, the private accessors, and the
		private methods.

		`declare` compiles a variable and `render` prints its statements;
		`renderMethod` compiles and prints a method. Each member is compiled in
		source order first, so the requires and local names it adds do not
		depend on its visibility.
	**/
	public static function memberLines(variables:Array<ClassVarData>, declare:ClassVarData->Array<RubyStatement>, render:Array<RubyStatement>->Array<String>,
			methods:Array<ClassFuncData>, renderMethod:ClassFuncData->Array<String>, after:() -> Array<String>):Array<String> {
		var visible:Array<String> = [];
		var hidden:Array<String> = [];
		for (field in variables) {
			var shown:Array<RubyStatement> = [];
			var kept:Array<RubyStatement> = [];
			for (statement in declare(field)) {
				placeAccessor(field, statement, shown, kept);
			}
			visible = visible.concat(render(shown));
			hidden = hidden.concat(render(kept));
		}
		for (field in methods) {
			var lines = renderMethod(field);
			if (isPrivate(field)) {
				hidden = hidden.concat(lines);
			} else {
				visible = visible.concat(lines);
			}
		}
		var out = visible.concat(after());
		return hidden.length == 0 ? out : out.concat(["private"]).concat(hidden);
	}

	/**
		Adds `statement`, a declaration of the variable `field`, to `shown`
		(the public part of the class) or to `kept` (below `private`). The
		compiler declares an instance variable of a Rails artifact with one
		public `attr_accessor`; it becomes an `attr_reader` and an
		`attr_writer` when one of them is private and the other is not.
	**/
	static function placeAccessor(field:ClassVarData, statement:RubyStatement, shown:Array<RubyStatement>, kept:Array<RubyStatement>):Void {
		switch (statement) {
			case RubyAttributeDecl(RubyAttrAccessor, name, RubyPublicMember) if (!field.isStatic && holdsPrivateState(field.classType)):
				var reader = privateReader(field.field);
				var writer = privateWriter(field.field);
				if (!writer) {
					reportPublicWriter(field, name);
				}
				if (reader == writer) {
					(reader ? kept : shown).push(statement);
				} else {
					(reader ? kept : shown).push(RubyAttributeDecl(RubyAttrReader, name, RubyPublicMember));
					(writer ? kept : shown).push(RubyAttributeDecl(RubyAttrWriter, name, RubyPublicMember));
				}
			case _:
				shown.push(statement);
		}
	}

	/**
		Warns (RHX2033), or reports an error under
		`STRICT_PUBLIC_VARIABLES_DEFINE`, when `field`, an instance variable
		whose Ruby accessor is `name`, has a public writer in a class whose
		public methods Rails runs by name. The writer stays public: the user
		declared the variable public, and earlier releases emitted it the same
		way.
	**/
	static function reportPublicWriter(field:ClassVarData, name:String):Void {
		var owner = field.classType;
		if (!dispatchesByName(owner)) {
			return;
		}
		var message = RailsDiagnosticText.artifactPublicWriter(dispatchKind(owner), owner.name + "." + field.field.name, name + "=");
		if (Context.defined(STRICT_PUBLIC_VARIABLES_DEFINE)) {
			Context.error(message, field.field.pos);
		} else {
			Context.warning(message + " Define " + STRICT_PUBLIC_VARIABLES_DEFINE + " to make this an error.", field.field.pos);
		}
	}

	/** The kind of a dispatch class that declares variables: a channel, a mailer (its Haxe base is the std mailer), or a controller. **/
	static function dispatchKind(owner:ClassType):RailsConstructedArtifact {
		if (owner.meta.has(":railsChannel")) {
			return Channel;
		}
		var current = owner.superClass == null ? null : RubyTypeSnapshots.classOf(owner.superClass.t);
		while (current != null) {
			if (current.pack.join(".") == "rails.action_mailer" && current.name == "Base") {
				return Mailer;
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return Controller;
	}

	/**
		Returns `place`, the lowered place of the instance variable that
		`access` reaches, so that Ruby accepts it: `receiver.name` becomes a
		`SendPlace` (`receiver.__send__(:name)`, and `:name=` for a write) when
		the receiver is not `self` and the accessor is private. `write` is true
		for an assignment target, which `+=` and `++` also read, so either
		private accessor selects it.
	**/
	public static function reachVariable(access:FieldAccess, place:RubyPlace, write:Bool):RubyPlace {
		return switch (place) {
			case NativePlace(RubyMember(receiver, name)) if (!isSelf(receiver) && isPrivateVariableAccess(access, write)):
				SendPlace(receiver, name);
			case _:
				place;
		}
	}

	static function isPrivateVariableAccess(access:FieldAccess, write:Bool):Bool {
		switch (access) {
			case FInstance(classRef, _, fieldRef):
				var field = fieldRef.get();
				if (!field.kind.match(FVar(_, _))) {
					return false;
				}
				var owner = declaringClass(RubyTypeSnapshots.classOf(classRef), field.name);
				if (owner.isExtern || !holdsPrivateState(owner)) {
					return false;
				}
				return privateReader(field) || (write && privateWriter(field));
			case _:
				return false;
		}
	}

	/**
		True for a class whose private Haxe variables get private Ruby
		accessors: a dispatch class, and under `-D reflaxe_ruby_private_members`
		also a job or an ActionCable connection.
	**/
	static function holdsPrivateState(owner:ClassType):Bool {
		return dispatchesByName(owner)
			|| (privateMembersOptIn && (owner.meta.has(":railsJob") || owner.meta.has(":railsCableConnection")));
	}

	static function privateReader(field:ClassField):Bool {
		return switch (field.kind) {
			case FVar(read, _): !field.isPublic || classOnly(read);
			case _: false;
		}
	}

	static function privateWriter(field:ClassField):Bool {
		return switch (field.kind) {
			case FVar(_, write): !field.isPublic || classOnly(write);
			case _: false;
		}
	}

	/**
		True when Haxe lets only the class and its subclasses use the variable
		this way: `null`, `never`, `ctor` (the writer of a `final` variable), or
		an accessor method, whose storage only that method reads or writes.
	**/
	static function classOnly(access:VarAccess):Bool {
		return access.match(AccNo | AccNever | AccCall | AccCtor);
	}

	/**
		Returns `call`, the lowered call of `access`, so that Ruby accepts it.
		A call of a private method of a dispatch class on a receiver other than
		`self` becomes `receiver.__send__(:name, ...)`; every other call is
		returned unchanged.
	**/
	public static function reach(access:FieldAccess, call:RubyExpr):RubyExpr {
		return switch (call) {
			case RubyCall(receiver, name, args) if (!isSelf(receiver) && isPrivateAccess(access, name)):
				RubyCall(receiver, "__send__", [RubySymbol(name)].concat(args));
			case RubyCallableCall(receiver, name, args, block) if (!isSelf(receiver) && isPrivateAccess(access, name)):
				RubyCallableCall(receiver, "__send__", [RubyPositionalArgument(RubySymbol(name))].concat(args), block);
			case _:
				call;
		}
	}

	/**
		True when `access`, lowered to a call of the Ruby method `rubyName`,
		reaches a private Ruby method of a dispatch class. A public Haxe method
		is private only as a channel callback, so the Ruby name of the call
		rules out the other public calls before the superclass walk.
	**/
	static function isPrivateAccess(access:FieldAccess, rubyName:String):Bool {
		switch (access) {
			case FInstance(classRef, _, fieldRef):
				var field = fieldRef.get();
				if (!field.kind.match(FMethod(_)) || (field.isPublic && !CHANNEL_CALLBACKS.contains(rubyName))) {
					return false;
				}
				var owner = declaringClass(RubyTypeSnapshots.classOf(classRef), field.name);
				if (owner.isExtern || !dispatchesByName(owner)) {
					return false;
				}
				return !field.isPublic || isChannelCallback(owner, field.name);
			case _:
				return false;
		}
	}

	/**
		True when the instance method `haxeName` of `owner` is an ActionCable
		lifecycle callback: `owner` is a `@:railsChannel` class and the method
		has the Ruby name `subscribed` or `unsubscribed`. The Ruby name decides,
		because ActionCable calls the Ruby method: `@:native("subscribed")` on a
		method of another Haxe name is the callback too.
	**/
	static function isChannelCallback(owner:ClassType, haxeName:String):Bool {
		return owner.meta.has(":railsChannel") && CHANNEL_CALLBACKS.contains(RubyMemberNames.lookup(owner, haxeName));
	}

	static function isSelf(receiver:Null<RubyExpr>):Bool {
		return receiver == null || receiver.match(RubyLocal("self"));
	}

	/** The class in the superclass chain of `start` that declares the instance method `name`. **/
	static function declaringClass(start:ClassType, name:String):ClassType {
		var current = start;
		while (current != null) {
			for (field in current.fields.get()) {
				if (field.name == name) {
					return current;
				}
			}
			current = current.superClass == null ? null : RubyTypeSnapshots.classOf(current.superClass.t);
		}
		return start;
	}
}
#end
