import Config

# MIX_TARGET=host. The kiosk does not start here — there is no Cog and no DRM
# device — so what this configuration is for is the page: the LiveView harness,
# the foreign page on 4001, and the asset pipeline that builds the myelin script.
#
# `Myelin.available?/0` is false on the host (the Makefile skips the native build
# without CROSSCOMPILE), which the status block on the page reports as such.

if Mix.env() == :test do
  config :myelin_demo, MyelinDemoWeb.Endpoint,
    http: [ip: {127, 0, 0, 1}, port: 4002],
    secret_key_base: "AAmY29IqBhrKUZ7Rn0ck0ZfoU19hI/gNGvwCJk9ovyRhtQzBHhzvpBjJmO0MRuBu",
    server: false

  config :logger, level: :warning
else
  config :myelin_demo, MyelinDemoWeb.Endpoint,
    http: [ip: {127, 0, 0, 1}, port: 4000],
    secret_key_base: "AAmY29IqBhrKUZ7Rn0ck0ZfoU19hI/gNGvwCJk9ovyRhtQzBHhzvpBjJmO0MRuBu",
    server: true,
    debug_errors: true,
    # On, so editing a LiveView shows up on the next request rather than after a
    # server restart. Note this only recompiles what changed on disk — a build
    # done from another shell leaves the running node holding the old modules.
    code_reloader: true,
    check_origin: false,
    # Four watchers, because this project builds two separate bundles. Without
    # them a fresh clone serves a page with no stylesheet and no LiveSocket —
    # every button dead — and nothing says why.
    #
    # The script's watcher is the useful one: edit branding.ts and the bundle is
    # rebuilt, so a Cog restart on the device picks it up. Inline source maps
    # while developing, off in assets.deploy — an external map cannot work for a
    # script that never goes over HTTP.
    watchers: [
      page_js: {Esbuild, :install_and_run, [:myelin_demo, ~w(--sourcemap=inline --watch)]},
      page_css: {Tailwind, :install_and_run, [:myelin_demo, ~w(--watch)]},
      script_js: {Esbuild, :install_and_run, [:branding, ~w(--sourcemap=inline --watch)]},
      script_css: {Tailwind, :install_and_run, [:branding, ~w(--watch)]}
    ]

  # Deliberately no `live_reload:` key. LiveView reads it as
  # `live_reload_config[:notify][:live_view]`, so `live_reload: false` — which
  # reads like the obvious way to say "off" — makes Access.get/3 raise on a
  # boolean and every mount crashes in a reconnect loop. Absent is off.
end

# The same origins the device trusts, so the meta-tag layer behaves the same way
# when trying the page out on a laptop. 4001 is deliberately absent.
config :myelin,
  trusted_origins: ["http://localhost:4000", "http://127.0.0.1:4000"],
  scripts: %{
    "keyboard" => %{enabled: true, layout: "de"},
    "screensaver" => %{enabled: true, idle: 30},
    "branding" => %{enabled: true, label: "myelin demo"},
    "tap-to-top" => %{enabled: true},
    "offline-banner" => %{enabled: true, probe: "http://nerves-project.org/", every: 10},
    "domain-block" => %{
      enabled: false,
      allowlist: ["localhost:4000", "127.0.0.1:4000"],
      home: "http://localhost:4000/",
      message: "This page is not part of the terminal."
    },
    "navbar" => %{enabled: false, home: "http://localhost:4000/"},
    "statusbar" => %{enabled: false}
  }
