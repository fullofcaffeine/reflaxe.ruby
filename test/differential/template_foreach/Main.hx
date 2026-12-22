/**
	`::foreach::` of haxe.Template asks an untyped value for `iterator`, and the
	untyped iterator for `hasNext`. The iterator of an Array is a Ruby object of
	the runtime, whose member is `has_next` (haxe_ruby-jlqg.96).
**/
class Main {
	static function main() {
		var rows = new haxe.Template("::foreach rows::<::name::=::count::>::end::");
		Sys.println(rows.execute({rows: [{name: "a", count: 1}, {name: "b", count: 2}]}));
		Sys.println(new haxe.Template("[::foreach items::(::__current__::)::end::]").execute({items: []}));
	}
}
