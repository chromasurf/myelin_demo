import Config

config :nerves, source_date_epoch: "1735689600"
config :nerves, :firmware, rootfs_overlay: "rootfs_overlay"

config :shoehorn, init: [:nerves_runtime, :nerves_pack]

config :nerves, :erlinit,
  verbose: true,
  pre_run_exec: "/bin/show_splash",
  run_on_exit: "/bin/shutdown_splash"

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

# Bound to 0.0.0.0 with check_origin disabled, because the panel's browser and
# whoever is looking at the device from a desktop both have to reach it. That makes
# this a demo rig on a trusted network, not a template for a deployed device.
#
# The secret below is committed on purpose and is therefore public: it is in a
# public repository, so anyone can forge a session or LiveView token against a
# device running this firmware. Tolerable here — the demo has no accounts, no
# authentication and nothing worth reading. Do not copy it into anything real;
# generate one with `mix phx.gen.secret` and keep it out of the repository.
config :myelin_demo, MyelinDemoWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: 4000],
  secret_key_base: "AAmY29IqBhrKUZ7Rn0ck0ZfoU19hI/gNGvwCJk9ovyRhtQzBHhzvpBjJmO0MRuBu",
  server: true,
  check_origin: false,
  code_reloader: false

config :myelin,
  trusted_origins: ["http://localhost:4000"],
  scripts: %{
    "keyboard" => %{enabled: true, layout: "de"},
    "screensaver" => %{enabled: true, idle: 30},
    "branding" => %{enabled: true, label: "myelin demo"},
    "tap-to-top" => %{enabled: true},
    "offline-banner" => %{enabled: true},
    "domain-block" => %{
      enabled: false,
      allowlist: ["localhost:4000", "127.0.0.1:4000"],
      home: "http://localhost:4000/",
      message: "This page is not part of the terminal."
    },
    "navbar" => %{enabled: true, home: "http://localhost:4000/"},
    "statusbar" => %{enabled: false}
  }
