// `rails.action_cable.Consumer` uses the global `ActionCable`. The module of the
// importmap does not set it.
import * as ActionCable from "@rails/actioncable"

window.ActionCable = ActionCable
import("room/client")
