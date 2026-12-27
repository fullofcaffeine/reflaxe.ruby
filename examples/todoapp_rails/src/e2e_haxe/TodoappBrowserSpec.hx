package e2e_haxe;

import js.lib.Promise;
import js.lib.RegExp;
import rails.test.playwright.Playwright.PW;
import rails.test.playwright.Types.Page;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.ChatRoomHooks;
import shared.TodoHooks;

class TodoappBrowserSpec {
	static function main():Void {
		PW.testPage("haxe-authored browser spec reuses typed RailsHx hooks", Async.async(function(page:Page):Promise<Void> {
			await(page.goto("/todos", {waitUntil: "domcontentloaded", timeout: 15000}));
			await(PW.see(page.locator(".login-shell")).toBeVisible());

			await(page.getByRole("button", {name: "Continue as guest"}).click());
			await(PW.see(page.locator(TodoHooks.classSelector(TodoHooks.shellClass))).toBeVisible());
			await(PW.see(page.locator(ChatRoomHooks.targetSelector())).toBeVisible());
			await(PW.see(page.locator(ChatRoomHooks.readySelector())).toBeVisible());
			await(PW.see(page.locator(TodoHooks.attrSelector(TodoHooks.flashAttr))).toHaveAttribute("hidden", ""));
			await(PW.see(page.locator(".session-chip")).toContainText("Guest Workspace"));
			if (!new RegExp("/todos$").test(page.url())) {
				throw 'Expected /todos URL, got ${page.url()}';
			}
			return Promise.resolve(null);
		}));
	}
}
