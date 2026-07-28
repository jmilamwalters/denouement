defmodule Denouement.Invariants.Reconciliation do
  @moduledoc """
  Invariant I4: every trade's postings match the net effect its step log implies.

  The step log records what actually completed, and each step declares the legs
  it moves. Multiplying one by the other gives the ledger this trade ought to
  have. Anything else — a step that posted twice, an unwind that stopped
  halfway — shows up here as a named account on a named trade.

  This is the invariant a duplicate entry cannot survive, and the reason it is
  worth more than conservation.
  """

  import Ecto.Query

  alias Denouement.Ledger.Account
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Ledger.Posting
  alias Denouement.Repo
  alias Denouement.Steps
  alias Denouement.Trade

  @zero Decimal.new(0)

  def check do
    actual = actual_by_trade()

    Repo.all(Trade)
    |> Enum.flat_map(fn trade ->
      discrepancies(trade, expected(trade), Map.get(actual, trade.id, %{}))
    end)
    |> case do
      [] -> :ok
      found -> {:violated, Enum.join(found, "; ")}
    end
  end

  defp discrepancies(trade, expected, actual) do
    (Map.keys(expected) ++ Map.keys(actual))
    |> Enum.uniq()
    |> Enum.reject(fn account ->
      Decimal.equal?(Map.get(expected, account, @zero), Map.get(actual, account, @zero))
    end)
    |> Enum.map(fn account ->
      "trade #{trade.id} #{account}: expected #{Map.get(expected, account, @zero)}, " <>
        "posted #{Map.get(actual, account, @zero)}"
    end)
  end

  defp expected(%Trade{step_log: log} = trade) do
    log
    |> Enum.filter(&(&1["result"] == "ok"))
    |> Enum.reduce(%{}, fn %{"step" => step, "direction" => direction}, totals ->
      step
      |> Steps.legs(trade)
      |> Enum.reduce(totals, fn {account, amount}, acc ->
        Map.update(
          acc,
          account,
          signed(direction, amount),
          &Decimal.add(&1, signed(direction, amount))
        )
      end)
    end)
  end

  # A revert posts the reverse of what its step posted.
  defp signed("commit", amount), do: amount
  defp signed("revert", amount), do: Decimal.negate(amount)

  defp actual_by_trade do
    Repo.all(
      from p in Posting,
        join: e in JournalEntry,
        on: e.id == p.journal_entry_id,
        join: a in Account,
        on: a.id == p.account_id,
        group_by: [e.trade_id, a.name],
        select: {e.trade_id, a.name, sum(p.amount)}
    )
    |> Enum.group_by(&elem(&1, 0), fn {_trade_id, account, total} -> {account, total} end)
    |> Map.new(fn {trade_id, pairs} -> {trade_id, Map.new(pairs)} end)
  end
end
