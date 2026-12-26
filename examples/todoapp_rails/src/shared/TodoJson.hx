package shared;

import models.Priority;

/**
	One todo of `GET /todos.json`. The controller sends this type, and the browser
	gets it from `TodoApi.open()`.
**/
typedef TodoJson = {
	var id:Int;
	var title:String;
	var priority:Priority;
	var priorityLabel:String;
	var user:{name:String};
}
