import Config

# MIX_TARGET=reterminal_dm_cm4 — the real thing: Cog on KMS/DRM, the DSI panel,
# the Goodix touchscreen, and libmyelin.so cross-compiled against the system's
# WPE headers.

config :nerves, source_date_epoch: "1735689600"

# Puts rootfs_overlay/etc/iex.exs on the device.
config :nerves, :firmware, rootfs_overlay: "rootfs_overlay"

config :shoehorn, init: [:nerves_runtime, :nerves_pack]

# The console, and the single most load-bearing line in this file.
#
# The system's own erlinit.config sends the IEx prompt to `tty1` — the framebuffer
# — which on this board means every crash report, every Logger line and every byte
# Cog writes to stdout goes somewhere Cog itself is about to take over. A firmware
# that fails to boot then looks exactly like a firmware with a black screen and no
# explanation, which is how this configuration was found.
#
# Only `ctty` and `verbose`, deliberately: `Nerves.Erlinit.merge_opts/2` merges per
# key into the system's config, so `-m` mounts, `-r /srv/erlang` and
# `--boot shoehorn` survive. Setting `env:` here would *replace* the system's `-e`
# lines and take `ERL_CRASH_DUMP` with them.
#
# `-s /usr/bin/nbtty` from the system stays, and with ttyS0 it is finally what its
# own comment says it is for.
config :nerves, :erlinit,
  ctty: "ttyS0",
  verbose: true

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
    "branding" => %{enabled: true, label: "myelin demo"}
  }
