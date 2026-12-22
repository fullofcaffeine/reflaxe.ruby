package support;

import rails.action_view.Template;
import rails.turbo.StreamName;
import rails.turbo.StreamTarget;
import rails.turbo.TurboStream;
import rails.turbo.TurboStreams;
import views.TripView;

class TripStreams {
	public static function append():TurboStream {
		return TurboStreams.append(StreamTarget.named("trips"), Template.of(TripView),
			{trip: {routeCity: "Lima", routeStops: [], routeEnd: {stopStreet: "Last"}}});
	}

	public static function broadcast():Void {
		TurboStreams.broadcastAppendTo(StreamName.named("trips"), StreamTarget.named("trips"), Template.of(TripView),
			{trip: {routeCity: "Lima", routeStops: [], routeEnd: {stopStreet: "Last"}}});
	}
}
