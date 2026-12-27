import rails.action_mailer.MessageDelivery;
import rails.action_view.HtmlNode;
import rails.macros.MailerDsl.*;

typedef HelloLocals = {
	var name:String;
	var role:String;
}

@:railsTemplate("note_mailer/hello")
@:railsTemplateAst("render")
class HelloHtmlView {
	public static function render(locals:HelloLocals):HtmlNode {
		return <p>${locals.name} ${locals.role}</p>;
	}
}

@:railsTemplate("note_mailer/hello.text.erb")
@:railsTemplateAst("render")
class HelloTextView {
	// @formatter:off
	public static function render(name:String):HtmlNode {
		return <>Hello ${name}</>;
	}
	// @formatter:on
}

@:railsMailer
class NoteMailer extends rails.action_mailer.Base {
	public function hello():MessageDelivery {
		return mailViews({to: "reader@example.test"}, {html: HelloHtmlView, text: HelloTextView}, {name: "Ada", role: "Admin", rol: "x"});
	}
}

class Main {
	static function main() {
		trace(NoteMailer != null);
	}
}
