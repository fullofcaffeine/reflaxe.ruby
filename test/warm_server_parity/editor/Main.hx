import views.StopView;
import views.TripView;

// Rails fixture for the editor requests of the warm compile-server parity gate
// (scenario `editor` of `npm run test:warm-server-parity`).
class Main {
	static function main():Void {
		// A view class compiles to ERB and has no Ruby constant.
		var trip:Class<TripView> = null;
		var stop:Class<StopView> = null;
		Sys.println(trip == null && stop == null);
	}
}
