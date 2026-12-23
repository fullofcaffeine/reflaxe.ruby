// A static initializer reaches a later class only through an interface (`Impl.label` names `Yard`)
// or an override (`Fancy.label` names `Zoo`). Ruby raised NameError, because the search for the
// load order follows static types (bead haxe_ruby-jlqg.44). hx_loader.rb registers both classes.
class Main {
	static function main() {
		Sys.println(Alpha.text + " " + Alpha.over);
	}
}
