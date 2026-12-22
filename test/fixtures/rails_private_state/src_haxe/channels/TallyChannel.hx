package channels;

import rails.action_cable.Channel;
import rails.action_cable.Stream;

typedef TallyParams = {}

typedef TallyEvent = {
	var count:Int;
	var total:Int;
}

// Fixture: the instance variables of an ActionCable channel
// (haxe_ruby-fj0j.43).
//
// ActionCable runs every public instance method of a channel as an action that
// a client can `perform`, and the compiler declares each instance variable
// with `attr_accessor`. The private variable `count` is declared below the
// Ruby `private` line, so a client `perform("count=", ...)` no longer replaces
// it with the client's data. `total` is public with a private writer, so
// `attr_reader :total` stays public and `attr_writer :total` is private.
//
// The actions use `self.count`, which Ruby allows for a private accessor. The
// private method `sameCount` and the static method `copyCount` reach the
// variable on another channel object, which Haxe allows in the class: the
// compiler lowers those accesses to `other.__send__(:count)` and
// `to.__send__(:count=, ...)`.

@:railsChannel
class TallyChannel extends Channel<TallyParams, TallyEvent> {
	var count:Int;

	public var total(default, null):Int;

	public function subscribed():Void {
		count = 0;
		total = 0;
		streamFrom(Stream.named("tally"));
	}

	public function bump():Void {
		count += 1;
		total++;
		var event = () -> {count: count, total: total};
		transmit(event());
	}

	public static function copyCount(from:TallyChannel, to:TallyChannel):Bool {
		to.count = from.count;
		return to.sameCount(from);
	}

	function sameCount(other:TallyChannel):Bool {
		return other.count == count;
	}
}
