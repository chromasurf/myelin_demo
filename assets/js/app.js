import { Socket } from "phoenix"
import { LiveSocket } from "phoenix_live_view"

const csrfToken = document
  .querySelector("meta[name='csrf-token']")
  .getAttribute("content")

const liveSocket = new LiveSocket("/live", Socket, {
  params: { _csrf_token: csrfToken }
})

liveSocket.connect()

// Not a convenience: myelin's prelude reads window.liveSocket to turn ctx.emit
// into a LiveView push (c_src/prelude.js:118-128). Without this assignment the
// script-to-application half of the bridge is silently a no-op, and the event
// log on this page would stay empty forever.
window.liveSocket = liveSocket
