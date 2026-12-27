package views;

import models.User;
import app.auth.UserAuth;
import devisehx.hhx.AuthLinks;
import rails.action_view.HtmlNode;
import routes.Routes;
import shared.TodoHooks;

@:railsTemplate("todos/_app_top_bar")
class AppTopBarView {
	public static function render(currentUser:User):HtmlNode {
		return <header class="app-topbar" aria-label="Todoapp session">
			<div class="brand-mark">
				<span class="brand-glyph">Hx</span>
				<span>
					<strong>RailsHx Todo</strong>
					<em>Devise session active</em>
				</span>
			</div>
			<nav class="topbar-actions" aria-label="Primary">
				<if ${currentUser.canManageUsers()}>
					<link_to url=${Routes.usersPath()} class="typed-route-link topbar-link">
						<span>Users</span>
					</link_to>
				</if>
				<link_to url=${TodoHooks.openWorkHref} class="typed-route-link topbar-link" ${TodoHooks.scrollAttr}>
					<span>Open work</span>
				</link_to>
			</nav>
			<div class="session-chip">
				<span class="avatar">${currentUser.initials()}</span>
				<span class="session-copy">
					<strong>${currentUser.name}</strong>
					<em>${currentUser.roleLabel()} · ${currentUser.email}</em>
				</span>
				<button_to url=${AuthLinks.signOutPath(UserAuth.scope)} method="delete" class="session-clear-form topbar-logout" ${TodoHooks.sessionAttr}>
					Log out
				</button_to>
			</div>
		</header>;
	}
}
