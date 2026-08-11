defmodule MyelinDemo.Application do
  @moduledoc false
  use Application

  require Logger

  @target Mix.target()

  @impl true
  def start(_type, _args) do
    add_ring_logger(@target)

    children =
      [
        {Phoenix.PubSub, name: MyelinDemo.PubSub},
        MyelinDemo.EventLog,
        MyelinDemoWeb.Endpoint
      ] ++ foreign_page() ++ children(@target)

    with {:ok, pid} <-
           Supervisor.start_link(children, strategy: :one_for_one, name: MyelinDemo.Supervisor) do
      validate_firmware(@target)
      sync_clock_from_rtc(@target)
      {:ok, pid}
    end
  end

  @impl true
  def config_change(changed, _new, removed) do
    MyelinDemoWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp foreign_page do
    if Application.get_env(:myelin_demo, MyelinDemoWeb.Endpoint)[:server] do
      [MyelinDemo.ForeignPage]
    else
      []
    end
  end

  def children(:host), do: []
  def children(_target), do: [MyelinDemo.Kiosk]

  def add_ring_logger(:host), do: :ok

  def add_ring_logger(_target) do
    backends = LoggerBackends
    ring_logger = RingLogger

    if Code.ensure_loaded?(backends) do
      case apply(backends, :add, [ring_logger]) do
        {:ok, _pid} -> :ok
        # Already attached, which happens if the app is restarted without the VM.
        {:error, {:already_started, _pid}} -> :ok
        {:error, reason} -> Logger.error("[myelin_demo] no RingLogger: #{inspect(reason)}")
      end
    end

    :ok
  end

  # System clock from the RTC. In a task, and after the tree is up: hwclock hung
  # here once and took the whole boot with it.
  def sync_clock_from_rtc(:host), do: :ok

  def sync_clock_from_rtc(_target) do
    Task.start(fn -> :os.cmd(~c"hwclock -s") end)
    :ok
  end

  # nerves_runtime offers `validate_firmware/0` and never calls it, so a firmware
  # that does not call it itself is never validated. On this system that has two
  # consequences, and the second is the one that bites.
  #
  # An OTA lands in the inactive slot and leaves `reboot_param("0 tryboot")`
  # behind; the bootloader then boots that slot *once*, and drops it again on the
  # next reboot unless something validated it in between. And `upgrade.a` /
  # `upgrade.b` both require the running slot to be validated, so an unvalidated
  # slot cannot even receive the next update — the fix is not deployable by the
  # same route that needs it.
  #
  # After `start_link` rather than before: the supervision tree coming up is the
  # weakest claim worth making that this build works, and one that cannot start
  # its own tree should be left to fall back to the slot that could.
  #
  # Public like `children/1`, so both can be called on their own rather than only
  # through `start/2`.
  def validate_firmware(:host), do: :ok

  def validate_firmware(_target) do
    # Named as a value and dispatched with apply/3, not called outright:
    # nerves_runtime is a target-only dependency, and a remote call to it would
    # warn on every host compile and every `mix test`.
    runtime = Nerves.Runtime

    with true <- Code.ensure_loaded?(runtime),
         :unvalidated <- apply(runtime, :firmware_validation_status, []) do
      case apply(runtime, :validate_firmware, []) do
        :ok ->
          Logger.info("[myelin_demo] firmware slot validated")

        {:error, reason} ->
          Logger.error("[myelin_demo] could not validate the firmware slot: #{inspect(reason)}")
      end
    else
      _already_validated_or_no_runtime -> :ok
    end

    # Both, and `catch` is the one that matters: the work happens inside the
    # `Nerves.Runtime.FwupOps` GenServer, so a failure there arrives here as an
    # exit from `GenServer.call/3` rather than as an exception. FwupOps catches
    # `{:noproc, _}` and nothing else.
    #
    # Swallowing it is the right trade. This function runs after the tree is up, so
    # by the time it can fail the firmware has already made its case; letting it
    # take `start/2` down would turn a slot that works into a boot loop — and a
    # boot loop is precisely what an unvalidated slot cannot be rescued from,
    # because `upgrade.a`/`upgrade.b` refuse to run against one.
  rescue
    error ->
      Logger.error("[myelin_demo] firmware validation raised: " <> Exception.message(error))
      :ok
  catch
    kind, reason ->
      Logger.error("[myelin_demo] firmware validation #{kind}: #{inspect(reason)}")
      :ok
  end
end
