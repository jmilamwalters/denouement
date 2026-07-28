defmodule Denouement.Chaos do
  @moduledoc """
  Armed faults, read by the step modules and the external-service stub.

  An Agent rather than application config because the demo arms these from a
  button click and the steps read them from an Oban worker process a moment
  later. Nothing here holds saga state — only which fault is currently loaded.
  """

  use Agent

  @type fault :: :kill_worker_mid_step | :transfer_agent_timeout | :rofr_rejection

  def start_link(_opts), do: Agent.start_link(&initial_state/0, name: __MODULE__)

  defp initial_state, do: %{idempotency_disabled: false, once: MapSet.new(), sticky: MapSet.new()}

  @doc """
  Arms a fault that fires once and clears itself, so the retry succeeds and the
  trade resumes. This is `kill_worker_mid_step`: the point is recovery.
  """
  def arm_once(fault, trade_id) do
    Agent.update(
      __MODULE__,
      &Map.update!(&1, :once, fn set -> MapSet.put(set, {fault, trade_id}) end)
    )
  end

  @doc """
  Arms a fault that keeps firing until disarmed, so Oban exhausts its retries
  and the saga compensates. This is `transfer_agent_timeout` and `rofr_rejection`:
  the point is that the trade genuinely fails.
  """
  def arm(fault, trade_id) do
    Agent.update(
      __MODULE__,
      &Map.update!(&1, :sticky, fn set -> MapSet.put(set, {fault, trade_id}) end)
    )
  end

  def disarm(fault, trade_id) do
    Agent.update(__MODULE__, fn state ->
      state
      |> Map.update!(:once, &MapSet.delete(&1, {fault, trade_id}))
      |> Map.update!(:sticky, &MapSet.delete(&1, {fault, trade_id}))
    end)
  end

  @doc "True when the fault is armed for this trade. Consumes a one-shot arming."
  def fire?(fault, trade_id) do
    Agent.get_and_update(__MODULE__, fn state ->
      cond do
        MapSet.member?(state.once, {fault, trade_id}) ->
          {true, Map.update!(state, :once, &MapSet.delete(&1, {fault, trade_id}))}

        MapSet.member?(state.sticky, {fault, trade_id}) ->
          {true, state}

        true ->
          {false, state}
      end
    end)
  end

  @doc """
  The nastiest window in the system, opened on demand.

  The external call has already returned, so the outside world has changed, and
  the ledger has not caught up. Oban retries the job; the far side hands back
  the same reference for the same key and the unique index admits one entry, so
  the trade resumes without moving money twice.
  """
  def maybe_kill(trade_id) do
    if fire?(:kill_worker_mid_step, trade_id) do
      raise "chaos: worker killed after the external call returned, before the ledger write"
    end
  end

  def idempotency_disabled?, do: Agent.get(__MODULE__, & &1.idempotency_disabled)

  def toggle_idempotency_guard do
    Agent.get_and_update(__MODULE__, fn state ->
      disabled = not state.idempotency_disabled
      {disabled, %{state | idempotency_disabled: disabled}}
    end)
  end

  def reset, do: Agent.update(__MODULE__, fn _ -> initial_state() end)
end
