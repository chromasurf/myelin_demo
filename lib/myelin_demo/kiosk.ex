defmodule MyelinDemo.Kiosk do
  @moduledoc """
  Cog on KMS/DRM, with the myelin extension loaded.

  No Weston: Cog's DRM platform talks to the display and to libinput directly,
  which skips one composite pass per frame. The cost is that everything the
  compositor would have arranged has to be arranged here, and the order below is
  not a matter of taste — each step is a precondition of the next.

  Adapted from `examples/kiosk_drm.ex` in the reterminal_dm_cm4 system, whose
  moduledoc records the facts about this panel that are impossible to guess: that
  it is portrait-native and only the `gles` renderer can rotate, that Cog takes
  the first *connected* connector, that the touch axes need a libinput matrix Cog
  does not apply, and that udev must have enumerated the input devices first.
  """

  use Supervisor

  require Logger

  @rotation 1
  @runtime_dir "/run/myelin_demo"
  @touch_device_driver "Goodix-TS"
  @unused_connectors ["HDMI-A-1", "HDMI-A-2"]

  @webkit_features "-ProcessSwapOnCrossSiteNavigation"
  @timezone "CET-1CEST,M3.5.0,M10.5.0/3"
  @inspector_port 9222
  @release_timeout 5_000
  @release_interval 100

  # libinput calibration matrices, per 90° counter-clockwise quarter turn.
  @calibration_matrices %{
    1 => "0 1 0 -1 0 1",
    2 => "-1 0 1 0 -1 1",
    3 => "0 -1 1 1 0 0"
  }

  def start_link(opts) do
    Supervisor.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @impl true
  def init(opts) do
    rotation = Keyword.get(opts, :rotation, @rotation)

    prepare_runtime_dir()
    start_udev()
    ensure_drm_display()
    force_connectors_off(@unused_connectors)
    apply_touch_rotation(rotation)

    Supervisor.init([cog_spec(rotation)], strategy: :one_for_one)
  end

  @doc """
  Restart Cog so it re-reads manifests and configuration.
  """
  def restart_cog do
    case Process.whereis(__MODULE__) do
      nil ->
        Logger.debug("[Kiosk] not running — nothing to restart (expected on host)")
        :ok

      _pid ->
        _ = Supervisor.terminate_child(__MODULE__, Cog)
        _ = Supervisor.delete_child(__MODULE__, Cog)

        await_cog_released()

        # Again on every start, not once in `init/1`: a connector that was forced
        # off can come back when the outgoing Cog drops the mode, and then Cog's
        # first-connected pick has two candidates again.
        force_connectors_off(@unused_connectors)

        case Supervisor.start_child(__MODULE__, cog_spec(@rotation)) do
          {:ok, _pid} -> :ok
          {:ok, _pid, _info} -> :ok
          {:error, reason} -> {:error, reason}
        end
    end
  end

  # Waits for the outgoing Cog to let go of the display and the inspector port.
  #
  # Polled rather than slept: the handover takes about half a second, but it is the
  # *end* of it that matters, not an average. The timeout starts Cog anyway and says
  # so; a late Cog beats a harness whose restart button hangs.
  defp await_cog_released(waited \\ 0)

  defp await_cog_released(waited) when waited >= @release_timeout do
    Logger.warning("[Kiosk] Cog still holding the display after #{waited}ms — starting anyway")
    :ok
  end

  defp await_cog_released(waited) do
    if cog_running?() or not inspector_port_free?() do
      Process.sleep(@release_interval)
      await_cog_released(waited + @release_interval)
    else
      :ok
    end
  end

  # All three of Cog's processes, and all three on purpose: `bin/cog` is only the
  # launcher, while the display and the inspector port are held by WPEWebProcess.
  # Matching the launcher alone would report "released" while the process that
  # actually has to let go is still running.
  @cog_processes ~r{bin/cog|WPENetworkProcess|WPEWebProcess}

  defp cog_running? do
    with path when is_binary(path) <- System.find_executable("ps"),
         {output, 0} <- System.cmd(path, [], stderr_to_stdout: true) do
      Regex.match?(@cog_processes, output)
    else
      _no_ps_or_it_failed -> false
    end
  end

  defp inspector_port_free? do
    case :gen_tcp.listen(@inspector_port, [:binary, reuseaddr: false]) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, _in_use} ->
        false
    end
  end

  def cog_spec(rotation \\ @rotation) do
    opts = [env: cog_env(), log_output: :info, stderr_to_stdout: true]

    Supervisor.child_spec({MuonTrap.Daemon, ["cog", cog_args(rotation), opts]},
      id: Cog,
      restart: :permanent
    )
  end

  @doc "Cog's command line, myelin's contribution appended."
  def cog_args(rotation \\ @rotation) do
    [
      "--platform=drm",
      # renderer=gles because only that one can rotate; rotation=1 is 90° CCW,
      # which turns the portrait-native panel into the landscape terminal.
      "--platform-params=renderer=gles,rotation=#{rotation}",
      "--bg-color=#09090bff",
      "--enable-developer-extras=1",
      "--webprocess-failure=restart"
    ] ++ features() ++ [url()] ++ Myelin.browser_args()
  end

  defp features do
    case Application.get_env(:myelin_demo, :webkit_features, @webkit_features) do
      "" -> []
      list -> ["--features=" <> list]
    end
  end

  @doc """
  Cog's environment + myelin's contribution.
  """
  def cog_env do
    [
      {"XDG_RUNTIME_DIR", @runtime_dir},
      {"WEBKIT_INSPECTOR_HTTP_SERVER", "0.0.0.0:#{@inspector_port}"},
      {"G_MESSAGES_DEBUG", "myelin"},
      {"TZ", Application.get_env(:myelin_demo, :timezone, @timezone)}
    ] ++ Myelin.browser_env(extra: MyelinDemo.Scripts.extra_dirs())
  end

  def url do
    Application.get_env(:myelin_demo, :url, "http://localhost:4000/")
  end

  # WPE wants a runtime directory it owns. /run is a tmpfs, so this costs no
  # write to the data partition and starts clean on every boot.
  defp prepare_runtime_dir do
    File.mkdir_p!(@runtime_dir)
    File.chmod!(@runtime_dir, 0o700)
  end

  defp start_udev do
    cmd("udevd", ["-d"])
    cmd("udevadm", ["trigger", "--type=subsystems", "--action=add"])
    cmd("udevadm", ["trigger", "--type=devices", "--action=add"])
    cmd("udevadm", ["settle", "--timeout=30"])
  end

  # The DSI panel does not always come up by itself: after a warm reboot vc4 can
  # leave the DSI PHY in a state a fresh probe would have avoided. Rebinding the
  # driver re-probes every display component, which is enough.
  #
  # Conditional, and that is the point. A rebind on a panel that is already up
  # costs a black screen for a moment and buys nothing, so the status is read
  # first. The sleep is for DRM to finish settling after udev's trigger; without it
  # the status file can still say what it said before the panel probed.
  defp ensure_drm_display do
    Process.sleep(200)

    case dsi_status() do
      :connected ->
        :ok

      status ->
        Logger.warning("[Kiosk] DSI-1 is #{status} after udev — rebinding vc4-drm")

        # "gpu" is the platform device name the vc4-drm driver binds to.
        File.write("/sys/bus/platform/drivers/vc4-drm/unbind", "gpu")
        Process.sleep(200)
        File.write("/sys/bus/platform/drivers/vc4-drm/bind", "gpu")

        cmd("udevadm", ["settle", "--timeout=10"])
        Process.sleep(500)
    end

    :ok
  end

  # The card number is not stable across a rebind, hence the wildcard rather than a
  # path. Several cards can match; any one of them reporting "connected" is enough.
  defp dsi_status do
    case Path.wildcard("/sys/class/drm/card*-DSI-1/status") do
      [] ->
        :absent

      paths ->
        if Enum.any?(paths, &match?({:ok, "connected\n"}, File.read(&1))),
          do: :connected,
          else: :disconnected
    end
  end

  @doc "Force connectors off so Cog's first-connected pick lands on DSI-1."
  def force_connectors_off(names) do
    for name <- names,
        path <- Path.wildcard("/sys/class/drm/card*-#{name}/status") do
      File.write(path, "off")
    end

    :ok
  end

  @doc """
  Give libinput the rotation Cog does not apply to the touch axes.

  Written to `/run` rather than `/etc`: the rule belongs to this boot and this
  rotation, and a later Weston boot must not inherit it.
  """
  def apply_touch_rotation(rotation) do
    case Map.fetch(@calibration_matrices, rotation) do
      {:ok, matrix} ->
        rule = """
        SUBSYSTEM=="input", KERNEL=="event*", DRIVERS=="#{@touch_device_driver}", \
        ENV{LIBINPUT_CALIBRATION_MATRIX}="#{matrix}"
        """

        File.mkdir_p!("/run/udev/rules.d")
        File.write!("/run/udev/rules.d/99-myelin-touch.rules", rule)

        cmd("udevadm", ["control", "--reload"])
        cmd("udevadm", ["trigger", "--subsystem-match=input", "--action=change"])
        cmd("udevadm", ["settle", "--timeout=5"])

      :error ->
        # rotation 0 needs no matrix.
        :ok
    end

    :ok
  end

  defp cmd(executable, args) do
    case System.find_executable(executable) do
      nil ->
        Logger.warning("[Kiosk] #{executable} not found — skipping #{Enum.join(args, " ")}")
        :error

      path ->
        {output, status} = System.cmd(path, args, stderr_to_stdout: true)

        if status != 0 do
          Logger.warning(
            "[Kiosk] #{executable} #{Enum.join(args, " ")} exited #{status}: #{String.trim(output)}"
          )
        end

        :ok
    end
  end
end
