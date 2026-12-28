class Main {
	static function main() {
		try {
			throw "text";
		} catch (error:Marker) {
			Sys.println(error);
		}
	}
}
