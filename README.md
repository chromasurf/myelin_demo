<p align="center">
  <a href="https://www.chromasurf.com/open-source"><img src="assets/images/myelin-icon.svg" width="112" height="112" alt="myelin_demo"></a>
</p>

# myelin_demo

Project site: [chromasurf.com/open-source](https://www.chromasurf.com/open-source)

`myelin_demo` is a Nerves test firmware for [myelin](https://github.com/chromasurf/myelin) on the [Seeed reTerminal DM](https://wiki.seeedstudio.com/reterminal-dm/). It boots directly into Cog on KMS/DRM with the bundled scripts configured and a local test page to exercise them on real hardware.

## What it shows

![The page on the panel: the scripts lane, the event log and the playground](docs/screenshots/harness.png)

- **Bundled scripts.** `keyboard`, `screensaver`, `navbar`, `offline-banner`, and `tap-to-top` are enabled in `config/target.exs`. `domain-block` and `statusbar` start disabled and can be toggled from IEx.

  ![The onscreen keyboard up over a field, with what LiveView received below it](docs/screenshots/keyboard.png)

  ![The screensaver over the page, with the clock and the logo](docs/screenshots/screensaver.png)

- **Asset-pipeline script.** `branding` is written in TypeScript and Tailwind v4, compiled with esbuild into `priv/myelin/branding/build/` following the layout documented in `myelin`.
- **Untrusted origin isolation.** `MyelinDemo.ForeignPage` serves a plain HTML page on port `4001` that is intentionally excluded from `trusted_origins`. Its `<meta>` tags request disabling the keyboard and setting the screensaver timeout to one second, and both are ignored. The page also defines its own `.flex` and `.p-4` rules plus unclassed headings to verify that injected Tailwind styles are prefixed and ship without preflight.
- **Scroll playground.** `/scroll` provides a test surface for touch scroll physics on the panel.

## Requirements

- A Seeed reTerminal DM (CM4), which is the only target this firmware builds for.
- Elixir 1.20 or later on OTP 29, matching the target system.
- An SSH public key in `~/.ssh` (`id_rsa.pub`, `id_ecdsa.pub`, or `id_ed25519.pub`). `config/target.exs` aborts the build without one so you cannot flash an unreachable device.

## Install on the device

```bash
export MIX_TARGET=reterminal_dm_cm4
mix deps.get
mix firmware
mix burn                   # or upload over SSH
```

## Inspecting over SSH

```elixir
MyelinDemo.status()          # arguments and environment passed to Cog
MyelinDemo.scripts()         # scripts on the search path and their state
MyelinDemo.script("statusbar", true)
MyelinDemo.events()          # events pushed by scripts
MyelinDemo.restart_cog()     # reload manifests and configuration
RingLogger.next()            # Cog stdout, including myelin debug logs
```

`G_MESSAGES_DEBUG=myelin` is enabled by default, so `RingLogger` logs which manifests were discovered and which scripts were injected. If no `myelin-DEBUG` lines appear, the `.so` was not loaded – check `--web-extensions-dir` before debugging a script.

The remote inspector runs on `http://<device>:9222`. Injected scripts appear under `myelin:///<id>/<file>` in its Sources panel.

## Security note

Two shortcuts in this demo firmware are intentional and must not be copied to a production device:

- The Phoenix endpoint listens on `0.0.0.0:4000` with `check_origin: false`, and `ForeignPage` listens on `0.0.0.0:4001`. Both are reachable from the local network.
- `secret_key_base` is committed to the repository, so anyone can forge a session or LiveView token against a device running this image.

Reuse the script setup and Cog wiring from this repository, not the endpoint configuration.

---

<img src="assets/images/fr_io_logo_signet_red.svg" alt="Formrausch" height="24" align="top"> `myelin_demo` is part of [Chromasurf](https://www.chromasurf.com), built by [Formrausch](https://formrausch.com) – an independent design and engineering studio in Koblenz, Germany.

## License

`myelin_demo` is released under the MIT license; see [LICENSE](LICENSE).

`NotoColorEmoji.ttf` ships under SIL OFL 1.1 alongside its license in `rootfs_overlay/usr/share/fonts/emoji/`.
