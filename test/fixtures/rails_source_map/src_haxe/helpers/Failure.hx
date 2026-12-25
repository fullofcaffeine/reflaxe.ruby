package helpers;

/** A plain class, which Rails loads from app/lib/railshx/generated. **/
class Failure {
	static final messages = ["helper" => "from a helper"];

	public static function stop(reason:String):String {
		var message = messages.get(reason);
		if (message == null) {
			return reason;
		}
		throw message; // raise:helper
	}
}
