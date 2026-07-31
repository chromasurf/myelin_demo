defmodule MyelinDemoWeb.Layouts do
  @moduledoc """
  The root layout, and the only one.

  Two things here are load-bearing for what this project tests. The
  `myelin-*` meta tags exercise the third and most specific layer of myelin's
  configuration — they count because `http://localhost:4000` is in
  `trusted_origins`, and the whole point of the foreign page on 4001 is that the
  same tags there do nothing. And `app.js` assigns `window.liveSocket`, which is
  what myelin's prelude pushes through.
  """
  use Phoenix.Component

  use Phoenix.VerifiedRoutes,
    endpoint: MyelinDemoWeb.Endpoint,
    router: MyelinDemoWeb.Router,
    statics: ~w(assets favicon.svg)

  def root(assigns) do
    assigns = assign(assigns, :assets_built?, assets_built?())

    ~H"""
    <!DOCTYPE html>
    <html lang="en" class="h-full">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1" />
        <meta name="csrf-token" content={Phoenix.Controller.get_csrf_token()} />
        <!--
          A trusted page may configure a script. 30 seconds rather than the
          device's own value, so the difference between the two layers is
          visible on the status block below.
        -->
        <meta name="myelin-screensaver-idle" content="30" />
        <title>myelin demo</title>
        <link rel="icon" href={~p"/favicon.svg"} type="image/svg+xml" />
        <link phx-track-static rel="stylesheet" href={~p"/assets/app.css"} />
        <script defer phx-track-static type="text/javascript" src={~p"/assets/app.js"}>
        </script>
      </head>
      <body class="h-full bg-zinc-950 text-zinc-100 antialiased">
        <!--
          Inline styles, and that is the point: when this warning is showing,
          app.css is a 404 and every class on this page means nothing. A banner
          styled with Tailwind would be invisible in exactly the situation it
          exists for.
        -->
        <div
          :if={!@assets_built?}
          style="background:#7f1d1d;color:#fff;padding:12px 16px;font:14px/1.5 ui-monospace,monospace"
        >
          <strong>The assets were never built.</strong>
          This page has no
          stylesheet and no LiveSocket, so nothing on it works — every button is
          dead and the layout is unstyled. That is this, not myelin. <br />
          <br /> Run <code style="background:#450a0a;padding:1px 5px">mix setup</code>
          once, or start the server with
          <code style="background:#450a0a;padding:1px 5px">iex -S mix phx.server</code>
          — the endpoint's watchers build both bundles and keep rebuilding them.
        </div>
        {@inner_content}
      </body>
    </html>
    """
  end

  # A release always has them; a fresh clone that only ran `mix deps.get` does
  # not, and the failure is otherwise completely silent.
  defp assets_built? do
    :myelin_demo
    |> Application.app_dir("priv/static/assets/app.js")
    |> File.exists?()
  end
end
