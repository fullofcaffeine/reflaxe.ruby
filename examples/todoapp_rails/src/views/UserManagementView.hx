package views;

import controllers.UsersController.UserIndexLocals;
import devisehx.hhx.DeviseErrors;
import devisehx.hhx.DeviseFormFields;
import models.Role;
import models.User;
import rails.action_view.FlashMessages;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

// Typed user management page.
//
// Demonstrates: a second HHX page that can render both as a full Rails page and
// as the matching response body for the todo board's `<turbo_frame>`.
// Type safety: `UserIndexLocals` carries an admin `currentUser` and the
// `users:Array<User>` loop; `formUser` carries ActiveModel/Devise validation
// errors back into HHX after a failed create; after a failed update the
// controller puts the rejected record into `users`, so that user's card shows
// its own error summary and the submitted values. The create form and each
// card are bound with `model=`, so Rails fills the inputs from the record and
// the param scope comes from the `User` type. The fields use `User.f.*`,
// typed select option records, DeviseFormFields for transient password params,
// and `Routes.userPath(user.id)` instead of hand-written Rails names.
// Repeated forms: each card sets the Rails option `namespace=`. Rails puts it
// before every input id and label `for`, so the ids stay unique on the page
// (`user_7_user_name`). Rails sends PATCH because the record is stored.
// IntelliSense: editors should complete user fields, `TodoHooks.userFrameId`,
// `Routes.userPath`, and Rails HHX form tags.
// Ruby/Rails output: `users/index.html.erb` containing a normal
// `<turbo-frame id="railshx-user-frame">` and resourceful `form_with` output
// that Turbo can extract into the todo board.
@:railsTemplate("users/index")
@:railsTemplateAst("render")
class UserManagementView {
	public static function render(locals:UserIndexLocals):HtmlNode {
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
						<form_with model=${locals.formUser} url=${Routes.usersPath()} local class="user-create-form" data-turbo-frame="_top">
							<if ${DeviseErrors.hasAny(locals.formUser)}>
								<div class="error-summary" role="alert" aria-live="assertive">
									<span>Review user details</span>
									<ul>
										<for ${message in DeviseErrors.fullMessages(locals.formUser)}>
											<li>${message}</li>
										</for>
									</ul>
								</div>
							</if>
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
								<select name=${User.f.role} options=${[
									{label: "Member", value: Role.Member.toString()},
									{label: "Maintainer", value: Role.Maintainer.toString()},
									{label: "Admin", value: Role.Admin.toString()},
									{label: "Guest", value: Role.Guest.toString()}
								]} required />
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

					<section class="user-grid" aria-label="Manage users">
						<for ${user in locals.users}>
							<article class=${locals.currentUser.id == user.id ? "user-management-card is-current" : "user-management-card"}>
								<header class="user-card-heading">
									<span class="avatar">${user.initials()}</span>
									<div>
										<h2>${user.name}</h2>
										<p>${user.email}</p>
									</div>
									<span class="role-pill">${user.roleLabel()}</span>
								</header>
								<form_with model=${user} url=${Routes.userPath(user.id)} namespace=${"user_" + user.id} local class="user-card-form" data-turbo-frame="_top">
									<if ${DeviseErrors.hasAny(user)}>
										<div class="error-summary" role="alert" aria-live="assertive">
											<span>Review user details</span>
											<ul>
												<for ${message in DeviseErrors.fullMessages(user)}>
													<li>${message}</li>
												</for>
											</ul>
										</div>
									</if>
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
										<select name=${User.f.role} options=${[
											{label: "Member", value: Role.Member.toString()},
											{label: "Maintainer", value: Role.Maintainer.toString()},
											{label: "Admin", value: Role.Admin.toString()},
											{label: "Guest", value: Role.Guest.toString()}
										]} required />
									</div>
									<submit type="submit">Save user</submit>
								</form_with>
								<if ${locals.currentUser.id != user.id}>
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
