defmodule Denouement.Invariants do
  @moduledoc """
  Five assertions about the ledger, evaluated together.

  I1 and I2 are the ones everybody writes. Both are blind to a duplicate journal
  entry, because a duplicate is perfectly balanced and creates no money — it
  moves the same money twice. I3, I4 and I5 are the ones that see it.
  """

  import Ecto.Query

  alias Denouement.Invariants.Reconciliation
  alias Denouement.Ledger
  alias Denouement.Ledger.Account
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Ledger.Posting
  alias Denouement.Repo

  @zero Decimal.new(0)

  @doc "Evaluates all five, in order, and returns one result per invariant."
  def check_all do
    [
      result(:i1, "Every entry's legs sum to zero", "Malformed writes", entries_balance()),
      result(:i2, "Every posting nets to zero", "Money created or destroyed", conservation()),
      result(:i3, "No account below its floor", "Double-charging", floors()),
      result(
        :i4,
        "Every trade reconciles",
        "Double-charging, partial unwind",
        Reconciliation.check()
      ),
      result(:i5, "One entry per step", "Broken idempotency", exactly_once())
    ]
  end

  defp result(id, label, catches, :ok) do
    %{id: id, label: label, catches: catches, status: :ok, detail: nil}
  end

  defp result(id, label, catches, {:violated, detail}) do
    %{id: id, label: label, catches: catches, status: :violated, detail: detail}
  end

  defp entries_balance do
    Repo.all(
      from p in Posting,
        group_by: p.journal_entry_id,
        having: sum(p.amount) != 0,
        select: p.journal_entry_id
    )
    |> case do
      [] -> :ok
      ids -> {:violated, "entries #{Enum.join(ids, ", ")} do not sum to zero"}
    end
  end

  defp conservation do
    total = Repo.one(from p in Posting, select: coalesce(sum(p.amount), 0))

    if Decimal.equal?(total, @zero) do
      :ok
    else
      {:violated, "postings across the system sum to #{total}, not zero"}
    end
  end

  defp floors do
    balances = Ledger.balances()

    Repo.all(Account)
    |> Enum.filter(&Decimal.lt?(Map.fetch!(balances, &1.name), &1.floor))
    |> case do
      [] ->
        :ok

      breached ->
        {:violated,
         Enum.map_join(breached, "; ", fn account ->
           "#{account.name} at #{Map.fetch!(balances, account.name)}, floor #{account.floor}"
         end)}
    end
  end

  defp exactly_once do
    Repo.all(
      from e in JournalEntry,
        group_by: [e.trade_id, e.step, e.direction],
        having: count(e.id) > 1,
        select: {e.trade_id, e.step, e.direction, count(e.id)}
    )
    |> case do
      [] ->
        :ok

      duplicated ->
        {:violated,
         Enum.map_join(duplicated, "; ", fn {trade_id, step, direction, count} ->
           "trade #{trade_id} has #{count} #{direction} entries for #{step}"
         end)}
    end
  end
end
