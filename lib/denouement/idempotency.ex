defmodule Denouement.Idempotency do
  @moduledoc """
  Keys that decide whether a retry moves money again.

  The two builders below differ by one term. That term is the difference between
  a system that survives a retry and one that double-charges on exactly the
  failure it was built to survive.
  """

  import Ecto.Query

  alias Denouement.Chaos
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Repo

  @doc """
  The production key. Stable across every retry of the same logical operation,
  because it is built only from facts that do not change between attempts.
  """
  def build_stable_key(trade_id, step, direction) do
    "#{trade_id}:#{step}:#{direction}"
  end

  @doc """
  The bug, reproduced on purpose.

  Folding the attempt number in gives every retry a key the unique index has
  never seen, so the retry stops being a retry and becomes a second payment.
  Real payments teams ship this.
  """
  def build_unsafe_key(trade_id, step, direction, attempt) do
    "#{trade_id}:#{step}:#{direction}:attempt-#{attempt}"
  end

  @doc "Whichever key the idempotency guard is currently handing out."
  def key(trade_id, step, direction) do
    if Chaos.idempotency_disabled?() do
      build_unsafe_key(trade_id, step, direction, deliveries(trade_id, step, direction) + 1)
    else
      build_stable_key(trade_id, step, direction)
    end
  end

  defp deliveries(trade_id, step, direction) do
    Repo.aggregate(
      from(e in JournalEntry,
        where: e.trade_id == ^trade_id and e.step == ^step and e.direction == ^direction
      ),
      :count
    )
  end
end
