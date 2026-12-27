package mailers;

import rails.action_mailer.MessageDelivery;
import rails.active_record.RecordNotFound;
import rails.active_support.Callbacks;
import rails.macros.MailerDsl.*;
import views.AlertHtmlView;
import views.AlertTextView;

typedef AlertMailerParams = {
	var email:String;
	var account:String;
}

/** Raised by `refused`, to show an exception class of the app. **/
class AlertRefused extends haxe.Exception {}

// Fixture for the delivery callbacks, `rescueFrom`, the computed `defaults`,
// and `mailViews` (haxe_ruby-5ef1.50). `npm run test:action-mailer` runs this
// mailer in Rails, and `npm run test:negative -- rails_mailers` owns the
// declarations that must not compile.

@:railsMailer
@:railsMailerParams(AlertMailerParams)
class AlertMailer extends rails.action_mailer.Base {
	/** What the callbacks did, for the Rails test. **/
	public static final events:Array<String> = [];

	static final lifecycle = {
		defaults({from: accountAddress, replyTo: "support@example.test"});
		beforeDeliver(stopBlocked);
		afterDeliver(recordDelivery);
		aroundDeliver(timeDelivery);
		rescueFrom(RecordNotFound, recordMissing);
		rescueFrom(AlertRefused, recordRefusal);
		rescueFromNamed("Net::ReadTimeout", recordTimeout);
	};

	public function warn():MessageDelivery {
		return mailViews({to: param(p.email), subject: "Alert"}, {html: AlertHtmlView, text: AlertTextView}, {
			account: param(p.account),
			action: actionName()
		});
	}

	public function plain():MessageDelivery {
		return mailViews({to: param(p.email), from: "plain@example.test", subject: "Plain"}, {text: AlertTextView}, {account: param(p.account)});
	}

	public function refused():MessageDelivery {
		throw new AlertRefused("no alerts for " + param(p.account));
	}

	function accountAddress():String {
		return param(p.account) + "@example.test";
	}

	function stopBlocked():Void {
		var to = message().to();
		if (to != null && to.contains("blocked@example.test")) {
			events.push("blocked");
			Callbacks.abort();
		}
	}

	function recordDelivery():Void {
		events.push("sent " + actionName());
	}

	@:rubyBlockArg
	function timeDelivery(delivery:Void->Void):Void {
		events.push("start");
		delivery();
		events.push("end");
	}

	function recordMissing(error:RecordNotFound):Void {
		events.push("missing " + error.message());
	}

	function recordRefusal(error:AlertRefused):Void {
		events.push("refused " + error.message);
	}

	function recordTimeout():Void {
		events.push("timeout");
	}
}
