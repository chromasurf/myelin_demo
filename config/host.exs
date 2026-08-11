import Config

# The secret below is the same one `config/target.exs` carries, and it is committed
# on purpose: this is a public demo, so treat it as known to everyone. See the note
# there before reusing any of this in a project of your own.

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
    code_reloader: true,
    check_origin: false,
    watchers: [
      page_js: {Esbuild, :install_and_run, [:myelin_demo, ~w(--sourcemap=inline --watch)]},
      page_css: {Tailwind, :install_and_run, [:myelin_demo, ~w(--watch)]},
      script_js: {Esbuild, :install_and_run, [:branding, ~w(--sourcemap=inline --watch)]},
      script_css: {Tailwind, :install_and_run, [:branding, ~w(--watch)]}
    ]
end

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
