# Runs on every IEx session on the device.

# Toolshed brings the usual device commands: cmd/1, dmesg/0, ifconfig/0, top/0.
Toolshed.set_prompt(:hostname)

# Everything this firmware exists to look at is one call away.
import MyelinDemo,
  only: [status: 0, scripts: 0, script: 2, events: 0, restart_cog: 0]

IO.puts("""

myelin demo — #{if Myelin.available?(), do: "extension loaded", else: "EXTENSION MISSING"}

  status()                     what the firmware handed to Cog
  scripts()                    what is on the search path, and what is on
  script("statusbar", true)    switch one, then restart Cog
  events()                     what scripts have pushed
  restart_cog()                re-read manifests and configuration
  RingLogger.next()            Cog's stdout, myelin's own logging included

  inspector                    http://#{:inet.gethostname() |> elem(1)}:9222
""")
