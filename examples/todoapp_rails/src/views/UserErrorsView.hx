package views;

import devisehx.hhx.DeviseErrors;
import models.User;
import rails.action_view.HtmlNode;

@:railsTemplate("users/_errors")
class UserErrorsView {
	public static function render(user:User):HtmlNode {
		return <if ${DeviseErrors.hasAny(user)}>
			<div class="error-summary" role="alert" aria-live="assertive">
				<span>Review user details</span>
				<ul>
					<for ${message in DeviseErrors.fullMessages(user)}>
						<li>${message}</li>
					</for>
				</ul>
			</div>
		</if>;
	}
}
