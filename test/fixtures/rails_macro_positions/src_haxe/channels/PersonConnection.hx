package channels;

import rails.action_cable.Connection;
import rails.action_cable.ConnectionIdentifier;
import rails.macros.CableConnectionDsl.*;

typedef Person = {
	var id:Int;
}

@:railsCableConnection
class PersonConnection extends Connection {
	public static final person:ConnectionIdentifier<Person> = ConnectionIdentifier.named("person");

	static final identifiers = {
		identifiedBy(person);
	};

	public function connect():Void {
		assign(person, {id: 42});
	}
}
