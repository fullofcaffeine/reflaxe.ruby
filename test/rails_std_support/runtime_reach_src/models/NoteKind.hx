package models;

/** Runtime data with a payload. An enum file holds constructors only, so no Haxe expression can put an `HXRuby` call in it. **/
enum NoteKind {
	Plain;
	Named(label:String, ?parts:Array<Float>);
}
