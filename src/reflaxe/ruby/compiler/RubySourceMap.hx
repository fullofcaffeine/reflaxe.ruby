package reflaxe.ruby.compiler;

#if (macro || reflaxe_runtime)
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.PositionTools;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.macros.AppFiles;
import reflaxe.ruby.ast.RubyAST.RubyStatement;
import reflaxe.ruby.ast.RubyPrintedLines;
import reflaxe.ruby.rails.RailsOutputOwnership;
import reflaxe.ruby.rails.Sha256Hex.sha256Hex;
import sys.FileSystem;
import sys.io.File;

/** One part of an ERB text: the markup of one HHX node or attribute, and the parts in it, in the order of the text. **/
private typedef TemplatePart = {
	final position:Null<RubySourcePosition>;
	final outer:Null<TemplatePart>;
	final parts:Array<TemplatePart>;
	var text:String;
}

/**
	Writes the map from the lines of the generated Ruby and ERB to the lines of
	the Haxe source. `runtime/hxruby/source_map.rb` reads it, so that a Ruby
	backtrace can name the Haxe line too. docs/debugging.md shows the result.

	**Where the positions come from.** `at` gives each lowered statement the
	position of its typed expression (`RubyLocated`), and `method` gives one to
	a method. The printer carries them to the printed lines (`RubyPrintedLines`).
	For a view, `part` keeps the text and the position of each HHX node, and
	`templatePositions` finds the ERB tags of the node in the whole template.

	**One position for each line.** A Ruby backtrace has lines and no columns. A
	Ruby line that was made from several Haxe lines gets the first line of its
	statement. A compiler temporary belongs to the statement that needs it.

	**Which code has no position.** Only files of the application are named
	(`AppFiles`). A statement that Haxe inlined from a library, or that a library
	macro built, gets the position of the call in the application: that of an
	argument (`argumentPosition`), or that of the statement around it. Without
	one it has no position, and a reader shows the Ruby line alone. That is also
	the rule for a text that changed on its way to the file.

	**The generated Ruby does not depend on this class.** Positions travel beside
	the text and never in it. `npm run test:source-map` compiles with and without
	the map and compares every file.

	**Where the map goes.** Rails output has it by default, in
	`tmp/hxruby/source_map.json`. Rails apps ignore `tmp` in Git, Rails neither
	loads nor serves it, and the RailsHx watcher keeps its files there too. It is
	not an output that the manifest owns: it can be deleted at any time. With
	`-D reflaxe_ruby_no_source_map` nothing is written. Pure Ruby output has no
	such directory, and its files are often packaged, so it gets a map only with
	`-D reflaxe_ruby_source_map`: `hxruby/source_map.json` and its reader.

	**When the map is old.** Each entry has the SHA-256 of the file that it
	describes. A reader ignores the entry when the file is another one.
**/
class RubySourceMap {
	public static inline final DEFINE = "reflaxe_ruby_source_map";
	public static inline final OFF_DEFINE = "reflaxe_ruby_no_source_map";
	public static inline final RAILS_PATH = "tmp/hxruby/source_map.json";
	public static inline final RUBY_PATH = "hxruby/source_map.json";
	public static inline final RUNTIME_FILE = "source_map.rb";

	static inline final VERSION = 1;

	static var active = false;
	static var railsMode = false;

	/** True when this build writes output and was told to write no map. **/
	static var turnedOff = false;

	static var appFiles:Null<AppFiles> = null;

	/** The last position. Neighbouring statements are often on one line, and most have the same file. **/
	static var last:Null<RubySourcePosition> = null;

	/** The type that is compiled now, and the printed texts of the types before it. **/
	static var currentType:Null<String> = null;

	/** The file of that type, or null when the application does not own it. **/
	static var typeFile:Null<String> = null;

	static var fragmentsByType:Map<String, Array<RubyPrintedLines>> = [];

	/** The positions of each finished file, by its text: the path is known only at the output boundary. **/
	static var positionsByText:Map<String, Array<Null<RubySourcePosition>>> = [];

	static var openPart:Null<TemplatePart> = null;
	static var template:Null<TemplatePart> = null;

	/** Starts a compile. An editor request and a compile that writes nothing need no map. **/
	public static function reset(rails:Bool):Void {
		railsMode = rails;
		var writes = !Context.defined("display") && !RubyCheckOnlyOutput.requested();
		active = writes && (rails ? !Context.defined(OFF_DEFINE) : Context.defined(DEFINE));
		turnedOff = writes && rails && !active;
		appFiles = active ? new AppFiles() : null;
		last = null;
		currentType = null;
		typeFile = null;
		fragmentsByType = [];
		positionsByText = [];
		openPart = null;
		template = null;
		RubyPrintedLines.record(active);
	}

	/** True when pure Ruby output gets the reader of the map, which `run.rb` and the loader require. **/
	public static function writesRuntime():Bool {
		return active && !railsMode;
	}

	/** Keeps the printed texts of the type before `module`. Its file is printed after all types are compiled. **/
	public static function enterType(module:Null<ModuleType>):Void {
		if (!active) {
			return;
		}
		var printed = RubyPrintedLines.take();
		if (currentType != null && printed.length > 0) {
			fragmentsByType.set(currentType, (fragmentsByType.get(currentType) ?? []).concat(printed));
		}
		var type:Null<BaseType> = switch (module) {
			case null: null;
			case TClassDecl(ref): ref.get();
			case TEnumDecl(ref): ref.get();
			case TTypeDecl(ref): ref.get();
			case TAbstract(ref): ref.get();
		}
		currentType = type == null ? null : typeKey(type);
		typeFile = type == null ? null : appFiles.pathOf(Context.getPosInfos(type.pos).file);
	}

	/** Gives `statement` the position of the expression that it was lowered from. **/
	public static function at(expr:Null<TypedExpr>, statement:RubyStatement):RubyStatement {
		if (!active || expr == null || statement.match(RubyNoop | RubyLocated(_, _))) {
			return statement;
		}
		var position = positionOf(expr.pos) ?? (typeFile == null ? null : argumentPosition(expr));
		return position == null ? statement : RubyLocated(position, statement);
	}

	/**
		Gives a method its position: the `def` line, which Ruby names for a wrong
		number of arguments, and `entry`, the statements that check or fill the
		arguments. A statement of `body` without a position does not get this one.
	**/
	public static function method(pos:Position, entry:Array<RubyStatement>, body:Array<RubyStatement>):Array<RubyStatement> {
		var position = active ? positionOf(pos) : null;
		return position == null ? entry.concat(body) : [RubyLocated(position,
			RubyNoop)].concat([for (statement in entry) RubyLocated(position, statement)]).concat(body);
	}

	/**
		The position of a call that a library macro or an inline library function
		replaced with its own code: `ViewMacro.renderTemplate(this, ...)` is at
		`this`. The arguments keep their place. Only the file of the type counts,
		because such code can also refer to another file.
	**/
	static function argumentPosition(expr:TypedExpr):Null<RubySourcePosition> {
		var found:Null<RubySourcePosition> = null;
		function visit(inner:TypedExpr):Void {
			if (found != null) {
				return;
			}
			var position = positionOf(inner.pos);
			if (position != null && position.file == typeFile) {
				found = position;
			} else {
				TypedExprTools.iter(inner, visit);
			}
		}
		TypedExprTools.iter(expr, visit);
		return found;
	}

	/** Runs `lower`, which prints the ERB of one HHX node or attribute, and keeps the result with its position. **/
	public static function part(expr:TypedExpr, lower:Void->String):String {
		if (!active) {
			return lower();
		}
		var part:TemplatePart = {
			position: positionOf(expr.pos),
			outer: openPart,
			parts: [],
			text: ""
		};
		openPart = part;
		part.text = lower();
		openPart = part.outer;
		if (openPart == null) {
			template = part;
		} else if (part.text.indexOf("<%") != -1) {
			openPart.parts.push(part);
		}
		return part.text;
	}

	/** Prepares the print of a class or enum file, and returns what takes its positions, or null without a map. **/
	public static function listener(type:Null<BaseType>):Null<(text:String, positions:Array<Null<RubySourcePosition>>) -> Void> {
		if (!active) {
			return null;
		}
		enterType(null);
		RubyPrintedLines.restore(type == null ? null : fragmentsByType.get(typeKey(type)));
		return remember;
	}

	/** Takes the positions of a file that the compiler built as text (a view, a test, a mailer preview), and returns the text. **/
	public static function artifact(text:String):String {
		if (!active) {
			return text;
		}
		var view = template;
		template = null;
		var positions = view == null ? RubyPrintedLines.ofText(text) : templatePositions(text, view);
		if (view != null) {
			RubyPrintedLines.take();
		}
		if (positions != null) {
			remember(text, positions);
		}
		return text;
	}

	/** Adds the map to the files of a pure Ruby output, and so to the ownership checks and the cleanup of old files. **/
	public static function addTo(planned:Array<RailsPlannedOutput>, pos:Position, setFile:(path:String, text:String) -> Void):Void {
		if (writesRuntime()) {
			var text = render(planned);
			setFile(RUBY_PATH, text);
			planned.push({
				output: RUBY_PATH,
				content: text,
				pos: pos,
				kind: "file",
				source: RailsOutputOwnership.COMPILER_SOURCE
			});
		}
	}

	/**
		Writes the map of a Rails output, after the ownership checks accepted the
		files that it describes. A build without a map deletes the old one: after a
		Haxe edit that leaves the Ruby text as it was, its lines would be wrong and
		its checksums right.
	**/
	public static function write(outputRoot:String, planned:Array<RailsPlannedOutput>):Void {
		if (!railsMode || !(active || turnedOff)) {
			return;
		}
		// A map only helps a person. A directory that cannot be written must not stop the build.
		try {
			var path = Path.join([outputRoot, RAILS_PATH]);
			if (!staysInside(outputRoot)) {
				return;
			}
			var exists = FileSystem.exists(path);
			if (turnedOff) {
				if (exists) {
					FileSystem.deleteFile(path);
				}
				return;
			}
			var text = render(planned);
			if (!exists || File.getContent(path) != text) {
				FileSystem.createDirectory(Path.directory(path));
				reflaxe.output.AtomicFile.save(path, haxe.io.Bytes.ofString(text));
			}
		} catch (_:haxe.Exception) {}
	}

	/** False when `tmp`, `tmp/hxruby` or the map is a link, which can lead out of the application. **/
	static function staysInside(outputRoot:String):Bool {
		if (!FileSystem.exists(outputRoot)) {
			return true;
		}
		var expected = Path.normalize(FileSystem.fullPath(outputRoot));
		for (part in RAILS_PATH.split("/")) {
			expected += "/" + part;
			if (!FileSystem.exists(expected)) {
				return true;
			}
			if (Path.normalize(FileSystem.fullPath(expected)).toLowerCase() != expected.toLowerCase()) {
				return false;
			}
		}
		return true;
	}

	static function render(planned:Array<RailsPlannedOutput>):String {
		var entries = [];
		for (file in planned) {
			var positions = positionsByText.get(file.content);
			if (positions != null) {
				entries.push({output: file.output, text: renderFile(file, positions)});
			}
		}
		entries.sort((a, b) -> Reflect.compare(a.output, b.output));
		return '{"version":'
			+ VERSION
			+ ',"root":'
			+ haxe.Json.stringify(railsMode ? "../.." : "..")
			+ ',"files":{\n'
			+ [for (entry in entries) haxe.Json.stringify(entry.output) + ":" + entry.text].join(",\n") + "\n}}\n";
	}

	/** `lines` has one entry for each Ruby line: its number, the Haxe line, and the index in `sources` unless it is 0. **/
	static function renderFile(file:RailsPlannedOutput, positions:Array<Null<RubySourcePosition>>):String {
		var sources:Array<String> = [];
		var lines = new StringBuf();
		for (index => position in positions) {
			if (position == null) {
				continue;
			}
			var source = sources.indexOf(position.file);
			if (source == -1) {
				source = sources.push(position.file) - 1;
			}
			lines.add(lines.length == 0 ? "[" : ",[");
			lines.add(index + 1);
			lines.add(",");
			lines.add(position.line);
			if (source > 0) {
				lines.add(",");
				lines.add(source);
			}
			lines.add("]");
		}
		return '{"sha256":"'
			+ (file.sha256 ?? sha256Hex(haxe.io.Bytes.ofString(file.content)))
			+ '","sources":'
			+ haxe.Json.stringify(sources)
			+ ',"lines":['
			+ lines.toString()
			+ "]}";
	}

	/** The text finds its file again: no two files are equal, because each one names its class. **/
	static function remember(text:String, positions:Array<Null<RubySourcePosition>>):Void {
		positionsByText.set(text, positions);
	}

	static function typeKey(type:BaseType):String {
		return type.pack.concat([type.name]).join(".");
	}

	static function positionOf(pos:Position):Null<RubySourcePosition> {
		var place = Context.getPosInfos(pos);
		// A macro makes the range 0-0 when it has no better position.
		var file = place.min == 0 && place.max == 0 ? null : appFiles.pathOf(place.file);
		if (file == null) {
			return null;
		}
		var line = PositionTools.toLocation(pos).range.start.line;
		if (last == null || last.line != line || last.file != file) {
			last = {file: file, line: line};
		}
		return last;
	}

	/**
		The positions of the lines of a view. Rails reports a line of the ERB file,
		so only lines with a `<%` tag matter.
	**/
	static function templatePositions(text:String, view:TemplatePart):Null<Array<Null<RubySourcePosition>>> {
		var start = view.text == "" ? -1 : text.indexOf(view.text);
		if (start == -1) {
			return null;
		}
		var owners:Array<Null<TemplatePart>> = [for (_ in text.split("\n")) null];
		var offset = 0;
		var line = 0;
		// Every search goes forward, so each character is read once.
		function lineAt(target:Int):Int {
			var next = text.indexOf("\n", offset);
			while (next != -1 && next < target) {
				line++;
				offset = next + 1;
				next = text.indexOf("\n", offset);
			}
			return line;
		}
		function tags(owner:TemplatePart, from:Int, to:Int):Void {
			var tag = text.indexOf("<%", from);
			while (tag != -1 && tag < to) {
				var end = text.indexOf("%>", tag);
				var first = lineAt(tag);
				owners[first] = owners[first] == null ? owner : commonPart(owners[first], owner);
				if (end == -1) {
					return;
				}
				for (inside in first + 1...lineAt(end) + 1) {
					owners[inside] = owner;
				}
				tag = text.indexOf("<%", end);
			}
		}
		function visit(part:TemplatePart, from:Int):Void {
			var cursor = from;
			for (inner in part.parts) {
				var found = text.indexOf(inner.text, cursor);
				if (found == -1 || found + inner.text.length > from + part.text.length) {
					// The node around it changed this text, so its tags belong to that node.
					continue;
				}
				tags(part, cursor, found);
				visit(inner, found);
				cursor = found + inner.text.length;
			}
			tags(part, cursor, from + part.text.length);
		}
		visit(view, start);
		return [for (owner in owners) partPosition(owner)];
	}

	/** The smallest part with both parts in it: two tags on one ERB line can come from two Haxe lines. **/
	static function commonPart(left:TemplatePart, right:TemplatePart):TemplatePart {
		var rightPosition = partPosition(right);
		var leftPosition = partPosition(left);
		if (leftPosition != null
			&& rightPosition != null
			&& leftPosition.line == rightPosition.line
			&& leftPosition.file == rightPosition.file) {
			return left;
		}
		var around = [];
		var cursor = left;
		while (cursor != null) {
			around.push(cursor);
			cursor = cursor.outer;
		}
		cursor = right;
		while (cursor.outer != null && !around.contains(cursor)) {
			cursor = cursor.outer;
		}
		return cursor;
	}

	static function partPosition(part:Null<TemplatePart>):Null<RubySourcePosition> {
		var cursor = part;
		while (cursor != null && cursor.position == null) {
			cursor = cursor.outer;
		}
		return cursor == null ? null : cursor.position;
	}
}
#end
