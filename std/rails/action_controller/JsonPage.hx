package rails.action_controller;

/** A one-based page of JSON values. A browser can use this type without the Rails model. **/
typedef JsonPage<T> = {
	final items:Array<T>;
	final page:Int;
	final perPage:Int;
	final hasNext:Bool;
}
