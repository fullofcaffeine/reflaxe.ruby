package e2e_haxe;

import js.lib.Promise;
import rails.test.playwright.Playwright.PW;
import rails.test.playwright.Types.Page;
import reflaxe.js.Async;
import reflaxe.js.Async.await;
import shared.RoomHooks;

/** A message goes from the browser to the channel and back. Both sides use camelCase fields, and Rails uses snake_case keys. **/
class RoomBrowserSpec {
	static function main():Void {
		PW.testPage("the typed ActionCable client talks to its channel", Async.async(function(page:Page):Promise<Void> {
			await(page.goto("/rooms/haxe"));
			var status = page.locator(RoomHooks.selector(RoomHooks.STATUS));
			await(PW.see(status).toContainText("connected"));
			await(page.locator(RoomHooks.selector(RoomHooks.BUTTON)).click());
			await(PW.see(status).toContainText("Ada is typing in haxe"));
			return Promise.resolve(null);
		}));
	}
}
