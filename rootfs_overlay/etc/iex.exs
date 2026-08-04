# Runs on every IEx session on the device.
#
# Be careful what goes in here. This file is evaluated as one unit, so a single
# undefined function does not just skip its own line — it abandons the rest of
# the file. That is how the imports below went missing while
# `Toolshed.set_prompt/1`, which no released Toolshed has, sat at the top: the
# device came up fine and the helpers this firmware exists for were simply not
# there. Toolshed does the prompt itself.

# Toolshed brings the usual device commands: cmd/1, dmesg/0, ifconfig/0, top/0.
use Toolshed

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
