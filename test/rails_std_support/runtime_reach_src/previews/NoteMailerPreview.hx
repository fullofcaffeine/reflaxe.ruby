package previews;

import mailers.NoteMailer;
import rails.action_mailer.MessageDelivery;

/** The text of a null String and of Floats needs `HXRuby` in the preview file itself. **/
@:railsMailerPreview
class NoteMailerPreview extends rails.action_mailer.Preview {
	public function note():MessageDelivery {
		return NoteMailer.withParams({subject: label(null, [1.5, 2.0])}).note();
	}

	function label(name:Null<String>, parts:Array<Float>):String {
		return "note " + name + " " + parts.join("-") + " " + Std.string(parts);
	}
}
