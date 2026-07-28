defmodule Denouement.RevertTest do
  @moduledoc """
  The saga run end to end against a real database and a real job queue, with a
  failure forced at each step in turn.

  Before the pivot the trade unwinds and the buyer is made whole. After it, the
  trade is parked — the only honest option once a third party has acted.
  """

  use Denouement.DataCase, async: false

  alias Denouement.Chaos
  alias Denouement.Invariants
  alias Denouement.Ledger
  alias Denouement.Saga.Worker
  alias Denouement.Trade
  alias Denouement.Trades

  setup do
    Chaos.reset()
    on_exit(&Chaos.reset/0)
    :ok
  end

  @revertible [
    {"escrow_funds", :bank_failure},
    {"execute_documents", :esign_failure},
    {"execute_rofr_waiver", :rofr_rejection},
    {"notify_transfer_agent", :transfer_agent_timeout}
  ]

  for {step, fault} <- @revertible do
    test "a failure at #{step} unwinds to refunded and leaves the buyer whole" do
      trade = settle_with_fault(unquote(fault))

      assert Trades.get!(trade.id).status == :refunded
      assert Decimal.equal?(postings_for(trade, "buyer_cash"), Decimal.new(0))
      assert Decimal.equal?(postings_for(trade, "escrow"), Decimal.new(0))
      assert Decimal.equal?(Ledger.balances()["buyer_cash"], Trade.gross(trade))
      assert Enum.all?(Invariants.check_all(), &(&1.status == :ok))
    end
  end

  test "a failure past the pivot parks the trade without attempting to unwind" do
    trade = settle_with_fault(:release_failure)
    parked = Trades.get!(trade.id)

    assert parked.status == :requires_intervention
    refute Enum.any?(parked.step_log, &(&1["direction"] == "revert"))

    assert Decimal.equal?(postings_for(trade, "escrow"), Trade.gross(trade)),
           "the money is still sitting in escrow, which is what the human is for"

    assert Enum.all?(Invariants.check_all(), &(&1.status == :ok))
  end

  test "an unwound trade is indistinguishable from one that never ran" do
    trade = settle_with_fault(:rofr_rejection)

    assert Decimal.equal?(Ledger.balances()["escrow"], Decimal.new(0))
    assert Decimal.equal?(Ledger.balances()["seller_cash"], Decimal.new(0))
    assert Decimal.equal?(Ledger.balances()["platform_fees"], Decimal.new(0))
    assert Trades.get!(trade.id).status == :refunded
  end

  defp settle_with_fault(fault) do
    trade =
      Trades.create!(%{
        buyer_id: "buyer-1",
        seller_id: "seller-1",
        company: "Northwind",
        shares: 120,
        price: Decimal.new("83.25"),
        fee_bps: 225
      })

    Chaos.arm(fault, trade.id)
    {:ok, _job} = Worker.enqueue(trade.id)
    Oban.drain_queue(queue: :saga, with_recursion: true, with_scheduled: true)

    trade
  end

  defp postings_for(trade, account) do
    Repo.one(
      from p in Denouement.Ledger.Posting,
        join: e in Denouement.Ledger.JournalEntry,
        on: e.id == p.journal_entry_id,
        join: a in Denouement.Ledger.Account,
        on: a.id == p.account_id,
        where: e.trade_id == ^trade.id and a.name == ^account,
        select: coalesce(sum(p.amount), 0)
    )
  end
end
