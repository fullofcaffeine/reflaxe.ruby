import reflaxe.ruby.naming.RubyNaming;

class RubyNamingTestMain {
	static function main():Void {
		eq("local camel", RubyNaming.toLocalName("tempResult"), "temp_result");
		eq("local keyword", RubyNaming.toLocalName("class"), "class_");
		eq("local digit", RubyNaming.toLocalName("123abc"), "hx_123abc");
		eq("local this", RubyNaming.toLocalName("this"), "self");
		eq("method constructor", RubyNaming.toMethodName("new"), "initialize");
		eq("method keyword", RubyNaming.toMethodName("return"), "return_");
		eq("ivar self", RubyNaming.toIvarName("this"), "@self_");
		eq("constant camel", RubyNaming.toConstantName("http_client"), "HttpClient");
		eq("constant core", RubyNaming.toConstantName("class"), "Class_");
		eq("module path", RubyNaming.modulePath(["haxe", "io"]).join("."), "Haxe.Io");
		eq("file stem", RubyNaming.fileStem(["haxe", "io"], "BytesBuffer"), "haxe_io_bytes_buffer");
		eq("file name", RubyNaming.fileName("BytesBuffer"), "bytes_buffer");
		eq("file dir", RubyNaming.fileDir(["haxe", "io"]), "haxe/io");
		eq("backticks", RubyNaming.toLocalName("`end`"), "end_");
		eq("method edge underscores trimmed", RubyNaming.toMethodName("__fooBar_"), "foo_bar");
		eq("method edge underscores kept", RubyNaming.toMethodNameKeepingEdgeUnderscores("__fooBar_"), "__foo_bar_");
		eq("method without edge underscores", RubyNaming.toMethodNameKeepingEdgeUnderscores("fooBar"), "foo_bar");
		eq("constant core module", RubyNaming.toConstantName("Comparable"), "Comparable_");
		eq("constant core class", RubyNaming.toConstantName("Queue"), "Queue_");
		eq("constant stdlib", RubyNaming.toConstantName("URI"), "URI_");
		eq("constant runtime", RubyNaming.toConstantName("HXRuby"), "HXRuby_");
		eq("constant math stays", RubyNaming.toConstantName("Math"), "Math");
		eq("module path core", RubyNaming.modulePath(["app", "Process"]).join("."), "App.Process_");
		// Acronym and digit boundaries, then characters outside ASCII:
		// `toSnakeCase` lowers them and an identifier replaces them.
		eq("snake acronym", RubyNaming.toSnakeCase("getURL2Path"), "get_url2_path");
		eq("snake leading acronym", RubyNaming.toSnakeCase("HTTPServer"), "http_server");
		eq("snake non-ASCII", RubyNaming.toSnakeCase("ÉclairCase"), "éclair_case");
		eq("local non-ASCII", RubyNaming.toLocalName("naïveCase"), "na_ve_case");
		eq("constant non-ASCII", RubyNaming.toConstantName("café_bar"), "CafBar");
		// A second call is answered from the memo table and must not differ,
		// also after the tables are emptied.
		eq("local memo", RubyNaming.toLocalName("tempResult"), "temp_result");
		eq("method memo", RubyNaming.toMethodName("return"), "return_");
		eq("constant memo", RubyNaming.toConstantName("class"), "Class_");
		RubyNaming.resetMemo();
		eq("local after reset", RubyNaming.toLocalName("tempResult"), "temp_result");
		eq("separate tables", RubyNaming.toMethodName("end") + " " + RubyNaming.toConstantName("end"), "end_ End");
	}

	static function eq(label:String, actual:String, expected:String):Void {
		if (actual != expected) {
			throw label + ': expected "' + expected + '", got "' + actual + '"';
		}
	}
}
