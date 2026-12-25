package shared;

/** One project of `GET /projects`. The server fills it, and the browser reads it. **/
typedef ProjectJson = {
	var id:Int;
	var title:String;
	var stage:Stage;
	var budget:Float;
	var ?dueOn:String;
	var ?openedAt:String;
	var isLate:Bool;
	var steps:Array<StepJson>;
	var tasks:Array<TaskJson>;
	var ?lead:{name:String, ?profile:{city:String}};
}

typedef StepJson = {
	var stepName:String;
	var isDone:Bool;
}

typedef TaskJson = {
	var name:String;
	var ?estimate:Float;
	var owner:PersonJson;
}

typedef PersonJson = {
	var name:String;
}

/** A page of projects. `counts` has the stages as its keys. **/
typedef ProjectPageJson = {
	var projects:Array<ProjectJson>;
	var total:Int;
	var counts:haxe.DynamicAccess<Int>;
}

/** The answer when a record is not valid. **/
typedef ErrorsJson = {
	var errors:Array<String>;
}
