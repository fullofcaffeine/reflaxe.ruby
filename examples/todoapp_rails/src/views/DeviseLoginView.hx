package views;

import rails.action_view.FlashMessages;
import app.auth.UserAuth;
import devisehx.hhx.AuthLinks;
import devisehx.hhx.DeviseFormFields;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

@:railsTemplate("devise/sessions/new")
class DeviseLoginView {
	public static function render():HtmlNode {
		return <main class="login-shell">
			<section class="login-hero card">
				<div class="login-copy">
					<span class="eyebrow">DeviseHx session</span>
					<h1>Sign in to the typed Rails board.</h1>
					<p>
						Devise owns Warden, password verification, sessions, and redirects.
						RailsHx owns the typed route helpers, HHX template, and guest flow
						that make the happy path pleasant to author.
					</p>
				</div>
				<div class="credential-card">
					<span>Seeded demo</span>
					<strong>owner@example.test</strong>
					<em>password123</em>
				</div>
			</section>

			<section class="login-panel card" aria-label="Login">
				<div>
					<span class="eyebrow">Rails-native login</span>
					<h2>Welcome back.</h2>
					<p>Use seeded credentials or enter through the guest workspace.</p>
				</div>
				<if ${FlashMessages.hasMessage()}>
					<div class=${"login-flash is-" + FlashMessages.kind()} role="alert" aria-live="assertive">
						<span>Session message</span>
						<p>${FlashMessages.message()}</p>
					</div>
				</if>
				<form_with url=${AuthLinks.sessionPath(UserAuth.scope)} scope="user" local class="login-form" ${TodoHooks.sessionAttr}>
					<div>
						<field_label name=${DeviseFormFields.email}>Email</field_label>
						<email_field name=${DeviseFormFields.email} autocomplete="email" placeholder="owner@example.test" autofocus required />
					</div>
					<div>
						<field_label name=${DeviseFormFields.password}>Password</field_label>
						<password_field name=${DeviseFormFields.password} autocomplete="current-password" placeholder="password123" required />
					</div>
					<submit type="submit">Log in</submit>
				</form_with>
				<div class="guest-entry">
					<span>Just touring?</span>
					<button_to url=${Routes.guestSignInPath()} method="post" class="auth-guest-form" ${TodoHooks.sessionAttr}>
						Continue as guest
					</button_to>
				</div>
			</section>
		</main>;
	}
}
