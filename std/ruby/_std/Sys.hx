package;

/**
	Ruby implementation of the Haxe `Sys` facade.

	Two paths reach this API and both must behave the same:

	- A direct call such as `Sys.println(x)` is lowered by `RubyCompiler` to a
	  plain Ruby expression (`puts(...)`, `ENV[...]`, `Time.now.to_f`).
	- A function value such as `Lambda.iter(xs, Sys.println)` or
	  `var clock = Sys.time` becomes `Sys.method(:println)` and runs the method
	  body emitted from this file.

	To keep one semantic decision, a body here calls the same `Sys` function
	again. That inner call is a direct call, so the compiler replaces it with its
	lowering and the emitted Ruby method contains the lowered expression, not a
	recursive call. `print` and `exit` are the exceptions: inside `class Sys` a
	bare Ruby `print(...)` would resolve to `Sys.print` itself, so those bodies
	name `Kernel` explicitly. Functions without a compiler lowering
	(`environment`, `systemName`, `command`, `cpuTime`, `sleep`) are implemented
	here once and serve both paths.
**/
class Sys {
	public static function print(value:Dynamic):Void {
		untyped __ruby__("Kernel.print({0})", Std.string(value));
	}

	public static function println(value:Dynamic):Void {
		Sys.println(value);
	}

	public static function args():Array<String> {
		return Sys.args();
	}

	public static function getEnv(name:String):Null<String> {
		return Sys.getEnv(name);
	}

	public static function putEnv(name:String, value:Null<String>):Void {
		Sys.putEnv(name, value);
	}

	public static function environment():Map<String, String> {
		var out = new Map<String, String>();
		untyped __ruby__("ENV.each { |name, value| {0}.set(name, value) }", out);
		return out;
	}

	public static function getCwd():String {
		return Sys.getCwd();
	}

	public static function setCwd(path:String):Void {
		Sys.setCwd(path);
	}

	/**
		Returns "Windows", "Mac", "Linux", or "BSD", as on the other Haxe targets.
		On another host system it returns Ruby's `host_os` text unchanged.
	**/
	public static function systemName():String {
		return
			untyped __ruby__('(require("rbconfig"); host_os = RbConfig::CONFIG["host_os"]; case host_os when /mswin|mingw|cygwin/ then "Windows" when /darwin/ then "Mac" when /bsd|dragonfly/ then "BSD" when /linux/ then "Linux" else host_os end)');
	}

	/**
		Runs a command and returns its exit code.

		Like other Haxe targets, a call without `args` goes through the shell and
		a call with `args` runs the program directly with no shell parsing. A
		program that cannot be started reports the conventional shell code 127.
	**/
	public static function command(cmd:String, ?args:Array<String>):Int {
		return
			untyped __ruby__("(begin started = {1}.nil? ? Kernel.system({0}) : Kernel.system([{0}, {0}], *{1}); started.nil? ? 127 : ($?.exitstatus || 1) end)",
				cmd, args);
	}

	public static function exit(code:Int):Void {
		untyped __ruby__("Kernel.exit({0})", code);
	}

	public static function time():Float {
		return Sys.time();
	}

	public static function cpuTime():Float {
		return untyped __ruby__("Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)");
	}

	public static function sleep(seconds:Float):Void {
		untyped __ruby__("Kernel.sleep({0})", seconds);
	}

	public static function setTimeLocale(locale:String):Bool {
		return false;
	}
}
