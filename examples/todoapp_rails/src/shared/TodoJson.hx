package shared;

import models.Priority;

/**
	One todo of `GET /todos.json`. A Haxe client can read the response with this
	type too: `var todos:Array<TodoJson> = haxe.Json.parse(text)`.
**/
typedef TodoJson = {
	var id:Int;
	var title:String;
	var priority:Priority;
	var priorityLabel:String;
	var user:{name:String};
}
