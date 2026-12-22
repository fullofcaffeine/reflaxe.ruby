typedef Point = {
	var x:Int;
	var y:Int;
}

typedef Options = {
	@:optional var limit:Int;
	var count:Int;
}

/** Class that satisfies `Point` structurally, so a `Point` is not always a Hash. **/
class PointObject {
	public var x:Int = 1;
	public var y:Int = 2;

	public function new() {}
}

class PointHolder {
	public var point:Point = {x: 1, y: 1};
	public var options:Options = {count: 0};

	public function new() {}
}

/**
	Writes to a field of an anonymous structure must reach the stored value.

	An anonymous structure is a Ruby Hash, but RubyHx emitted `point.x = value`
	for writes, which raises NoMethodError. A structure type can also hold a class
	instance, so writes use the same `HXRuby.reflect_set_field` contract that
	reads use through the hxruby field readers: it stores into a Hash and calls the
	writer of an object.
**/
class AnonFieldCases {
	static var builds = 0;

	static function build():Point {
		builds++;
		return {x: 1, y: 2};
	}

	static function move(point:Point):Void {
		point.x = 42;
	}

	public static function run():Void {
		var point:Point = {x: 1, y: 2};
		point.x = 5;
		point.y += 1;
		point.x++;
		var old = point.y++;
		var now = --point.y;
		Sys.println('typed structure: x=${point.x} y=${point.y} old=$old now=$now');

		var inferred = {count: 1};
		inferred.count = 2;
		var assigned = inferred.count = inferred.count + 5;
		Sys.println('inferred structure: count=${inferred.count} assigned=$assigned');

		var options:Options = {count: 1};
		options.limit = 5;
		options.count = 7;
		Sys.println('optional field: limit=${options.limit} count=${options.count}');

		move(point);
		var object = new PointObject();
		move(object);
		Sys.println('through parameter: hash=${point.x} object=${object.x}');

		var nested = {inner: {value: 1}};
		nested.inner.value = 7;
		nested.inner.value += 1;
		var points:Array<Point> = [{x: 1, y: 2}];
		points[0].x = 8;
		points[0].y++;
		for (entry in points) {
			entry.x += 100;
		}
		Sys.println('nested and indexed: value=${nested.inner.value} x=${points[0].x} y=${points[0].y}');

		var holder = new PointHolder();
		holder.point.x = 6;
		holder.options.limit = 3;
		Sys.println('through object field: x=${holder.point.x} limit=${holder.options.limit}');

		// The receiver of `++` is evaluated one time.
		old = build().x++;
		Sys.println('postfix on call result: old=$old builds=$builds');

		// `Dynamic` is the subject here: its fields follow the same Hash contract.
		var loose:Dynamic = {n: 1};
		loose.n++;
		loose.n += 5;
		var looseOld:Dynamic = loose.n++;
		var looseNow:Dynamic = ++loose.n;
		var looseEnd:Dynamic = loose.n;
		Sys.println('dynamic field: old=$looseOld now=$looseNow n=$looseEnd');
	}
}
