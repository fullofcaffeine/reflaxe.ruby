package shared;

/** The body of `POST /orders`. The browser sends it, and the server reads it. **/
typedef OrderRequest = {
	var customer:String;
	var stage:Stage;
	var lines:Array<OrderLine>;
	var express:Bool;
	var ?note:String;
	var ?address:{city:String, ?zip:String};
	var ?extras:haxe.DynamicAccess<Float>;
}

typedef OrderLine = {
	var sku:String;
	var count:Int;
	var ?labels:Array<String>;
}
