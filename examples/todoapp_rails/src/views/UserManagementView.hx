package views;

import devisehx.hhx.DeviseFormFields;
import models.User;
import rails.action_view.FlashMessages;
import rails.action_view.HtmlNode;
import rails.action_view.Template;
import routes.Routes;
import shared.TodoHooks;

@:railsTemplate("users/index")
class UserManagementView {
	public static function render(users:Array<User>, openWork:Array<String>, currentUser:User, formUser:User):HtmlNode {
		return <main class="users-shell">
			<if ${FlashMessages.hasMessage()}>
				<div class=${"app-flash is-" + FlashMessages.kind()} role="status" aria-live="polite">
					<span>Session message</span>
					<p>${FlashMessages.message()}</p>
				</div>
			</if>
			<turbo_frame id=${TodoHooks.userFrameId} class=${TodoHooks.userFrameClass}>
				<div class="users-admin-board">
					<section class="users-page-hero">
						<div>
							<span class="eyebrow">Admin-only RailsHx user management</span>
							<h1>Typed users, ordinary Rails CRUD.</h1>
							<p>
								Only admins can reach this panel. The forms are HHX-authored, params
								are derived from typed model fields, and Rails receives normal
								resourceful controller actions.
							</p>
						</div>
						<link_to url=${Routes.todosPath()} text="Back to todo board" class="typed-route-link" data-turbo-frame="_top" />
					</section>

					<section class="user-create-card" aria-label="Create a user">
						<div>
							<span class="eyebrow">Create user</span>
							<h2>Invite a typed teammate.</h2>
							<p>Use a real Devise password here; the generated Rails controller permits those extra auth keys explicitly.</p>
						</div>
						<form_with model=${formUser} url=${Routes.usersPath()} local class="user-create-form" data-turbo-frame="_top">
							<partial template=${Template.of(UserErrorsView)} locals=${{user: formUser}} />
							<div>
								<field_label name=${User.f.name}>Name</field_label>
								<text_field name=${User.f.name} placeholder="Ada Lovelace" minlength="2" required />
							</div>
							<div>
								<field_label name=${User.f.email}>Email</field_label>
								<email_field name=${User.f.email} placeholder="ada@example.test" autocomplete="email" required />
							</div>
							<div>
								<field_label name=${User.f.role}>Role</field_label>
								<select name=${User.f.role} options=${User.roleOptions()} required />
							</div>
							<div>
								<field_label name=${DeviseFormFields.password}>Password</field_label>
								<password_field name=${DeviseFormFields.password} placeholder="password123" minlength="6" autocomplete="new-password" required />
							</div>
							<div>
								<field_label name=${DeviseFormFields.passwordConfirmation}>Confirm password</field_label>
								<password_field name=${DeviseFormFields.passwordConfirmation} placeholder="password123" minlength="6" autocomplete="new-password" required />
							</div>
							<submit type="submit">Create user</submit>
						</form_with>
					</section>

					<if ${openWork.length > 0}>
						<section class="user-create-card" aria-label="Open work">
							<div>
								<span class="eyebrow">Open work</span>
								<h2>Who has the most to do.</h2>
							</div>
							<ul class="open-work-list">
								<for ${line in openWork}>
									<li>${line}</li>
								</for>
							</ul>
						</section>
					</if>

					<section class="user-grid" aria-label="Manage users">
						<for ${user in users}>
							<article class=${currentUser.id == user.id ? "user-management-card is-current" : "user-management-card"}>
								<header class="user-card-heading">
									<span class="avatar">${user.initials()}</span>
									<div>
										<h2>${user.name}</h2>
										<p>${user.email}</p>
									</div>
									<span class="role-pill">${user.roleLabel()}</span>
								</header>
								<form_with model=${user} url=${Routes.userPath(user.id)} namespace=${"user_" + user.id} local class="user-card-form" data-turbo-frame="_top">
									<partial template=${Template.of(UserErrorsView)} locals=${{user: user}} />
									<div>
										<field_label name=${User.f.name}>Name</field_label>
										<text_field name=${User.f.name} required />
									</div>
									<div>
										<field_label name=${User.f.email}>Email</field_label>
										<email_field name=${User.f.email} autocomplete="email" required />
									</div>
									<div>
										<field_label name=${User.f.role}>Role</field_label>
										<select name=${User.f.role} options=${User.roleOptions()} required />
									</div>
									<submit type="submit">Save user</submit>
								</form_with>
								<if ${currentUser.id != user.id}>
									<form_with url=${Routes.userPath(user.id)} scope=${User.railsParamKey} method="delete" local class="user-delete-form" data-turbo-frame="_top">
										<submit type="submit">Remove user</submit>
									</form_with>
								</if>
							</article>
						</for>
					</section>
				</div>
			</turbo_frame>
		</main>;
	}
}
