defmodule MyelinDemo.Kiosk do
  @moduledoc """
  Cog on KMS/DRM, with the myelin extension loaded.

  No Weston: Cog's DRM platform talks to the display and to libinput directly,
  which skips one composite pass per frame. The cost is that everything the
  compositor would have arranged has to be arranged here, and the order below is
  not a matter of taste — each step is a precondition of the next.

  Adapted from `examples/kiosk_drm.ex` in the reterminal_dm_cm4 system, whose
  moduledoc records the four facts that are impossible to guess:

    * The DSI panel is portrait-native (800x1280). Cog's default `modeset`
      renderer cannot rotate; the `gles` renderer rotates during its single
      fullscreen GL pass.
    * Cog picks the first *connected* DRM connector, and `vc4.force_hotplug=1` in
      the kernel cmdline makes an empty HDMI port report itself as connected — so
      it would shadow the panel unless forced off first.
    * Cog swaps the logical input size for a rotated output but does not rotate
      the touch axes. A libinput calibration matrix supplies the missing rotation.
    * udev must have enumerated input devices before Cog starts, because that is
      how libinput finds the touchscreen. (That example's `init/1` does not
      actually do this, despite its own moduledoc saying so — here it does.)

  The Goodix GT9271 scans at a fixed ~43 Hz. A touch that feels coarse is the
  panel, not this code.
  """
  use Supervisor

  require Logger

  @rotation 1
  @runtime_dir "/run/myelin_demo"
  @touch_device_driver "Goodix-TS"
  @unused_connectors ["HDMI-A-1", "HDMI-A-2"]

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
    cycle_vc4()
    force_connectors_off(@unused_connectors)
    apply_touch_rotation(rotation)

    Supervisor.init([cog_spec(rotation)], strategy: :one_for_one)
  end

  @doc """
  Restart Cog so it re-reads manifests and configuration.

  This is the whole reason the harness can switch a script on without a firmware
  build: myelin reads both once, when the web process starts.

  `Supervisor.restart_child/2` would be wrong here — it reuses the *stored* child
  spec, and with it the `MYELIN_CONFIG` from whenever this supervisor started. So
  the child is deleted and added again, which forces `cog_spec/1` to be evaluated
  afresh against the current configuration.

  A no-op when the supervisor is not running, which is the case on
  `MIX_TARGET=host`.
  """
  def restart_cog do
    case Process.whereis(__MODULE__) do
      nil ->
        Logger.debug("[Kiosk] not running — nothing to restart (expected on host)")
        :ok

      _pid ->
        _ = Supervisor.terminate_child(__MODULE__, Cog)
        _ = Supervisor.delete_child(__MODULE__, Cog)

        case Supervisor.start_child(__MODULE__, cog_spec(@rotation)) do
          {:ok, _pid} -> :ok
          {:ok, _pid, _info} -> :ok
          {:error, reason} -> {:error, reason}
        end
    end
  end

  @doc "The child spec Cog is started with, built from the configuration as it is now."
  def cog_spec(rotation \\ @rotation) do
    Supervisor.child_spec({MuonTrap.Daemon, ["cog", cog_args(rotation), [env: cog_env()]]},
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
      url()
    ] ++ Myelin.browser_args()
  end

  @doc """
  Cog's environment, myelin's contribution appended.

  `G_MESSAGES_DEBUG` is set from the start rather than kept for troubleshooting:
  `MuonTrap.Daemon` pipes Cog's stdout into the Logger, so myelin's account of
  which manifests it found and which scripts it injected ends up in `RingLogger`
  where `RingLogger.next()` over SSH can read it.
  """
  def cog_env do
    [
      {"XDG_RUNTIME_DIR", @runtime_dir},
      {"WEBKIT_INSPECTOR_HTTP_SERVER", "0.0.0.0:9222"},
      {"G_MESSAGES_DEBUG", "myelin"}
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

  # The DSI panel does not always come up by itself; the system's README
  # prescribes a modprobe cycle after udev has settled.
  defp cycle_vc4 do
    cmd("modprobe", ["-r", "vc4"])
    cmd("modprobe", ["vc4"])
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
