import Config

# MIX_TARGET=reterminal_dm_cm4 — the real thing: Cog on KMS/DRM, the DSI panel,
# the Goodix touchscreen, and libmyelin.so cross-compiled against the system's
# WPE headers.

config :nerves, source_date_epoch: "1735689600"

# Puts rootfs_overlay/etc/iex.exs on the device.
config :nerves, :firmware, rootfs_overlay: "rootfs_overlay"

config :shoehorn, init: [:nerves_runtime, :nerves_pack]

# Deliberately no `ctty:` here, and that is a change worth explaining.
#
# It used to say `ctty: "ttyS0"`, because the system sent the IEx prompt to `tty1`
# — the framebuffer Cog is about to take over — so every crash report and every
# Logger line went somewhere unreachable, and a firmware that failed to boot
# looked exactly like one with a black screen. Finding that took a day.
#
# System v1.2.4 makes `ttyS0` the default, for every project on this image rather
# than the ones that thought to override it. Overriding it again here would only
# hide whether that default still holds — so this project relies on it.
#
# `verbose` stays: erlinit then narrates its own steps, which is what turns "the
# board rebooted" into "the VM exited and here is where". Only these keys, so
# `Nerves.Erlinit.merge_opts/2` leaves the system's `-m` mounts, `-r /srv/erlang`,
# `--boot shoehorn` and the `-e ERL_CRASH_DUMP` line alone.
#
# The splash pair is the same mechanism pulse_os' monitor uses: fbv (in the
# system image) draws /etc/splash.png onto /dev/fb0 before the VM starts, and
# the panel shows the project name instead of a black screen until Cog takes
# the display over. run_on_exit clears the framebuffer so a VM exit does not
# leave stale pixels behind fbcon.
config :nerves, :erlinit,
  verbose: true,
  pre_run_exec: "/bin/show_splash",
  run_on_exit: "/bin/shutdown_splash"

# Erlang's kernel logger to Elixir's Logger, then into a ring buffer so
# `RingLogger.next()` over SSH shows Cog's stdout — which is where myelin's
# G_MESSAGES_DEBUG output lands.
#
# Note there is no `config :logger, backends: [RingLogger]` here, and adding one
# back would do nothing. Elixir 1.20 moved backends out of core, and
# `:logger_backends` — the library that took them over — never reads that key: it
# supplies the :gen_event infrastructure and starts with an empty child list.
# Backends are attached by calling `LoggerBackends.add/1`, which
# `MyelinDemo.Application.add_ring_logger/1` does. The line below is still read,
# by RingLogger itself.
config :logger, RingLogger, max_size: 1024

config :nerves_runtime, :kernel, use_system_registry: false

config :vintage_net,
  regulatory_domain: "DE",
  config: [
    {"usb0", %{type: VintageNetDirect}},
    {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}
  ]

config :mdns_lite,
  hosts: [:hostname, "nerves"],
  ttl: 120,
  services: [
    %{protocol: "ssh", transport: "tcp", port: 22},
    %{protocol: "sftp-ssh", transport: "tcp", port: 22},
    %{protocol: "epmd", transport: "tcp", port: 4369}
  ]

keys =
  [
    Path.join([System.user_home!(), ".ssh", "id_rsa.pub"]),
    Path.join([System.user_home!(), ".ssh", "id_ecdsa.pub"]),
    Path.join([System.user_home!(), ".ssh", "id_ed25519.pub"])
  ]
  |> Enum.filter(&File.exists?/1)

if keys == [],
  do:
    Mix.raise("""
    No SSH public keys found in ~/.ssh. An ssh authorized key is needed to
    log into the device and update firmware on it using ssh.
    """)

config :nerves_ssh, authorized_keys: Enum.map(keys, &File.read!/1)

config :myelin_demo, MyelinDemoWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: 4000],
  # A fixed key, and that is fine: this is a test firmware serving a page with no
  # accounts, no sessions worth stealing and no data. Anything else would mean
  # generating one at boot and persisting it, which is machinery this project
  # does not need in order to test a browser extension.
  secret_key_base: "AAmY29IqBhrKUZ7Rn0ck0ZfoU19hI/gNGvwCJk9ovyRhtQzBHhzvpBjJmO0MRuBu",
  server: true,
  check_origin: false,
  code_reloader: false

# The device-wide layer of myelin's configuration — the one that always applies,
# including on pages this kiosk does not control.
#
# Port 4001 is deliberately not trusted: that is the foreign page, and its meta
# tags must stay ineffective.
config :myelin,
  trusted_origins: ["http://localhost:4000"],
  scripts: %{
    # The two stable ones, plus the one built by this project's asset pipeline.
    "keyboard" => %{enabled: true, layout: "de"},
    # 30 rather than the 300 in myelin's example: nobody tests a screensaver
    # that takes five minutes to show up.
    "screensaver" => %{enabled: true, idle: 30},
    "branding" => %{enabled: true, label: "myelin demo"},
    "tap-to-top" => %{enabled: true},
    # A real answer to "is there a connection", which navigator.onLine is not: on
    # this stack it still reads true with the ethernet cable pulled, because a
    # link going away is not something WebKit is told about. The probe is a HEAD
    # request on an interval, and it has to leave the building — localhost would
    # answer happily from a device with no network at all.
    "offline-banner" => %{enabled: true, probe: "http://nerves-project.org/", every: 10},
    # Off by default. The allowlist holds this app and nothing else, which is what
    # makes it demonstrable: switch it on, type any other host into the address
    # bar, and the block page comes up. An allowlist with a real site on it would
    # look like the script was doing nothing.
    "domain-block" => %{
      enabled: false,
      allowlist: ["localhost:4000", "127.0.0.1:4000"],
      home: "http://localhost:4000/",
      message: "This page is not part of the terminal."
    },
    # Off because navbar and statusbar both claim the top edge — run one.
    #
    # `home` is an absolute URL on purpose. The script's default is "/", which is
    # right for a kiosk that never leaves its own app and wrong for this one: on
    # a foreign page "/" is *that site's* front page, so the button that is meant
    # to bring someone back would take them deeper into where they got lost.
    "navbar" => %{enabled: false, home: "http://localhost:4000/"},
    "statusbar" => %{enabled: false}
  }
