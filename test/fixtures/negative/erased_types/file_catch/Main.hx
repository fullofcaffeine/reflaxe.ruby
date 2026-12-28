class Main {
	static function main() {
		try {
			throw "text";
		} catch (error:sys.io.File) {
			Sys.println(error);
		}
	}
}
