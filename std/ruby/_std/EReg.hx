package;

import ruby.MatchData as RubyMatchData;
import ruby.Regexp as RubyRegexp;

/**
	Ruby `Regexp` backed implementation of Haxe `EReg`.

	Ruby and Haxe differ most visibly in replacement syntax: Ruby expands
	`\1`, while Haxe expands `$1` and treats `$$` as a literal dollar. The
	replacement path is kept here so constructor-created and `~/.../` regexes
	share the same Haxe-facing contract.

	This remains a semantic adapter rather than an alias for `ruby.Regexp`:
	EReg owns stateful match accessors, `matchSub`, and `g` behavior. Only native
	escaping and the internal `MatchData` value use the public typed facades,
	because those contracts match exactly without changing portable behavior.
**/
class EReg {
	final pattern:String;
	final options:String;
	final global:Bool;

	public function new(pattern:String, options:String) {
		this.pattern = pattern;
		this.options = options;
		this.global = options.indexOf("g") != -1;
		var source = options.indexOf("m") == -1 ? stringAnchors(pattern) : pattern;
		untyped __ruby__("(flags = 0; flags |= Regexp::IGNORECASE if {1}.include?('i'); flags |= Regexp::MULTILINE if {1}.include?('s'); @native_regex = Regexp.new({0}, flags); @match = nil; @last_string = nil; @last_offset = 0; nil)",
			source, options);
	}

	public function match(s:String):Bool {
		return untyped __ruby__("(@last_string = {0}; @last_offset = 0; @match = @native_regex.match({0}); !@match.nil?)", s);
	}

	public function matched(n:Int):String {
		return untyped __ruby__("@match[{0}]", n);
	}

	public function matchedLeft():String {
		return untyped __ruby__("{0}[0...(@last_offset + @match.begin(0))].to_s", untyped __ruby__("@last_string"));
	}

	public function matchedRight():String {
		return untyped __ruby__("{0}[(@last_offset + @match.end(0))..].to_s", untyped __ruby__("@last_string"));
	}

	public function matchedPos():{pos:Int, len:Int} {
		return {
			pos: untyped __ruby__("@last_offset + @match.begin(0)"),
			len: untyped __ruby__("@match.end(0) - @match.begin(0)")
		};
	}

	/**
		Matches inside `s` from `pos`, looking at no more than `len` characters.

		The search starts at `pos` in the real string instead of in a copy cut at
		`pos`. `^` and a look-behind therefore still see the text before `pos`, as
		they do on the Haxe interpreter: `~/^abc/.matchSub("abcabc", 3)` is false.
		A given `len` hides the text after `pos + len`, so `$` can match there.
	**/
	public function matchSub(s:String, pos:Int, len:Int = -1):Bool {
		return
			untyped __ruby__("(subject = ({2}.nil? || {2} < 0 ? {0} : {0}[0, {1} + {2}]); @last_string = {0}; @last_offset = 0; @match = subject.nil? ? nil : @native_regex.match(subject, {1}); !@match.nil?)",
			s, pos, len);
	}

	/**
		Splits `s` around the matches: the first one, or all with the `g` flag.

		The scan is the one Haxe's generic `EReg.map` defines: search from the
		current offset; after an empty match step over one character so the scan
		always advances; never search at the end of the string. All positions are
		byte offsets (`byteindex`, `byteoffset`, `byteslice`), which Ruby answers
		without counting characters, so the whole split is linear.

		Matches that consume text behave the same on every Haxe target. Fields
		around an empty match are not portable between targets, so this target
		keeps two rules: the skipped character stays in the next field (joining
		the fields with the matched texts always rebuilds `s`), and an empty match
		adds exactly one boundary. The Haxe interpreter differs in both:
		`~//g.split("ab")` is `["", "a", ""]` there (the last character is lost)
		and `["", "a", "b"]` here; `~/(?=n)/g.split("banana")` is
		`["ba", "", "na", "", "na"]` there and `["ba", "na", "na"]` here, which is
		also the JavaScript result.
	**/
	public function split(s:String):Array<String> {
		return
			cast untyped __ruby__("(begin parts = []; string = {0}; limit = string.bytesize; search = 0; copy = 0; while search < limit; break if string.byteindex(@native_regex, search).nil?; start, finish = Regexp.last_match.byteoffset(0); parts << string.byteslice(copy, start - copy); if finish == start; copy = start; search = start + (start < limit ? string.byteslice(start, 8)[0].bytesize : 1); else; copy = finish; search = finish; end; break unless @global; end; parts << string.byteslice(copy, limit - copy); parts end)",
			s);
	}

	public function replace(s:String, by:String):String {
		var limit = global ? null : 1;
		return
			untyped __ruby__("(begin count = 0; {0}.gsub(@native_regex) do |match_text| match = Regexp.last_match; if !{2}.nil? && count >= {2}; match_text; else count += 1; EReg.expand_replacement({1}, match); end end end)",
			s, by, limit);
	}

	/**
		Replaces the first match, or all with the `g` flag, by the callback result.

		This is Haxe's generic `EReg.map` scan (see `split`) on byte offsets, so it
		is linear. Before each callback the match state is updated, so `matched`,
		`matchedLeft`, `matchedRight` and `matchedPos` describe the current match
		relative to the whole of `s`.
	**/
	public function map(s:String, f:EReg->String):String {
		return
			untyped __ruby__("(begin out = +''; string = {0}; limit = string.bytesize; search = 0; copy = 0; while search < limit; break if string.byteindex(@native_regex, search).nil?; match = Regexp.last_match; start, finish = match.byteoffset(0); out << string.byteslice(copy, start - copy); @last_string = string; @last_offset = 0; @match = match; out << {1}.call(self).to_s; if finish == start; copy = start; search = start + (start < limit ? string.byteslice(start, 8)[0].bytesize : 1); else; copy = finish; search = finish; end; break unless @global; end; out << string.byteslice(copy, limit - copy); out end)",
			s, f);
	}

	public static function escape(s:String):String {
		return RubyRegexp.escape(s);
	}

	/**
		Rewrites `^` and `$` for a pattern without the Haxe `m` flag.

		Ruby's `^` and `$` match at every line of the subject. Haxe's match only at
		the string bounds unless `m` is given, so `~/^b$/.match("a\nb\nc")` is
		false. Ruby spells those bounds `\A` and `\Z`; `\Z`, like Haxe's `$`, also
		matches before one final newline. With `m` the pattern is used unchanged,
		because the Ruby default is already the Haxe multi-line meaning.

		One left-to-right scan takes an escape pair (`\^`, `\$`, `\\`) or a whole
		character class (`[^a]`, `[$^]`, `[[:alpha:]$]`) as a single token and
		leaves it alone, so only a real anchor is replaced. A `]` that opens a class
		(`[]x]`) gets a backslash, because Ruby warns about the bare form.
	**/
	static function stringAnchors(pattern:String):String {
		return
			untyped __ruby__("(begin {0}.gsub(/\\\\.|\\[\\^?\\]?(?:\\\\.|\\[:\\^?\\w+:\\]|[^\\]\\\\])*\\]|\\^|\\$/m) do |token| if token == '^'; '\\\\A'; elsif token == '$'; '\\\\Z'; elsif token.start_with?('['); token.sub(/\\A(\\[\\^?)\\]/) do Regexp.last_match(1) + '\\\\]' end; else; token; end end end)",
			pattern);
	}

	/** Keeps the unsafe raw seam local while proving the native carrier's shape. **/
	static function expandReplacement(by:String, match:RubyMatchData):String {
		return
			untyped __ruby__("(begin out = +''; index = 0; replacement = {0}.to_s; while index < replacement.length; char = replacement[index]; if char == '$' && index + 1 < replacement.length; next_char = replacement[index + 1]; if next_char == '$'; out << '$'; index += 2; next; elsif next_char >= '1' && next_char <= '9'; value = {1}[next_char.to_i]; out << value.to_s unless value.nil?; index += 2; next; end; end; out << char; index += 1; end; out end)",
			by, match);
	}
}
