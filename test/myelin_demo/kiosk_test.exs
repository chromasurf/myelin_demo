defmodule MyelinDemo.KioskTest do
  @moduledoc """
  What Cog is handed. These run on the host, where the supervisor is not started
  and no DRM device exists — so what is under test is the command line and the
  environment, which is exactly the part that can be wrong silently.
  """
  use ExUnit.Case, async: true

  alias MyelinDemo.{Kiosk, Scripts}

  describe "cog_args/1" do
    test "asks for the DRM platform and the only renderer that can rotate" do
      args = Kiosk.cog_args()

      assert "--platform=drm" in args
      assert Enum.any?(args, &(&1 =~ "renderer=gles"))
      assert Enum.any?(args, &(&1 =~ "rotation=1"))
    end

    test "the URL is last of our own arguments, before myelin's" do
      # Cog takes the URL positionally, so anything appended after it has to be
      # an option or Cog reads it as a second URL.
      args = Kiosk.cog_args()
      url_index = Enum.find_index(args, &(&1 == Kiosk.url()))

      assert url_index

      for arg <- Enum.drop(args, url_index + 1) do
        assert String.starts_with?(arg, "--"), "#{arg} follows the URL but is not an option"
      end
    end

    test "--web-extensions-dir is there exactly when the extension was built" do
      # Both directions, because the interesting claim is the correspondence: the
      # pointer must never dangle (Myelin.browser_args/0 returns [] when the .so is
      # missing, and the kiosk must not add one of its own), and it must be present
      # when there is something to point at.
      #
      # This used to `refute Myelin.available?()` outright, which made a claim about
      # the machine rather than about the code — and any host that has also done a
      # target build has the .so sitting in ../myelin/priv/webext, so the test was
      # red there for a reason that had nothing to do with the kiosk. Asserting the
      # correspondence checks more, not less, and checks it everywhere.
      pointer? = Enum.any?(Kiosk.cog_args(), &(&1 =~ "web-extensions-dir"))

      assert pointer? == Myelin.available?(),
             if(Myelin.available?(),
               do: "the extension is built but no --web-extensions-dir was passed",
               else: "--web-extensions-dir was passed but the extension is not built"
             )
    end
  end

  describe "cog_env/0" do
    test "always sets MYELIN_PATH, because the bundled scripts are always on it" do
      assert {_key, path} = List.keyfind(Kiosk.cog_env(), "MYELIN_PATH", 0)
      assert path != ""
    end

    test "the search path is bundled, then this app, then /data — later wins" do
      {_key, path} = List.keyfind(Kiosk.cog_env(), "MYELIN_PATH", 0)
      dirs = String.split(path, ":")

      bundled = Enum.find_index(dirs, &(&1 == Myelin.bundled_dir()))
      app = Enum.find_index(dirs, &String.ends_with?(&1, "priv/myelin"))
      data = Enum.find_index(dirs, &(&1 == "/data/myelin"))

      assert bundled == 0, "the bundled scripts must come first"

      assert app > bundled,
             "this app's scripts must come after the bundled ones, or branding " <>
               "could not override a bundled script of the same name"

      assert data > app,
             "/data/myelin must come last, or a script copied onto the device " <>
               "over scp would lose to the one baked into the firmware"
    end

    test "hands Cog the debug channel that carries myelin's own logging" do
      env = Kiosk.cog_env()

      assert {_key, "myelin"} = List.keyfind(env, "G_MESSAGES_DEBUG", 0)
      assert {_key, runtime_dir} = List.keyfind(env, "XDG_RUNTIME_DIR", 0)
      assert runtime_dir =~ "/run/"
    end

    test "sets TZ, or every clock the scripts draw would be in UTC" do
      {_key, tz} = List.keyfind(Kiosk.cog_env(), "TZ", 0)

      # A POSIX TZ string, not a zoneinfo name: the system image has no tzdata, so
      # "Europe/Berlin" would silently resolve to UTC and the panel would be an
      # hour or two slow with nothing in the logs to say why. The string does
      # contain a slash — `M10.5.0/3` is the hour the changeover happens — so what
      # is ruled out is a leading `Region/`, not a slash as such.
      refute tz =~ ~r{^[A-Za-z_]+/}, "TZ must not be a zoneinfo name — the image has no tzdata"
      assert tz =~ ~r/^[A-Z]{3,}[-+]?\d/
    end

    test "the timezone is configurable, for a device that does not stand here" do
      # Deleted rather than put back as nil when there was nothing: the key would
      # exist with a nil value, `get_env/3` would hand that back instead of the
      # default, and the test above would see no TZ at all.
      original = Application.fetch_env(:myelin_demo, :timezone)

      on_exit(fn ->
        case original do
          {:ok, value} -> Application.put_env(:myelin_demo, :timezone, value)
          :error -> Application.delete_env(:myelin_demo, :timezone)
        end
      end)

      Application.put_env(:myelin_demo, :timezone, "GMT0BST,M3.5.0/1,M10.5.0")

      assert {_key, "GMT0BST,M3.5.0/1,M10.5.0"} = List.keyfind(Kiosk.cog_env(), "TZ", 0)
    end

    test "MYELIN_CONFIG carries the configured scripts as JSON" do
      {_key, json} = List.keyfind(Kiosk.cog_env(), "MYELIN_CONFIG", 0)
      config = :json.decode(json)

      assert %{"scripts" => scripts, "trusted_origins" => origins} = config
      assert Map.has_key?(scripts, "keyboard")
      assert "http://localhost:4000" in origins

      refute "http://localhost:4001" in origins,
             "the foreign page's origin must not be trusted — the canary depends on it"
    end

    test "is rebuilt from the current configuration, not captured once" do
      # The reason restart_cog/0 deletes and re-adds the child instead of calling
      # Supervisor.restart_child/2: the stored spec would still hold the old
      # environment, and switching a script on would appear to do nothing.
      before = Kiosk.cog_env()

      original = Scripts.configured()
      on_exit(fn -> Application.put_env(:myelin, :scripts, original) end)

      Scripts.enable("statusbar", true)

      refute Kiosk.cog_env() == before

      {_key, json} = List.keyfind(Kiosk.cog_env(), "MYELIN_CONFIG", 0)
      assert %{"scripts" => %{"statusbar" => %{"enabled" => true}}} = :json.decode(json)
    end
  end

  describe "restart_cog/0" do
    test "is a no-op when the supervisor is not running" do
      refute Process.whereis(MyelinDemo.Kiosk)
      assert Kiosk.restart_cog() == :ok
    end
  end

  describe "apply_touch_rotation/1" do
    test "rotation 0 needs no calibration matrix" do
      # Not just an early return: writing a matrix for an unrotated output would
      # rotate touch away from the display.
      assert Kiosk.apply_touch_rotation(0) == :ok
    end
  end
end
