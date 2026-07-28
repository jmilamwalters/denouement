defmodule Denouement.ChaosTest do
  @moduledoc """
  The nastiest window in the system: the bank has already moved the money and
  the ledger has not caught up. The worker dies there on purpose.

  Recovery is not a retry that happens to work. It is a retry that is safe
  because the far side deduplicates on the key we hand it and the unique index
  deduplicates on the same key here.
  """

  use Denouement.DataCase, async: false

  alias Denouement.Chaos
  alias Denouement.Invariants
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Saga.Worker
  alias Denouement.Trades

  setup do
    Chaos.reset()
    on_exit(&Chaos.reset/0)
    :ok
  end

  test "a worker killed between the bank call and the ledger write resumes and settles once" do
    trade = create_trade()
    Chaos.arm_once(:kill_worker_mid_step, trade.id)

    {:ok, _job} = Worker.enqueue(trade.id)
    Oban.drain_queue(queue: :saga, with_recursion: true, with_scheduled: true, with_safety: true)

    assert recorded_crash() =~ "before the ledger write",
           "the kill must actually have fired, or this test proves nothing"

    assert Trades.get!(trade.id).status == :settled
    assert Repo.aggregate(escrow_entries(trade), :count) == 1
    assert Enum.all?(Invariants.check_all(), &(&1.status == :ok))
  end

  test "the kill fires once, so the trade that follows it is untouched" do
    trade = create_trade()
    Chaos.arm_once(:kill_worker_mid_step, trade.id)

    assert Chaos.fire?(:kill_worker_mid_step, trade.id)
    refute Chaos.fire?(:kill_worker_mid_step, trade.id)
  end

  test "an armed fault keeps firing until it is disarmed" do
    trade = create_trade()
    Chaos.arm(:rofr_rejection, trade.id)

    assert Chaos.fire?(:rofr_rejection, trade.id)
    assert Chaos.fire?(:rofr_rejection, trade.id)

    Chaos.disarm(:rofr_rejection, trade.id)
    refute Chaos.fire?(:rofr_rejection, trade.id)
  end

  test "a fault armed for one trade does not touch another" do
    armed = create_trade()
    bystander = create_trade()

    Chaos.arm(:rofr_rejection, armed.id)

    refute Chaos.fire?(:rofr_rejection, bystander.id)
  end

  defp create_trade do
    Trades.create!(%{
      buyer_id: "buyer-1",
      seller_id: "seller-1",
      company: "Northwind",
      shares: 75,
      price: Decimal.new("64.00"),
      fee_bps: 250
    })
  end

  defp escrow_entries(trade) do
    from e in JournalEntry, where: e.trade_id == ^trade.id and e.step == "escrow_funds"
  end

  defp recorded_crash do
    Repo.all(from j in Oban.Job, select: j.errors)
    |> List.flatten()
    |> Enum.map_join(" ", & &1["error"])
  end
end
