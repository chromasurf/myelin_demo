import Config

# MIX_TARGET=reterminal_dm_cm4 — the real thing: Cog on KMS/DRM, the DSI panel,
# the Goodix touchscreen, and libmyelin.so cross-compiled against the system's
# WPE headers.

config :nerves, source_date_epoch: "1735689600"

# Puts rootfs_overlay/etc/iex.exs on the device.
config :nerves, :firmware, rootfs_overlay: "rootfs_overlay"

config :shoehorn, init: [:nerves_runtime, :nerves_pack]

# Erlang's kernel logger to Elixir's Logger, then into a ring buffer so
# `RingLogger.next()` over SSH shows Cog's stdout — which is where myelin's
# G_MESSAGES_DEBUG output lands.
config :logger, backends: [RingLogger]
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
