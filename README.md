# myelin demo

Test firmware for [myelin](../myelin), on the
[Seeed reTerminal DM](https://wiki.seeedstudio.com/reterminal-dm/).

myelin is tested thoroughly on every level that can be reached without hardware:
C unit tests for the parsing and configuration layers, `node --test` for the
prelude, `mix test` for the Elixir wrapper, and `mix myelin.harness` as a browser
stand-in. Two things nothing had ever exercised, and both are documented at
length:

1. **The device path.** `libmyelin.so` cross-compiled against a Nerves system's
   WPE headers, `dlopen`ed by Cog, scripts injected into a real LiveView, on a
   real touch panel.
2. **The asset pipeline** (myelin's README, *Building scripts with the asset
   pipeline*). esbuild `--format=iife` with no `--global-name`, Tailwind without
   preflight and with a prefix, output into `build/` beside a hand-written
   manifest, deliberately not under `priv/static` because of `phx.digest`. All
   thirteen scripts in myelin are hand-written; none of that had ever been built.

This project closes both. It is a harness, not a showcase: every part of the page
exists to make one claim falsifiable.

## Layout

| | |
|---|---|
| `:4000` | Phoenix + LiveView, a **trusted** origin — the harness |
| `:4001` | a bare `Plug.Router`, **not** trusted — the canary |
| `assets/js/myelin/branding/` | a script built by the asset pipeline (TypeScript + esbuild + Tailwind) |
| `priv/myelin/branding/` | its hand-written manifest, and the gitignored `build/` beside it |
| `lib/myelin_demo/kiosk.ex` | Cog on KMS/DRM, and `restart_cog/0` |
| `lib/myelin_demo_web/components/ui.ex` | the Chromasurf UI kit, scaled for touch |

Scripts are switched from the page: a tap writes `Application.put_env(:myelin,
:scripts, …)` and restarts Cog, because myelin reads manifests and configuration
once when the web process starts. That limitation is the reason this page exists
in the shape it does.

### Design

Tokens come from [`chromasurf/design`](../../design); the layout follows the
GitButler shape that design system takes as its reference. Three lanes, each one
concern:

| lane | what it is |
|---|---|
| `scripts` | the switch list — a checkbox, the name over its description, a quiet note at the end |
| `events` | a stack rail: one node per `ctx.emit`, newest first |
| `handed to cog` | the input fields, the settings, and `MYELIN_PATH` as it will be passed |

Four departures from the kit, all for the same reason — this is a tool on a
panel in a workshop, not a product page:

- **No web fonts.** The workbench loads Inter, Manrope and JetBrains Mono from a
  CDN. A kiosk has no network, and Inter in particular is the single most
  recognisable marker of a generated interface. System stacks instead: SF on the
  Mac, Liberation on the panel. `document.fonts` is empty and stays that way.

- **Mono is for machine text only** — paths, payloads, event names. Not labels,
  titles or buttons. UI set in mono reads as terminal output rather than as
  something you operate, which is also why GitButler keeps mono to source and
  logs.

- **Colour means something or it is grey.** Status colours stay: a failed thing
  being red is information. Buttons, list state and markers are neutral. What
  went: a coloured badge on every row, an icon standing in for every heading, a
  caps label over every section, a border around every card, a subtitle
  explaining what the control above it obviously does. Those are the defaults
  that make an interface look generated, and they were all in here.

- **Hit targets are 44 px**, with no smaller size available — a `:sm` variant is
  how the footer buttons quietly ended up at 32. `hover:` never carries state on
  its own: a finger leaves no cursor, and a `:hover` left standing after a tap
  reads as "still selected".

Every text element is measured against WCAG AA on each change (57 currently, all
passing) and every interactive element against the 44 px floor. The page is laid
out for 1280×800 and never scrolls; lanes that grow scroll inside themselves.

The foreign page on `:4001` is exempt from all of this. Its whole purpose is that
browser defaults stay browser defaults — styling it would make the preflight
check meaningless.

## Running it

The host needs Erlang/OTP 29 and Elixir 1.20 — the target system ships OTP 29 and
Nerves requires the two to match. `.tool-versions` pins both.

```bash
mix setup                  # deps.get + assets.setup + assets.build
mix test
iex -S mix phx.server      # → http://localhost:4000
```

`mix setup` matters. Two bundles are built here — the page's and the script's —
and without them the page has no stylesheet and no LiveSocket, so every button on
it is dead. The endpoint's watchers build both on `phx.server` and keep rebuilding
them, so editing `branding.ts` re-bundles the script immediately. If the assets are
missing anyway, the page says so in a banner styled with inline colours, because
by then its own stylesheet is a 404 too.

### Scripts run on the device

Worth saying plainly, because a first look at the page on a laptop suggests
something is broken: **the onscreen keyboard, the screensaver and the branding
badge do not appear there.** myelin's loader is a WPE WebKit web process
extension — cross-compiled against a Nerves system's headers and `dlopen`ed by
Cog — and on `MIX_TARGET=host` neither exists. `Myelin.available?/0` is false and
`browser_args/0` returns `[]` rather than pointing Cog at a directory that is not
there. The page says as much in a notice.

Testing happens on the device. What the host is for is building and the test
suite: `mix assets.build`, `mix test`, `mix firmware`.

### On the device

```bash
export MIX_TARGET=reterminal_dm_cm4
mix deps.get
mix firmware
mix burn                   # or upload over ssh
```

The assets are built by a release step, not by hand: `mix firmware` cannot be
wrapped in an alias because Nerves' own task is called that.

Then, over SSH:

```elixir
MyelinDemo.status()          # everything the firmware handed to Cog
MyelinDemo.scripts()         # what is on the search path, and what is switched on
MyelinDemo.script("statusbar", true)
MyelinDemo.events()          # what scripts have pushed
RingLogger.next()            # Cog's stdout, including myelin's own logging
```

`G_MESSAGES_DEBUG=myelin` is set from the start, so `RingLogger` carries myelin's
account of which manifests it found and which scripts it injected. No
`myelin-DEBUG` lines at all means the `.so` was never loaded — check
`--web-extensions-dir` rather than the script.

The remote inspector is on `http://<device>:9222`. Scripts appear under
`myelin:///<id>/<file>` in its Sources panel.

## What to look at

**On `:4000`.** Tap a text field and the keyboard should slide in with the German
layout; tap a number field and it should be a keypad instead. Leave it alone for
thirty seconds and the screensaver should drift in — the tap that wakes it is
swallowed whole, so nothing underneath it fires. Whatever a script announces
appears in the event log, which lives outside the LiveView process so it survives
the reconnect after a Cog restart.

**On `:4001`.** This page's entire purpose is how it looks. Headings and margins
must still look like browser defaults — if Tailwind's reset had made it into the
injected stylesheet, they would not. Its own `.flex` and `.p-4`, defined there to
mean something quite unlike Tailwind's, must still mean it. And the page asks in
its `<head>` for the keyboard to be switched off and the screensaver to fire after
one second: both must be ignored, because the origin is not trusted. That last
one is the browser-side half of `test_untrusted_page_cannot_disable` in myelin's
`test/c/test_config.c`.

## The clock

Three of the scripts show the time — `screensaver`, `statusbar` and `branding` —
and all three read `new Date()` inside Cog. Two things have to be right for that to
say what a wall clock says, and this project does both:

**The system clock.** `MyelinDemo.Application.sync_clock_from_rtc/1` runs one
`hwclock --hctosys --utc` before the supervision tree comes up, so a device that
boots without a network still starts from the DM's battery-backed PCF8563W rather
than from whenever the firmware was built. After that `nerves_time` takes over over
NTP. Both keep the clock in **UTC** — that is the convention, not a bug.

**The displayed zone.** `TZ` in `MyelinDemo.Kiosk.cog_env/0`, as a POSIX string
(`CET-1CEST,M3.5.0,M10.5.0/3`) because the system image carries no tzdata and
therefore has no `Europe/Berlin` to look up. Without it every clock on the panel is
an hour or two slow, which is how this was found. For a device somewhere else:

```elixir
config :myelin_demo, timezone: "GMT0BST,M3.5.0/1,M10.5.0"
```

Note the RTC is only ever read, never written. If a device runs for months on NTP
its RTC will drift, and the first minutes of the next network-less boot will show
it until NTP catches up.

## Two things that will bite

**The `.so` lands in myelin's source tree.** Mix symlinks
`_build/…/lib/myelin/priv` to `libraries/myelin/priv`, so a cross build writes
`libmyelin.so` into myelin's own (gitignored) `priv/webext/`. After a target build
`Myelin.available?/0` reports true on the host and points at an aarch64 object.
Before going back to host work:

```bash
rm -rf ../myelin/priv/webext
```

`test/myelin_demo/kiosk_test.exs` fails with an explicit message when this
happens, rather than quietly asserting nothing.

**A Cog restart tears down the page that asked for it.** Expected: the LiveView
reconnects, and because the script state lives in the application environment
rather than in assigns, it is still there afterwards.

## Findings for myelin

Things this project turned up that myelin's own documentation gets wrong or leaves
open. All four are about the asset-pipeline section.

1. **Tailwind v4's prefix separator is a colon, not a hyphen.** Utilities come out
   as `myelin:flex`, not `myelin-flex`. myelin's README says a prefix "matches the
   convention the shipped scripts use — `myelin-osk`, `myelin-screensaver`", but
   those are hand-written class names and the analogy only holds for v3's
   `prefix: "myelin-"`.

2. **`source(none)` is missing from the advice, and v4 needs it.** v4 detects
   content automatically across the whole project, and `@source` *adds* to that
   rather than replacing it. Without `source(none)` on the utilities import, every
   class from the Phoenix page ends up in the script's stylesheet — precisely the
   size blowup the README warns about, except the fix it offers (a tight glob) is
   not enough on its own.

3. **The combination does work, and this is the syntax.** Prefix and
   no-preflight together, which the README presents as two separate pieces of
   advice without saying whether they compose:

   ```css
   @layer theme, utilities;
   @import "tailwindcss/theme.css" layer(theme) prefix(myelin);
   @import "tailwindcss/utilities.css" layer(utilities) prefix(myelin) source(none);

   @source "../js/myelin/**/*.{js,ts}";
   ```

4. **v4 emits a `*, ::before, ::after, ::backdrop` block that is not preflight.**
   It sits in `@layer properties` under an `@supports` test and sets nothing but
   `--tw-*` custom properties — harmless on a foreign page, but anyone grepping
   the output for a reset will find it and conclude preflight leaked.

And one about the harness: `mix myelin.harness` has its directories hard-coded
(`@dirs ["priv/scripts", "ideas"]`) and does not read `MYELIN_PATH`, so it cannot
load a script from a consumer project — which is exactly what someone who has just
built one with esbuild wants to do.

## Licence

Apache-2.0
