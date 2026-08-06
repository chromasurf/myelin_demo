defmodule MyelinDemoWeb.Router do
  use Phoenix.Router

  import Phoenix.LiveView.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {MyelinDemoWeb.Layouts, :root}
    plug :protect_from_forgery
  end

  scope "/", MyelinDemoWeb do
    pipe_through :browser

    live "/", DemoLive
    live "/scroll", ScrollLive
  end
end
