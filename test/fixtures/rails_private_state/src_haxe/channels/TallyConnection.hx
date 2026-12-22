package channels;

import rails.action_cable.Connection;
import rails.action_cable.ConnectionIdentifier;
import rails.action_cable.ConnectionParam;
import rails.macros.CableConnectionDsl.*;

// Fixture: the instance variables of an ActionCable connection
// (haxe_ruby-fj0j.43).
//
// ActionCable runs no connection method by name for a client, so a connection
// keeps the public `attr_accessor :token` of earlier releases (1.x: Ruby
// callers may use it). Under the opt-in -D reflaxe_ruby_private_members the
// accessor is below the Ruby `private` line. `connect` reads and writes `token`
// on `self` in both forms, and stays public, because ActionCable calls it only
// when `respond_to?(:connect)` is true.
@:railsCableConnection
class TallyConnection extends Connection {
	public static final currentTally:ConnectionIdentifier<String> = ConnectionIdentifier.named("currentTally");
	public static final tokenParam:ConnectionParam<String> = ConnectionParam.named("token");

	static final identifiers = {
		identifiedBy(currentTally);
	};

	var token:String;

	public function connect():Void {
		token = requestParam(tokenParam);
		if (token == "reject") {
			rejectUnauthorizedConnection();
			return;
		}
		assign(currentTally, "tally:" + token);
	}
}
