defmodule Denouement.LedgerTest do
  use Denouement.DataCase, async: false

  alias Denouement.Ledger
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Ledger.Posting
  alias Denouement.Steps
  alias Denouement.Trades

  setup do
    trade =
      Trades.create!(%{
        buyer_id: "buyer-1",
        seller_id: "seller-1",
        company: "Northwind",
        shares: 40,
        price: Decimal.new("25.00"),
        fee_bps: 300
      })

    {:ok, trade: trade}
  end

  describe "post/1" do
    test "refuses an entry whose legs do not sum to zero, and writes nothing", %{trade: trade} do
      unbalanced = [{"buyer_cash", Decimal.new("-1000.00")}, {"escrow", Decimal.new("999.99")}]

      assert {:error, :unbalanced} = Ledger.post(entry(trade, "k1", unbalanced))
      assert Repo.aggregate(JournalEntry, :count) == 0
      assert Repo.aggregate(Posting, :count) == 0
    end

    test "writes the entry and every leg in one transaction", %{trade: trade} do
      legs = Steps.EscrowFunds.legs(trade)

      assert {:ok, %JournalEntry{id: id}} = Ledger.post(entry(trade, "k1", legs))
      assert Repo.aggregate(from(p in Posting, where: p.journal_entry_id == ^id), :count) == 2
    end

    test "writes a three-leg entry that balances after rounding", %{trade: trade} do
      legs = Steps.ReleaseToSeller.legs(trade)

      assert {:ok, %JournalEntry{id: id}} = Ledger.post(entry(trade, "k1", legs))
      assert Repo.aggregate(from(p in Posting, where: p.journal_entry_id == ^id), :count) == 3
      assert Decimal.equal?(sum_of(id), Decimal.new(0))
    end

    test "a repeated idempotency key moves no money a second time", %{trade: trade} do
      legs = Steps.EscrowFunds.legs(trade)

      assert {:ok, %JournalEntry{id: id}} = Ledger.post(entry(trade, "k1", legs))
      assert {:duplicate, %JournalEntry{id: ^id}} = Ledger.post(entry(trade, "k1", legs))

      assert Repo.aggregate(JournalEntry, :count) == 1
      assert Repo.aggregate(Posting, :count) == 2
    end
  end

  describe "balances/0" do
    test "nets the buyer's wired-in funds against what escrow took", %{trade: trade} do
      {:ok, _} = Ledger.post(entry(trade, "k1", Steps.EscrowFunds.legs(trade)))

      balances = Ledger.balances()

      assert Decimal.equal?(balances["buyer_cash"], Decimal.new(0))
      assert Decimal.equal?(balances["escrow"], Decimal.new("1000.00"))
    end
  end

  defp entry(trade, key, legs) do
    %{
      trade_id: trade.id,
      step: "escrow_funds",
      direction: :commit,
      idempotency_key: key,
      memo: "test",
      legs: legs
    }
  end

  defp sum_of(entry_id) do
    Repo.one(from p in Posting, where: p.journal_entry_id == ^entry_id, select: sum(p.amount))
  end
end
