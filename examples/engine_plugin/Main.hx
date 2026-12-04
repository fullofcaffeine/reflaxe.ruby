import blog_engine.services.EngineGreeting;

// Compiler fixture: the engine-local output root.
//
// Demonstrates: `-D reflaxe_ruby_rails_output_root=engines/blog/app/haxe_gen`
// moves the generated Ruby and the `hxruby` runtime under an engine directory.
// It shows no Rails engine feature (no `Rails::Engine` class, no routes).
// A build that sets this define uses the legacy single-root layout. A build
// without it uses the Rails-native layout (`app/lib/railshx/generated`).
// Type safety: `EngineGreeting.message` takes a String.
// Try it: change `"host app"` to `42` -> Int should be String
// Checked by `npm run test:rails-engine` (`scripts/ci/rails-engine-smoke.js`),
// which also rejects an unsafe root such as `../bad`.
class Main {
	public static function main():Void {
		Sys.println(EngineGreeting.message("host app"));
	}
}
