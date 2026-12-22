package mailers;

import rails.action_view.Template;
import rails.macros.MailerMacro;
import views.TripPageView;

@:railsMailer
class TripMailer extends rails.action_mailer.Base {
	public function itinerary():Void {
		MailerMacro.mailHtml(this, {to: "a@example.test", from: "b@example.test", subject: "Trip"}, Template.of(TripPageView),
			{trip: {routeCity: "Lima", routeStops: [], routeEnd: {stopStreet: "Last"}}});
	}
}
