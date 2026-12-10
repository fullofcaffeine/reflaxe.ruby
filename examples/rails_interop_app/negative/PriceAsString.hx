package negative;

import interop.LegacyPriceFormatter;

// Negative fixture: this file must not compile.
//
// Mistake: a price passed to the existing Ruby service as a String of dollars
// (`"12.99"`) where the service takes Integer cents.
// In plain Ruby: `LegacyPriceFormatter.call("12.99")` runs `"12.99".to_f / 100`
// and returns "$0.13". The page shows a wrong price, and nothing fails. Here
// the extern `LegacyPriceFormatter.call(cents:Int)` rejects the String.
// Checked by `npm run test:rails-interop`, which compiles this file and
// requires the error below at this file.
// Expected compile error: String should be Int
class PriceAsString {
	static function main() {
		Sys.println(LegacyPriceFormatter.call("12.99"));
	}
}
