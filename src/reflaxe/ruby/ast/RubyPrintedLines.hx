package reflaxe.ruby.ast;

/** The place in the Haxe source that a printed Ruby line comes from. `line` counts from 1. **/
typedef RubySourcePosition = {
	final file:String;
	final line:Int;
}

/**
	The Ruby lines that `RubyASTPrinter` writes, and the Haxe position of each one.

	Why a class: a statement knows its Haxe position (`RubyLocated`), and only
	the printer knows on which line the statement ends up. So the printer pushes
	each line here, and the line gets the position of the statement that is
	printed at that moment.

	A statement can contain a block, which the printer renders as a text of its
	own. Rails artifacts are texts too: a controller method is printed first and
	indented into the class later. Such a text cannot carry positions. Its
	`RubyPrintedLines` therefore stays in `fragments`, and `adopt` finds the same
	lines again in the text that contains them.

	The positions never touch the text, so the generated Ruby is the same with
	and without them. When a text changed on its way, or could stand in two
	places, its lines get no position of their own: no position is better than a
	wrong one.

	Nothing is recorded until `record` is called, and then `positions` stays null.
**/
class RubyPrintedLines {
	/** The texts printed since the last `take`, oldest first, or null when nothing records. **/
	static var fragments:Null<Array<RubyPrintedLines>> = null;

	/** True since a raw node was printed. Its text can contain a text that was printed earlier. **/
	static var sawRaw = false;

	public final texts:Array<String> = [];

	/** One entry for each line; null for a line without a known position. **/
	public final positions:Null<Array<Null<RubySourcePosition>>>;

	/**
		For each line of a located statement: true when it can be raw text, so that
		a fragment may give it a nearer position. Null outside such a statement.
	**/
	final open:Array<Null<Bool>> = [];

	var current:Null<RubySourcePosition> = null;

	/** True for a one-line block body inside a longer line, which only fills a line that has no position. **/
	var isInline = false;

	/** Starts or stops recording, and forgets every fragment. **/
	public static function record(enabled:Bool):Void {
		fragments = enabled ? [] : null;
		sawRaw = false;
	}

	/** Takes the fragments of the type that was compiled last. **/
	public static function take():Array<RubyPrintedLines> {
		var taken = fragments ?? [];
		if (fragments != null) {
			fragments = [];
		}
		return taken;
	}

	/** Gives fragments back, for a file whose type was compiled earlier. **/
	public static function restore(saved:Null<Array<RubyPrintedLines>>):Void {
		if (fragments != null) {
			fragments = saved ?? [];
		}
	}

	/** The number of fragments now; `forget` goes back to it. **/
	public static function mark():Int {
		return fragments == null ? 0 : fragments.length;
	}

	/** Drops the fragments of a text that the printer rendered and does not use. **/
	public static function forget(mark:Int):Void {
		if (fragments != null && fragments.length > mark) {
			fragments.resize(mark);
		}
	}

	/** The printer calls this for each raw node. **/
	public static inline function raw():Void {
		sawRaw = true;
	}

	/** The last fragment is `line`, and `text` now contains it on one line. **/
	public static function inlined(line:String, text:String):Void {
		var last = fragments == null ? null : fragments[fragments.length - 1];
		if (last == null || last.isInline || last.texts.length != 1 || !StringTools.endsWith(last.texts[0], line)) {
			return;
		}
		last.texts[0] = text;
		last.isInline = true;
	}

	public function new() {
		positions = fragments == null ? null : [];
	}

	/** Adds a line. With a condition that contains a block, the text of an `if` has several lines. **/
	public function push(line:String):Void {
		if (positions == null) {
			texts.push(line);
			return;
		}
		for (part in line.split("\n")) {
			texts.push(part);
			positions.push(current);
		}
	}

	/** Runs `write`; the lines that it pushes, and that have no nearer position, come from `position`. **/
	public function within(position:Null<RubySourcePosition>, write:Void->Void):Void {
		if (positions == null || position == null) {
			write();
			return;
		}
		var outer = current;
		var first = texts.length;
		var mark = mark();
		var outerRaw = sawRaw;
		current = position;
		sawRaw = false;
		write();
		current = outer;
		for (index in first...texts.length) {
			open[index] = open[index] ?? sawRaw;
		}
		sawRaw = sawRaw || outerRaw;
		adoptInOrder(mark, first);
	}

	/** Ends a text that goes into another text, and returns it. **/
	public function finish():String {
		if (isLocated()) {
			fragments.push(this);
		}
		return texts.join("\n");
	}

	/**
		Ends a text that the compiler puts into raw Ruby. The fragments that this
		text contains were printed just before it, so the search starts with the
		newest one and stops at the first one that is not here.
	**/
	public function finishEmbedded():Void {
		if (positions == null) {
			return;
		}
		while (fragments.length > 0 && adoptUnique(fragments[fragments.length - 1], line -> indexesOf(line))) {
			fragments.pop();
		}
		if (isLocated()) {
			fragments.push(this);
		}
	}

	/** The positions of the lines of a complete file, from its text and the fragments that are left. **/
	public function finishFile():Null<Array<Null<RubySourcePosition>>> {
		if (positions == null) {
			return null;
		}
		if (fragments.length > 0) {
			var known = new Map<String, Array<Int>>();
			for (index => text in texts) {
				var key = StringTools.ltrim(text);
				var same = known.get(key);
				if (same == null) {
					known.set(key, [index]);
				} else {
					same.push(index);
				}
			}
			for (fragment in take()) {
				adoptUnique(fragment, line -> known.get(StringTools.ltrim(line)) ?? []);
			}
		}
		return isLocated() ? positions : null;
	}

	/** The positions for a file that the compiler joined as text. **/
	public static function ofText(text:String):Null<Array<Null<RubySourcePosition>>> {
		if (fragments == null || fragments.length == 0) {
			return null;
		}
		var lines = new RubyPrintedLines();
		for (line in text.split("\n")) {
			lines.push(line);
		}
		return lines.finishFile();
	}

	function isLocated():Bool {
		if (positions != null) {
			for (position in positions) {
				if (position != null) {
					return true;
				}
			}
		}
		return false;
	}

	/**
		Places the blocks of one statement: the fragments after `mark`, in the lines
		from `first`. The printer renders them in the order in which they stand in
		the text.
	**/
	public function adoptInOrder(mark:Int, first:Int):Void {
		if (positions == null || fragments.length == mark) {
			return;
		}
		var from = first;
		for (fragment in fragments.slice(mark)) {
			var range = fragment.locatedRange();
			var at = from;
			while (at + range.last - range.first < texts.length && !fragment.standsAt(this, at, range)) {
				at++;
			}
			if (at + range.last - range.first < texts.length) {
				copy(fragment, at, range);
				for (index in range.first...range.last + 1) {
					open[at + index - range.first] = fragment.open[index];
				}
				from = at + range.last - range.first + 1;
			}
		}
		fragments.resize(mark);
	}

	/** Places a fragment that stands in this text exactly once. Returns false when it is not here at all. **/
	function adoptUnique(fragment:RubyPrintedLines, candidates:String->Array<Int>):Bool {
		if (fragment.isInline) {
			var found = [
				for (index => text in texts)
					if (StringTools.endsWith(text, fragment.texts[0])) index
			];
			if (found.length == 1 && positions[found[0]] == null) {
				positions[found[0]] = fragment.positions[0];
			}
			return found.length > 0;
		}
		// The whole text first: a `test "name" do` line tells two equal test bodies apart.
		for (range in [fragment.completeRange(), fragment.locatedRange()]) {
			var found = [
				for (at in candidates(fragment.texts[range.first]))
					if (at + range.last - range.first < texts.length && fragment.standsAt(this, at, range) && isFree(at, range)) at
			];
			if (found.length > 0) {
				if (found.length == 1) {
					copy(fragment, found[0], range);
				}
				return true;
			}
		}
		return false;
	}

	/** False when the printer itself wrote one of the lines: then an equal text was printed again, and is not the fragment. **/
	function isFree(at:Int, range:{first:Int, last:Int}):Bool {
		for (index in at...at + range.last - range.first + 1) {
			if (positions[index] != null && open[index] != true) {
				return false;
			}
		}
		return true;
	}

	function indexesOf(line:String):Array<Int> {
		var text = StringTools.ltrim(line);
		return [for (index => other in texts) if (StringTools.ltrim(other) == text) index];
	}

	function copy(fragment:RubyPrintedLines, at:Int, range:{first:Int, last:Int}):Void {
		for (index in range.first...range.last + 1) {
			var position = fragment.positions[index];
			if (position != null) {
				positions[at + index - range.first] = position;
				open[at + index - range.first] = false;
			}
		}
	}

	/** All lines, without the empty one that ends a file. **/
	function completeRange():{first:Int, last:Int} {
		var last = texts.length - 1;
		return {first: 0, last: last > 0 && texts[last] == "" ? last - 1 : last};
	}

	/** The first and the last line with a position. The lines around them can share a line with other text. **/
	function locatedRange():{first:Int, last:Int} {
		var first = 0;
		while (positions[first] == null) {
			first++;
		}
		var last = positions.length - 1;
		while (positions[last] == null) {
			last--;
		}
		return {first: first, last: last};
	}

	/** True when the located lines stand in `outer` from line `at`, all with the same extra indentation. **/
	function standsAt(outer:RubyPrintedLines, at:Int, range:{first:Int, last:Int}):Bool {
		var padding = outer.texts[at].length - texts[range.first].length;
		if (padding < 0) {
			return false;
		}
		for (index in range.first...range.last + 1) {
			var line = outer.texts[at + index - range.first];
			if (line.length != texts[index].length + padding
				|| !StringTools.endsWith(line, texts[index])
				|| StringTools.ltrim(line.substr(0, padding)) != "") {
				return false;
			}
		}
		return true;
	}
}
