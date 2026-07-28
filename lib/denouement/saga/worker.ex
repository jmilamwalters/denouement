defmodule Denouement.Saga.Worker do
  @moduledoc """
  One Oban job per step, not one job for the whole saga.

  A hung transfer agent therefore burns its own retries and none belonging to
  the escrow step. The worker makes no decisions: it loads the trade, asks
  `Denouement.Saga.advance/1` what to do, does that one thing, records it, and
  queues the next job. Every judgement lives in the pure function.

  Nothing here holds saga state in memory. If this process dies the next job
  reads the same step log out of Postgres and reaches the same conclusion.
  """

  use Oban.Worker, queue: :saga, max_attempts: 5

  alias Denouement.Events
  alias Denouement.Saga
  alias Denouement.Saga.State
  alias Denouement.Steps
  alias Denouement.Trades

  def enqueue(trade_id) do
    %{trade_id: trade_id} |> new() |> Oban.insert()
  end

  @impl Oban.Worker
  def backoff(_job), do: 1

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"trade_id" => trade_id}} = job) do
    trade = Trades.get!(trade_id)

    case Saga.advance(State.from_trade(trade)) do
      {:continue, step} -> run(trade, step, :commit, job)
      {:revert, step} -> run(trade, step, :revert, job)
      {:done, terminal} -> finish(trade, terminal)
    end
  end

  defp run(trade, step, direction, job) do
    trade = Trades.set_status(trade, status_during(direction))
    announce()

    case invoke(Steps.module(step), direction, trade) do
      :ok -> record(trade, step, direction, :ok)
      {:error, reason} -> retry_or_give_up(trade, step, direction, reason, job)
    end
  end

  defp invoke(module, :commit, trade), do: module.commit(trade)
  defp invoke(module, :revert, trade), do: module.revert(trade)

  # Under the step's own attempt ceiling a failure is noise, not news. Nothing
  # reaches the step log, so the saga never sees it and never unwinds a trade
  # over a timeout that was going to clear on the next try.
  defp retry_or_give_up(trade, step, direction, reason, %Oban.Job{attempt: attempt}) do
    if attempt < Steps.module(step).max_attempts() do
      {:error, reason}
    else
      record(trade, step, direction, :error)
    end
  end

  # The ledger entry is written by the step, before this line. The step log
  # records what already happened, never what is about to.
  defp record(trade, step, direction, result) do
    updated = Trades.record_step(trade, step, direction, result)
    enqueue(updated.id)
    announce()
    :ok
  end

  defp finish(trade, terminal) do
    Trades.set_status(trade, terminal)
    announce()
    :ok
  end

  defp status_during(:commit), do: :in_flight
  defp status_during(:revert), do: :reverting

  defp announce, do: Events.broadcast(:trades_changed)
end
