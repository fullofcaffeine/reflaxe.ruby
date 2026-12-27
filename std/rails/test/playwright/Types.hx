package rails.test.playwright;

import haxe.extern.EitherType;
import js.lib.Promise;
import js.lib.RegExp;

typedef Response = {}

typedef GotoOptions = {
	@:optional var waitUntil:String;
	@:optional var timeout:Int;
}

typedef WaitForOptions = {
	@:optional var timeout:Int;
}

typedef GetByRoleOptions = {
	@:optional var name:String;
	@:optional var exact:Bool;
}

// The fields of these options are read-only, not `final`: Haxe then accepts a
// variable with an ordinary `{timeout: 5}`, also for a `Float` field.
typedef GetByTextOptions = {
	var ?exact(default, never):Bool;
}

typedef ClickPosition = {
	var x(default, never):Float;
	var y(default, never):Float;
}

/** The options of `locator.click` of Playwright. **/
typedef ClickOptions = {
	/** `left`, `right` or `middle`. **/
	var ?button(default, never):String;

	var ?clickCount(default, never):Int;
	var ?delay(default, never):Float;
	var ?force(default, never):Bool;

	/** `Alt`, `Control`, `ControlOrMeta`, `Meta` or `Shift`. **/
	var ?modifiers(default, never):Array<String>;

	var ?noWaitAfter(default, never):Bool;
	var ?position(default, never):ClickPosition;

	/** `auto` or `none`. **/
	var ?scroll(default, never):String;

	var ?signal(default, never):js.html.AbortSignal;
	var ?steps(default, never):Int;
	var ?timeout(default, never):Float;
	var ?trial(default, never):Bool;
}

/**
	1.x gave these options the type `Dynamic`, so a variable with other fields, or
	with an `Int` for a `Float`, compiles. That stays the default. With
	`-D reflaxe_ruby_strict_types` they have the exact type `TOptions`.
**/
private typedef OptionsOf<TOptions> = #if reflaxe_ruby_strict_types TOptions #else Dynamic #end;

typedef Locator = {
	function click(?options:OptionsOf<ClickOptions>):Promise<Void>;
	function fill(value:String):Promise<Void>;
	function count():Promise<Int>;
	function waitFor(?options:WaitForOptions):Promise<Void>;
	function nth(index:Int):Locator;
	function locator(selector:String):Locator;
	function getByText(text:String, ?options:OptionsOf<GetByTextOptions>):Locator;
	function getByRole(role:String, ?options:GetByRoleOptions):Locator;
}

typedef Page = {
	function goto(url:String, ?options:GotoOptions):Promise<Null<Response>>;
	function locator(selector:String):Locator;
	function getByRole(role:String, ?options:GetByRoleOptions):Locator;
	function getByText(text:EitherType<String, RegExp>, ?options:OptionsOf<GetByTextOptions>):Locator;
	function getByLabel(text:String, ?options:OptionsOf<GetByTextOptions>):Locator;
	function url():String;
}

typedef Expectation = {
	function toBeVisible(?options:WaitForOptions):Promise<Void>;
	function toHaveCount(count:Int, ?options:WaitForOptions):Promise<Void>;
	function toContainText(value:EitherType<String, RegExp>, ?options:WaitForOptions):Promise<Void>;
	function toHaveAttribute(name:String, value:String, ?options:WaitForOptions):Promise<Void>;
}
