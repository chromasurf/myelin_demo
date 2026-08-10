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

  And a fifth that cost a firmware to learn: **the panel is coaxed back with a
  driver rebind, never with `modprobe -r vc4`.** The system's README prescribes a
  modprobe cycle for a DSI panel that did not come up, and it is written for the
  Weston setup in `examples/kiosk.ex` — `examples/kiosk_drm.ex`, the example this
  module follows, does not do it. Unloading the module takes the framebuffer with
  it, and on a default configuration of this system that framebuffer is `tty1`,
  which is where erlinit put the Erlang console. Doing it from `init/1` therefore
  pulls the console out from under the VM mid-boot. `config/target.exs` moves the
  console to ttyS0 for its own reasons, but the rebind below is the right shape
  regardless: it re-probes the display components without touching the module, and
  only when DSI-1 is actually not connected.

  The Goodix GT9271 reports at ~96 Hz, which it did not always: the ~43 Hz this
  note used to call a hardware limit was the factory sensor configuration, and
  system v1.2.3 replaced it (`rootfs_overlay/lib/firmware/goodix_9271_cfg.bin`,
  plus a driver patch for the spurious interrupts after finger-up). So a touch
  that feels coarse is worth looking into rather than accepting — starting with
  whether the kernel found that firmware file at all, since it falls back to the
  factory config silently apart from one `Direct firmware load ... failed` line.
  """
  use Supervisor

  require Logger

  @rotation 1
  @runtime_dir "/run/myelin_demo"
  @touch_device_driver "Goodix-TS"
  @unused_connectors ["HDMI-A-1", "HDMI-A-2"]

  # WebKit features, off the list `cog --features=help` prints on the device.
  #
  # WPE scrolls on its own thread, and the main thread is told the new position
  # afterwards, by a scroll event. Measured on this panel: `window.scrollY` read
  # inside a touch handler stayed at 0 through an entire gesture whose scroll events
  # ran up to 2432. Anything that has to know where the page is *while* a finger is
  # moving — an overscroll band, most of all — is therefore working from a number
  # that is simply wrong, and no amount of care in the script fixes that.
  #
  # WebKit feature flags. `cog --features=help` lists them all on the device.
  #
  # **-ProcessSwapOnCrossSiteNavigation** — the one that is actually set, and it
  # fixes a black screen. WebKit starts a fresh web process for every jump to a
  # different site and keeps the old ones around; after a few hops through heavy
  # pages there were six of them on this panel. The new process then fails to get
  # a compositor handshake on the vc4, and the result is the worst kind of
  # failure: the page loads, `location.href` and `visibilityState` both look
  # perfectly healthy, and the display stays black. Reproduced by going to
  # browserbench.org and back; a light page like nerves-project.org did not
  # trigger it, which is what made it look random. With the swap off the count
  # stays at one web process and the navigation paints.
  #
  # A kiosk gains nothing from per-site process isolation anyway: it is one
  # trusted application that occasionally visits somewhere else.
  #
  # The rest of this note is about a flag deliberately *not* set, kept so nobody
  # repeats the measurement:
  #
  # WPE scrolls the document on its own thread, and the main thread only learns
  # the new position afterwards. `window.scrollY` read inside a touch handler is
  # therefore stale — on this panel it reported 0 through an entire gesture whose
  # scroll events ran to 6044. That is why an overscroll band cannot be drawn on
  # the way *into* an edge: nothing in the page knows the edge has been reached
  # until the finger is gone.
  #
  # `-AsyncFrameScrolling` fixes the reading exactly as intended (measured: 0…6044
  # across 43 distinct values, frame times unchanged at 17 ms median) — and makes
  # the display tear. Stripes across the screen while scrolling, and fixed
  # elements lagging a frame behind. Verified by elimination: on with the flag,
  # gone without it, independent of anything the scripts do.
  #
  # So the two cannot be had together on this hardware, and a readable scroll
  # position is worth less than a display that does not tear. Overridable with
  # `config :myelin_demo, webkit_features: "…"` for trying it again on other
  # hardware, or when a WPE release changes the trade.
  @webkit_features "-ProcessSwapOnCrossSiteNavigation"

  # A POSIX TZ string rather than "Europe/Berlin", and that is not a style choice:
  # the system image has no tzdata, so there is no /usr/share/zoneinfo for a name
  # to be looked up in. This spelling carries the rules with it — CET is UTC+1,
  # CEST starts on the last Sunday in March and ends on the last Sunday in October
  # at 03:00 — and needs no database at all.
  @timezone "CET-1CEST,M3.5.0,M10.5.0/3"

  # Named once because `cog_env/0` hands it to Cog and `inspector_port_free?/0`
  # asks whether Cog could still bind it — two places that have to agree.
  @inspector_port 9222

  # How long a restart waits for the outgoing Cog to release the display before
  # giving up and starting anyway. Measured handover is under a second.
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

  This is the whole reason the harness can switch a script on without a firmware
  build: myelin reads both once, when the web process starts.

  `Supervisor.restart_child/2` would be wrong here — it reuses the *stored* child
  spec, and with it the `MYELIN_CONFIG` from whenever this supervisor started. So
  the child is deleted and added again, which forces `cog_spec/1` to be evaluated
  afresh against the current configuration.

  A no-op when the supervisor is not running, which is the case on
  `MIX_TARGET=host`.

  The wait between stopping and starting is not politeness. `terminate_child/2`
  returns once the *Erlang* process is down, and Cog's exit is not finished at
  that point: for a moment it still holds the DRM master and the inspector's
  listening socket. Start the replacement into that moment and it comes up
  degraded rather than failing — the page loads, the LiveView mounts, and the
  panel stays black, because the one thing it could not do was
  `cog_drm_gles_renderer_handle_egl_image: Cannot set mode (Permission denied)`.
  The companion symptom is `Error binding to address 0.0.0.0:9222: Address
  already in use`. Both come from the outgoing process, both are a race, and both
  disappear once the handover has actually happened.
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
  # *end* of it that matters, not an average. See `@cog_processes` for the
  # measurement — and for why waiting on the wrong process is the same as not
  # waiting at all. The timeout starts Cog anyway and says so; a late Cog beats a
  # harness whose restart button hangs.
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

  # All three of Cog's processes, and the two that are easy to forget are the ones
  # that matter. Measured on the device, right after `terminate_child/2`:
  #
  #     T0=3  after_0ms=3  after_250ms=1  after_500ms=0
  #
  # `/usr/bin/cog` goes first — it is gone within ~120ms — while
  # `WPEWebProcess` and `WPENetworkProcess` live on to ~500ms, and they are what
  # still holds the DRM master. A first version of this matched only "bin/cog",
  # returned after 120ms, and restarted Cog straight into a black screen. The
  # inspector port is no safety net either: it belongs to the main process and
  # frees up on the same early schedule.
  #
  # Anchored on the full paths rather than a loose "cog", which would also match
  # `watchdogd` and `brcmf_wdog` in busybox `ps` output.
  @cog_processes ~r{bin/cog|WPENetworkProcess|WPEWebProcess}

  defp cog_running? do
    with path when is_binary(path) <- System.find_executable("ps"),
         {output, 0} <- System.cmd(path, [], stderr_to_stdout: true) do
      Regex.match?(@cog_processes, output)
    else
      _no_ps_or_it_failed -> false
    end
  end

  # The inspector socket is the one piece of Cog's state that can be asked about
  # directly, and it fails the same way the DRM master does — so it stands in for
  # both. `reuseaddr: false` on purpose: the question is whether Cog could bind
  # here, and Cog cannot when something else still holds it.
  defp inspector_port_free? do
    case :gen_tcp.listen(@inspector_port, [:binary, reuseaddr: false]) do
      {:ok, socket} ->
        :gen_tcp.close(socket)
        true

      {:error, _in_use} ->
        false
    end
  end

  @doc "The child spec Cog is started with, built from the configuration as it is now."
  def cog_spec(rotation \\ @rotation) do
    # `log_output:` is what actually connects Cog to the Logger, and without it
    # `MuonTrap.Daemon` reads Cog's output and drops it. That is easy to miss,
    # because Cog also writes to the console it inherited — so its lines show up on
    # the serial console (with no `[info]` prefix, the tell) while
    # `RingLogger.next()` over SSH stays empty of them. Measured before this
    # option: 192 lines in the ring buffer, none of them Cog's.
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
      # Web processes on this Cog/WPE pair can lose the FDO compositor
      # handshake around cross-site navigations ("Failed to bind
      # wl_compositor", preceded by a vc4 swiotlb dma-buf failure) — long
      # pauses and frozen frames. Restarting the failed process recovers far
      # faster than WebKit's default error page. The root cause lives in the
      # system's GPU/FDO path, not here.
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
  Cog's environment, myelin's contribution appended.

  `G_MESSAGES_DEBUG` is set from the start rather than kept for troubleshooting:
  with `log_output:` in `cog_spec/1`, `MuonTrap.Daemon` pipes Cog's stdout into the
  Logger, so myelin's account of which manifests it found and which scripts it
  injected ends up in `RingLogger` where `RingLogger.next()` over SSH can read it.
  Both halves are needed — see `cog_spec/1` for what happens with only this one.

  `TZ` is what makes the clocks right. Three of the scripts show the time —
  `screensaver`, `statusbar` and this project's `branding` — and every one of them
  reads `new Date()` inside this process. The system clock runs in UTC (nerves_time
  keeps it there), so without this line a panel in Germany is two hours slow in
  summer and one in winter, which is exactly how the problem showed up. Overridable
  with `config :myelin_demo, timezone: "…"` for a device that stands elsewhere.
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
  # driver re-probes every display component, which is enough — see the fifth note
  # in the moduledoc for why the obvious `modprobe -r vc4` is not.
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
