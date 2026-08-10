# myelin demo

Test firmware for [myelin](../myelin), on the
[Seeed reTerminal DM](https://wiki.seeedstudio.com/reterminal-dm/).

### Install On the device

```bash
export MIX_TARGET=reterminal_dm_cm4
mix deps.get
mix firmware
mix burn                   # or upload over ssh
```

You can check the settings over SSH 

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

