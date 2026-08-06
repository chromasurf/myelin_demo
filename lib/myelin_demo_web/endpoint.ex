defmodule MyelinDemoWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :myelin_demo

  @session_options [
    store: :cookie,
    key: "_myelin_demo_key",
    signing_salt: "hVN0Bs4x",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket, websocket: [connect_info: [session: @session_options]]

  # Only `assets` and `images` — deliberately not `myelin`. The script and its
  # build output live under priv/myelin and must never be reachable over HTTP:
  # they are read from disk by Cog's web process, and serving them would be an
  # invitation to confuse the two paths. `images` carries the screensaver's
  # example bounce image, which the script fetches over HTTP like any page
  # asset.
  plug Plug.Static,
    at: "/",
    from: :myelin_demo,
    gzip: false,
    only: ~w(assets images favicon.svg)

  # The half that makes `code_reloader: true` mean anything: the setting only
  # tells this plug to run, and without it a changed LiveView needs a server
  # restart. Firmware builds never see it — code_reloader is host-only.
  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug MyelinDemoWeb.Router
end
