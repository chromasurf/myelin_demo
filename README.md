# myelin demo

Test firmware for [myelin](https://github.com/chromasurf/myelin), on the
[Seeed reTerminal DM](https://wiki.seeedstudio.com/reterminal-dm/).

myelin is a WPE WebKit web process extension that injects JS and CSS into every
session of the Cog kiosk browser. This firmware is where that gets exercised on
real hardware: a Nerves image that boots into Cog on KMS/DRM, with the scripts
switched on and a page to poke at them from.

## What it shows

![The page on the panel: the scripts lane, the event log and the playground](docs/screenshots/harness.png)

- **The bundled scripts in use.** `keyboard`, `screensaver`, `navbar`,
  `offline-banner` and `tap-to-top` are on; `domain-block` and `statusbar` are
  off and can be switched from IEx. What is enabled lives in `config/target.exs`.

  ![The onscreen keyboard up over a field, with what LiveView received below it](docs/screenshots/keyboard.png)

  ![The screensaver over the page, with the clock and the logo](docs/screenshots/screensaver.png)

- **A script built with the asset pipeline.** `branding` is TypeScript plus
  Tailwind v4, compiled by esbuild into `priv/myelin/branding/build/` — the
  layout myelin's README prescribes for a script that needs a build step.
- **The trust boundary, from the outside.** `MyelinDemo.ForeignPage` serves a
  hand-written page on port 4001, deliberately absent from `trusted_origins`. Its
  `<meta>` tags ask for the keyboard off and the screensaver after one second;
  neither may happen. It also defines its own `.flex` and `.p-4` to show that the
  injected CSS is prefixed, and carries unclassed headings to show that Tailwind's
  preflight is not in there.

  ![The untrusted page on port 4001, with browser-default headings and its own .flex and .p-4](docs/screenshots/foreign.png)

- **A scroll playground** on `/scroll`, for judging touch physics on the panel.

## Requirements

- A Seeed reTerminal DM (CM4) — this is the only target the firmware builds for.
- Elixir 1.20 or later on OTP 29, matching the target system.
- An SSH public key in `~/.ssh` (`id_rsa.pub`, `id_ecdsa.pub` or
  `id_ed25519.pub`). `config/target.exs` aborts the build without one, because
  there would be no way to log into the device afterwards.

## Install on the device

```bash
export MIX_TARGET=reterminal_dm_cm4
mix deps.get
mix firmware
mix burn                   # or upload over ssh
```

## Looking at it over SSH

```elixir
MyelinDemo.status()          # everything the firmware handed to Cog
MyelinDemo.scripts()         # what is on the search path, and what is switched on
MyelinDemo.script("statusbar", true)
MyelinDemo.events()          # what scripts have pushed
MyelinDemo.restart_cog()     # re-read manifests and configuration
RingLogger.next()            # Cog's stdout, including myelin's own logging
```

`G_MESSAGES_DEBUG=myelin` is set from the start, so `RingLogger` carries myelin's
account of which manifests it found and which scripts it injected. No
`myelin-DEBUG` lines at all means the `.so` was never loaded — check
`--web-extensions-dir` rather than the script.

The remote inspector is on `http://<device>:9222`. Scripts appear under
`myelin:///<id>/<file>` in its Sources panel.

## A demo rig, not a template

Two things here are deliberate and would be wrong on a deployed device:

- The Phoenix endpoint listens on `0.0.0.0:4000` with `check_origin: false`, and
  the foreign page on `0.0.0.0:4001`. Both are reachable from the whole network.
- `secret_key_base` is committed, so it is public. Anyone can forge a session or
  LiveView token against a device running this firmware.

Neither matters for a demo with no accounts and nothing worth reading. Copy the
script and Cog wiring from here; do not copy the endpoint configuration.

## License

MIT — see [LICENSE](LICENSE).

`NotoColorEmoji.ttf` ships under SIL OFL 1.1, with the license beside it in
`rootfs_overlay/usr/share/fonts/emoji/`.
