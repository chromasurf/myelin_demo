defmodule MyelinDemoWeb.LayoutsTest do
  @moduledoc """
  The warning shown when the assets were never built.

  Worth a test of its own because it is the one piece of this page that has to
  work while nothing else does: a fresh clone that only ran `mix deps.get` serves
  a document with no stylesheet and no LiveSocket, and without this banner it
  simply looks broken.
  """
  # Renames a file on disk, so it cannot run beside anything that reads it.
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  @app_js Application.app_dir(:myelin_demo, "priv/static/assets/app.js")

  defp render_root do
    render_component(&MyelinDemoWeb.Layouts.root/1, inner_content: "the page")
  end

  test "says nothing when the assets are there" do
    assert File.exists?(@app_js),
           "run `mix assets.build` first, or this test proves nothing"

    refute render_root() =~ "assets were never built"
  end

  test "warns, in inline styles, when app.js is missing" do
    hidden = @app_js <> ".hidden"
    File.rename!(@app_js, hidden)
    on_exit(fn -> File.rename(hidden, @app_js) end)

    html = render_root()

    assert html =~ "assets were never built"
    assert html =~ "mix setup"

    # The styling has to survive app.css being a 404 as well, so the banner
    # carries its own colours rather than a class.
    assert html =~ ~s(style="background:#7f1d1d)
  end
end
