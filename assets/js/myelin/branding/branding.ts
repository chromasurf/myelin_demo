// branding — a corner badge with a label and a clock.
//
// Beta.
//
// The point of this script is not what it draws. It is the one script in the
// myelin world that goes through an asset pipeline instead of being written by
// hand, so it exercises every claim in myelin's README on the subject: bundled
// from three files, two of them TypeScript, emitted as a bare IIFE with no
// global name, styled by Tailwind with no preflight and a prefix, and loaded
// from a `build/` subdirectory named by a hand-written manifest.
//
// Configuration
//
//   label    text in the badge                          "myelin"
//   corner   bottom-right, bottom-left, top-right, top-left   "bottom-right"
//   clock    whether to show the time                    true
//
// Events
//
//   emits  branding:ready  {label, corner}  once the badge is in the document
//   listens  branding:refresh              redraws the clock and pulses the badge

import { createBadge } from "./badge"
import { formatTime } from "./clock"

const label = ctx.config("label", "myelin")
const corner = ctx.config("corner", "bottom-right")
const withClock = ctx.config("clock", true)

const badge = createBadge({ label, corner })

function tick(): void {
  badge.clock.textContent = withClock ? formatTime(new Date()) : ""
}

tick()
document.body.append(badge.root)

if (withClock) {
  window.setInterval(tick, 10_000)
}

// The clock alone is no proof of life — at anything but a minute's edge the
// redrawn text is the same text. The pulse is what makes the event visible.
// Remove-and-re-add with a forced reflow, so a refresh during the animation
// restarts the beat instead of being swallowed.
ctx.on("branding:refresh", () => {
  tick()
  badge.root.classList.remove("myelin-branding-refreshed")
  void badge.root.offsetWidth
  badge.root.classList.add("myelin-branding-refreshed")
})

// Announces to the other scripts and pushes into the LiveView, in one call. On
// the foreign page there is no LiveView, so the push half is a no-op — which is
// exactly what the harness page opposite this one is there to show.
ctx.emit("branding:ready", { label, corner })
