import models.Todo;
import rails.test.RequestParams;

class BadRequestParamsTest {
	public static function build():Dynamic {
		return RequestParams.model(Todo.railsParamKey, {missing: "nope"});
	}
}

class Main {
	static function main() {}
}
