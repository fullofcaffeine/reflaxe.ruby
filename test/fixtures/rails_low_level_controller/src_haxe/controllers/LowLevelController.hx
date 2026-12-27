package controllers;

import rails.action_controller.PermitSpec;
import rails.action_controller.Status;

// The controller calls that take names as Strings: a permit key that is known
// only at runtime, and a redirect by action name. App code uses
// `ParamsMacro.requirePermit` with model fields and route helpers, as in
// `examples/action_controller_params`. `test:action-controller-params` runs
// both actions in Rails.
@:railsController
class LowLevelController extends rails.action_controller.Base {
	static final lifecycle = [];

	public function dynamicPermit() {
		var dynamicName = "metadata";
		var dynamicAttrs = params().requireParam("todo").permit([PermitSpec.nested(dynamicName, [PermitSpec.field("source")])]);
		render({json: dynamicAttrs, status: Status.ok});
	}

	public function redirectByAction() {
		redirectToOptions({action: "index"});
	}

	// The runtime status name must reach Rails as a Symbol.
	public function redirectByActionStatus() {
		var statusName = "moved_permanently";
		redirectToOptions({action: "index", status: Status.named(statusName)});
	}

	public function index() {}
}
