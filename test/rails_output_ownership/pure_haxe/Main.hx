// Pure Ruby fixture for the output containment boundary.
//
// It has no Rails metadata, so the compile runs without the RailsHx ownership
// check and writes plain Ruby files (`main.rb`, `run.rb`, std files) into the
// output root. `npm run test:rails-output-ownership` puts a symbolic link at
// `main.rb` and checks that the compile stops before it writes through the
// link.
class Main {
	static function main():Void {
		Sys.println("contained");
	}
}
