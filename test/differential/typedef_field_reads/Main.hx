// Differential fixture: reads and writes of typed structure fields, mostly after an enum pattern binds the structure. By default every one is
// reflective. With -D reflaxe_ruby_string_key_structures a structure that only an object literal can make is indexed as a String-key Hash; a
// structure that a class instance, a class or enum value, the hxruby runtime (iterator and key-value entry objects), or a Dynamic value can stand
// for stays reflective. The output must match the interpreter in both modes. Cases: required, optional, absent and null fields, nested
// structures, writes and compound writes, a function-typed field, a wider structure narrowed to a typedef, receivers that are calls, ternaries
// and array elements, a class instance and a class value passed structurally, array and map key-value loops, one evaluation of a receiver with
// an effect, a Json value typed as a structure, and a Dynamic read. A read through a null structure is left out: Haxe raises, the default read
// helper returns null, and test/fixtures/ruby_interop/structure_keys owns both answers. From haxe_ruby-d4ue.7.
typedef Draft = {
	var title:String;
	var priority:Int;
}

typedef Labelled = {
	var heading:String;
	@:optional var note:String;
	@:optional var weight:Null<Int>;
}

typedef Inner = {
	var amount:Int;
}

typedef Outer = {
	var name:String;
	var inner:Inner;
}

typedef Ops = {
	var step:Int->Int;
	var label:String;
}

/** Only `Located` can be a class instance: `Spot` has both of its fields. **/
typedef Located = {
	var lat:Int;
	var lon:Int;
}

/** Satisfies `Limits` through the static fields of a class value. **/
typedef Limits = {
	var lowest:Int;
	var highest:Int;
}

class Spot {
	public var lat:Int;
	public var lon:Int;

	public function new(lat:Int, lon:Int) {
		this.lat = lat;
		this.lon = lon;
	}
}

class Range {
	public static var lowest:Int = 1;
	public static var highest:Int = 9;
}

enum Result {
	Accepted(draft:Draft);
	Rejected(reason:String);
}

enum Payload {
	Labels(item:Labelled);
	Tree(outer:Outer);
	Place(at:Located);
	Bounds(limits:Limits);
	Operation(ops:Ops);
}

class Main {
	static var fetches = 0;
	static var shared:Draft = {title: "shared", priority: 0};

	/** A receiver with an effect: each write through it must call it once. **/
	static function fetch():Draft {
		fetches++;
		return shared;
	}

	static function ret<T>(value:T):T {
		return value;
	}

	static function accept(title:String, priority:Int):Result {
		return priority > 0 ? Accepted({title: title, priority: priority}) : Rejected("priority");
	}

	static function encode(result:Result):String {
		return switch (result) {
			case Accepted(draft) if (draft.priority > 2):
				'urgent ${draft.title}/${draft.priority}';
			case Accepted(draft):
				'{"title":"${draft.title}","priority":${draft.priority}}';
			case Rejected(reason):
				'rejected ' + reason;
		};
	}

	static function describe(payload:Payload):String {
		return switch (payload) {
			case Labels(item):
				var note = item.note == null ? "none" : item.note;
				var weight = item.weight == null ? -1 : item.weight;
				item.heading + " note=" + note + " weight=" + weight;
			case Tree(outer):
				outer.name + ":" + outer.inner.amount;
			case Place(at):
				"at " + at.lat + "," + at.lon;
			case Bounds(limits):
				"bounds " + limits.lowest + ".." + limits.highest;
			case Operation(ops):
				ops.label + "=" + ops.step(ret(4));
		};
	}

	static function bump(outer:Outer):Void {
		outer.inner.amount += ret(10);
		outer.inner.amount++;
		outer.name = outer.name + "!";
	}

	static function makeDraft(title:String):Draft {
		return {title: title, priority: ret(1)};
	}

	static function main() {
		Sys.println(encode(accept("ship", ret(1))));
		Sys.println(encode(accept("fix", ret(3))));
		Sys.println(encode(accept("none", ret(0))));

		Sys.println(describe(Labels({heading: "plain"})));
		Sys.println(describe(Labels({heading: "full", note: "n", weight: ret(5)})));
		Sys.println(describe(Labels({heading: "nulls", note: null, weight: null})));

		var outer:Outer = {name: "root", inner: {amount: ret(1)}};
		Sys.println(describe(Tree(outer)));
		bump(outer);
		Sys.println(describe(Tree(outer)));
		var stored = outer.inner.amount = ret(40);
		var previous = outer.inner.amount++;
		Sys.println("stored=" + stored + " previous=" + previous + " now=" + outer.inner.amount);

		Sys.println(describe(Place({lat: ret(1), lon: 2})));
		Sys.println(describe(Place(new Spot(ret(3), 4))));
		var spot = new Spot(5, 6);
		var located:Located = spot;
		located.lat = ret(50);
		Sys.println("spot " + spot.lat + " " + located.lon);

		Sys.println(describe(Bounds(Range)));
		Sys.println(describe(Bounds({lowest: ret(2), highest: 3})));

		var factor = ret(3);
		Sys.println(describe(Operation({step: n -> n * factor, label: "triple"})));

		var wide = {title: "wide", priority: ret(2), extra: true};
		var narrowed:Draft = wide;
		Sys.println(narrowed.title + " " + narrowed.priority + " " + wide.extra);

		var drafts:Array<Draft> = [makeDraft("a"), makeDraft("b")];
		drafts[1].priority = ret(7);
		var total = 0;
		for (draft in drafts) {
			total += draft.priority;
		}
		Sys.println("first=" + drafts[0].title + " total=" + total);
		Sys.println("call=" + makeDraft("made").title);
		var pick = ret(true);
		Sys.println("ternary=" + (pick ? drafts[0] : drafts[1]).title);

		var entries = [];
		for (index => draft in drafts) {
			entries.push(index + ":" + draft.title);
		}
		var byTitle = new Map<String, Int>();
		byTitle.set("only", ret(8));
		for (key => value in byTitle) {
			entries.push(key + "=" + value);
		}
		Sys.println(entries.join(" "));

		var parsed:Draft = haxe.Json.parse('{"title":"json","priority":4}');
		Sys.println(parsed.title + " " + (parsed.priority + 1));
		var loose:Dynamic = {title: "dyn", priority: 6};
		Sys.println(loose.title + " " + loose.priority);
		var looseObject:Dynamic = new Spot(7, 8);
		Sys.println("dynamic object " + looseObject.lat);

		var assigned = fetch().priority = ret(5);
		var before = fetch().priority++;
		var after = ++fetch().priority;
		fetch().priority += ret(10);
		fetch().title += "!";
		Sys.println("assigned="
			+ assigned
			+ " before="
			+ before
			+ " after="
			+ after
			+ " fetches="
			+ fetches
			+ " "
			+ shared.title
			+ "/"
			+ shared.priority);
	}
}
