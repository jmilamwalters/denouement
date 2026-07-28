defmodule Denouement.IdempotencyTest do
  @moduledoc """
  The same duplicate delivery, run twice: once against the key that is stable
  across retries, once against the key that folds the attempt number in.

  One term of difference in a string, and the second run charges the buyer twice.
  """

  use Denouement.DataCase, async: false

  alias Denouement.Ledger.JournalEntry
  alias Denouement.Saga.Worker
  alias Denouement.{Chaos, Demo, Idempotency, Invariants, Trades}

  setup do
    Chaos.reset()
    on_exit(&Chaos.reset/0)

    trade =
      Trades.create!(%{
        buyer_id: "buyer-1",
        seller_id: "seller-1",
        company: "Northwind",
        shares: 200,
        price: Decimal.new("45.50"),
        fee_bps: 200
      })

    {:ok, _job} = Worker.enqueue(trade.id)
    Oban.drain_queue(queue: :saga, with_recursion: true, with_scheduled: true)

    {:ok, trade: Trades.get!(trade.id)}
  end

  describe "key construction" do
    test "the stable key does not change between attempts" do
      assert Idempotency.build_stable_key(7, "escrow_funds", :execute) ==
               Idempotency.build_stable_key(7, "escrow_funds", :execute)
    end

    test "the unsafe key changes on every attempt, which is the whole bug" do
      refute Idempotency.build_unsafe_key(7, "escrow_funds", :execute, 1) ==
               Idempotency.build_unsafe_key(7, "escrow_funds", :execute, 2)
    end
  end

  describe "replaying a delivery with the guard on" do
    test "writes nothing and leaves every invariant green", %{trade: trade} do
      before = Repo.aggregate(JournalEntry, :count)

      assert :ok = Demo.replay_last_webhook(trade)

      assert Repo.aggregate(JournalEntry, :count) == before
      assert Enum.all?(Invariants.check_all(), &(&1.status == :ok))
    end
  end

  describe "replaying a delivery with the guard off" do
    test "writes a duplicate that conservation cannot see", %{trade: trade} do
      before = Repo.aggregate(JournalEntry, :count)
      assert Chaos.toggle_idempotency_guard() == true

      assert :ok = Demo.replay_last_webhook(trade)

      assert Repo.aggregate(JournalEntry, :count) == before + 1

      status = Map.new(Invariants.check_all(), &{&1.id, &1.status})

      assert status.i1 == :ok
      assert status.i2 == :ok
      assert status.i3 == :violated
      assert status.i4 == :violated
      assert status.i5 == :violated
    end
  end
end
