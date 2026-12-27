package shop;

enum Color {
	Red;
	Rgb(r:Int, g:Int, b:Int);
	Named(name:String, ?base:Color);
	Class(value:Int);
}
