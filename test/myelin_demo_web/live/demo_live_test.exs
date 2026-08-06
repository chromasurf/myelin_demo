defmodule MyelinDemoWeb.DemoLiveTest do
  use ExUnit.Case, async: false

  import Phoenix.ConnTest
  import Phoenix.LiveViewTest

  alias MyelinDemo.{EventLog, Scripts}

  @endpoint MyelinDemoWeb.Endpoint

  setup do
    original = Scripts.configured()
    on_exit(fn -> Application.put_env(:myelin, :scripts, original) end)

    EventLog.clear()

    %{conn: build_conn()}
  end

  test "renders a switch for every script on the search path", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    assert has_element?(view, "#lane-scripts")

    # The eight bundled ones plus this project's own. Selectors rather than text,
    # because a label is a design decision and this is not a test of the design.
    for id <- ~w(keyboard screensaver kiosk-guard statusbar navbar branding) do
      assert has_element?(view, "input[phx-value-id='#{id}']"),
             "no switch rendered for #{id}"
    end
  end

  test "shows the search path Cog is handed", %{conn: conn} do
    {:ok, view, html} = live(conn, "/")

    assert has_element?(view, "#lane-state")
    # The bundled directory is always first on the path.
    assert html =~ Myelin.bundled_dir()
  end

  test "the notice appears exactly when the extension is not built", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    # Both directions rather than `refute Myelin.available?()` and done: that
    # asserted something about the machine, and any host that has also built for
    # the target has the .so in ../myelin/priv/webext — so the test failed there
    # over something the page has no say in. The claim worth making is that the
    # notice tracks the extension.
    if Myelin.available?() do
      refute has_element?(view, "#no-extension"),
             "the extension is built, so the page should not claim otherwise"
    else
      assert has_element?(view, "#no-extension"),
             "the extension is missing and the page says nothing about it"
    end
  end

  describe "events pushed by scripts" do
    test "an event a script emits lands in the log", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      # The shape liveSocket.js().push produces, envelope included.
      render_hook(view, "myelin:statusbar:ready", %{"value" => %{"height" => 32}})

      assert render(view) =~ "statusbar:ready"
      assert render(view) =~ "height"
    end

    test "an event nobody planned for does not take the view down", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      # This is the clause myelin's README warns about: without it an unmatched
      # handle_event/3 is a FunctionClauseError in the view process.
      render_hook(view, "myelin:something:nobody:wrote:yet", %{})

      assert render(view) =~ "something:nobody:wrote:yet"
      assert Process.alive?(view.pid)
    end

    @tag :capture_log
    test "but a typo in one of our own event names still crashes", %{conn: conn} do
      # The shared prefix is what keeps the fallback from being a blanket
      # catch-all. If this ever stops raising, the fallback has grown too wide and
      # a misspelled phx-click would fail silently instead of loudly.
      #
      # The test process is linked to the view, so the crash arrives as an exit
      # signal and has to be trapped rather than merely caught.
      Process.flag(:trap_exit, true)
      {:ok, view, _html} = live(conn, "/")

      assert catch_exit(render_hook(view, "toggel", %{"id" => "keyboard"}))
    end

    test "the log survives the LiveView process it was displayed in", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")
      render_hook(view, "myelin:branding:ready", %{"value" => %{"label" => "demo"}})

      # What a Cog restart does to the page.
      GenServer.stop(view.pid)

      {:ok, _view, html} = live(build_conn(), "/")
      assert html =~ "branding:ready"
    end
  end

  describe "switching scripts" do
    test "toggling changes the configuration myelin will read", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      refute Scripts.enabled?("statusbar")

      view |> element("input[phx-value-id='statusbar']") |> render_click()

      assert Scripts.enabled?("statusbar")
      assert %{"scripts" => %{"statusbar" => %{"enabled" => true}}} = decoded_config()
    end

    test "navbar and statusbar cannot both claim the top edge", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("input[phx-value-id='statusbar']") |> render_click()
      assert Scripts.enabled?("statusbar")

      view |> element("input[phx-value-id='navbar']") |> render_click()

      assert Scripts.enabled?("navbar")
      refute Scripts.enabled?("statusbar")
    end

    test "a setting change reaches MYELIN_CONFIG", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button[phx-value-script='screensaver']") |> render_click()

      view
      |> form("#settings-screensaver")
      |> render_change(%{"_target" => ["idle"], "idle" => "45"})

      assert %{"scripts" => %{"screensaver" => %{"idle" => 45}}} = decoded_config()
    end

    # The chips beside a field carry their value in the button's `value`
    # attribute, not in phx-value-value: the browser merges the button's value
    # *property* into the click payload, and on a button without the attribute
    # that property is "" — which won, so every chip arrived empty and the
    # server dropped the setting instead of writing it. The selector pins the
    # attribute so a return to phx-value-value fails here.
    test "a quick chip writes the value it shows", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button[phx-value-script='screensaver']") |> render_click()

      view
      |> element("#settings-screensaver button[phx-value-key='idle'][value='2']")
      |> render_click()

      assert %{"scripts" => %{"screensaver" => %{"idle" => 2}}} = decoded_config()
    end

    test "an enum_or_text writes named and typed answers to the same key", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button[phx-value-script='screensaver']") |> render_click()

      # A named answer travels under the radios' own name.
      view
      |> form("#settings-screensaver")
      |> render_change(%{"_target" => ["image"], "image" => "/images/bounce.png"})

      assert %{"scripts" => %{"screensaver" => %{"image" => "/images/bounce.png"}}} =
               decoded_config()

      # The typed answer arrives under the suffixed field and writes the same key.
      view
      |> form("#settings-screensaver")
      |> render_change(%{
        "_target" => ["image-custom"],
        "image-custom" => "https://example.com/x.png"
      })

      assert %{"scripts" => %{"screensaver" => %{"image" => "https://example.com/x.png"}}} =
               decoded_config()

      # Picking the default answer drops the key, as every control here does.
      view
      |> form("#settings-screensaver")
      |> render_change(%{"_target" => ["image"], "image" => ""})

      refute match?(%{"scripts" => %{"screensaver" => %{"image" => _}}}, decoded_config())
    end

    test "an enum is picked by its radio", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button[phx-value-script='navbar']") |> render_click()

      view
      |> form("#settings-navbar")
      |> render_change(%{"_target" => ["theme"], "theme" => "dark"})

      assert %{"scripts" => %{"navbar" => %{"theme" => "dark"}}} = decoded_config()
    end

    # An unchecked box sends nothing at all, and nothing here means "not
    # touched". Without the hidden field beside it, branding's clock — the one
    # flag whose default is on — could be switched off on screen and stay on in
    # the configuration.
    test "a flag whose default is on can be switched off", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/")

      view |> element("button[phx-value-script='branding']") |> render_click()

      view
      |> form("#settings-branding")
      |> render_change(%{"_target" => ["clock"], "clock" => "false"})

      assert %{"scripts" => %{"branding" => %{"clock" => false}}} = decoded_config()

      # And back: the script's own default is dropped rather than written, so the
      # configuration goes on carrying only what was chosen.
      view
      |> form("#settings-branding")
      |> render_change(%{"_target" => ["clock"], "clock" => "true"})

      refute match?(%{"scripts" => %{"branding" => %{"clock" => _}}}, decoded_config())
    end

    test "a setting configured with atom keys is not duplicated by a toggle", %{conn: conn} do
      # config :myelin accepts both spellings and myelin normalizes them, but a
      # toggle that added a string "enabled" beside an atom :enabled would leave
      # two keys and let the wrong one win.
      Application.put_env(:myelin, :scripts, %{"keyboard" => %{enabled: true, layout: "de"}})

      {:ok, view, _html} = live(conn, "/")
      view |> element("input[phx-value-id='keyboard']") |> render_click()

      keyboard = Scripts.configured()["keyboard"]

      assert Map.keys(keyboard) |> Enum.all?(&is_binary/1)
      assert keyboard["enabled"] == false
      assert keyboard["layout"] == "de"
    end
  end

  test "pushing to a script goes out as a myelin: event", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    view
    |> element("button[phx-value-event='screensaver:hide']")
    |> render_click()

    assert_push_event(view, "myelin:screensaver:hide", %{})
  end

  defp decoded_config do
    {_key, json} = List.keyfind(MyelinDemo.Kiosk.cog_env(), "MYELIN_CONFIG", 0)
    :json.decode(json)
  end
end
