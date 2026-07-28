defmodule Denouement.InvariantsTest do
  @moduledoc """
  The project's thesis, asserted before anything is built on top of it.

  Conservation — the invariant every engineer reaches for first — cannot see a
  duplicate journal entry, because a duplicate is perfectly balanced. The
  invariants that can see it are the ones nobody writes.
  """

  use Denouement.DataCase, async: false

  alias Denouement.Invariants
  alias Denouement.Ledger
  alias Denouement.Steps
  alias Denouement.Trades

  describe "a duplicate journal entry" do
    setup do
      trade =
        %{
          buyer_id: "buyer-1",
          seller_id: "seller-1",
          company: "Northwind",
          shares: 100,
          price: Decimal.new("10.00"),
          fee_bps: 250
        }
        |> Trades.create!()
        |> Trades.record_step("escrow_funds", :commit, :ok)

      {:ok, trade: trade}
    end

    test "leaves I1 and I2 green while I3, I4 and I5 go red", %{trade: trade} do
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key"))
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key:attempt-2"))

      status = statuses()

      assert status.i1 == :ok, "a duplicate entry is still internally balanced"
      assert status.i2 == :ok, "no money was created — it moved twice"

      assert status.i3 == :violated, "the buyer's cash is now below its floor"
      assert status.i4 == :violated, "the trade no longer matches what its step log implies"
      assert status.i5 == :violated, "two entries exist for one (trade, step, direction)"
    end

    test "names the trade and the step it broke", %{trade: trade} do
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key"))
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key:attempt-2"))

      detail = detail_for(:i5)

      assert detail =~ "trade #{trade.id}"
      assert detail =~ "escrow_funds"
    end

    test "names the account that fell through its floor", %{trade: trade} do
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key"))
      {:ok, _} = Ledger.post(escrow_entry(trade, "stable-key:attempt-2"))

      assert detail_for(:i3) =~ "buyer_cash"
    end
  end

  describe "a correctly posted trade" do
    test "holds all five invariants through escrow and release" do
      trade =
        %{
          buyer_id: "buyer-2",
          seller_id: "seller-2",
          company: "Initech",
          shares: 33,
          price: Decimal.new("101.37"),
          fee_bps: 175
        }
        |> Trades.create!()
        |> Trades.record_step("escrow_funds", :commit, :ok)
        |> Trades.record_step("release_to_seller", :commit, :ok)

      {:ok, _} = Ledger.post(escrow_entry(trade, "escrow"))
      {:ok, _} = Ledger.post(release_entry(trade, "release"))

      assert Enum.all?(Invariants.check_all(), &(&1.status == :ok))
    end
  end

  defp statuses, do: Map.new(Invariants.check_all(), &{&1.id, &1.status})

  defp detail_for(id) do
    Invariants.check_all()
    |> Enum.find(&(&1.id == id))
    |> Map.fetch!(:detail)
  end

  defp escrow_entry(trade, key) do
    entry(trade, Steps.EscrowFunds, "escrow_funds", key)
  end

  defp release_entry(trade, key) do
    entry(trade, Steps.ReleaseToSeller, "release_to_seller", key)
  end

  defp entry(trade, module, step, key) do
    %{
      trade_id: trade.id,
      step: step,
      direction: :commit,
      idempotency_key: key,
      memo: step,
      legs: module.legs(trade)
    }
  end
end
