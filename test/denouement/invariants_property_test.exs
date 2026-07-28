defmodule Denouement.InvariantsPropertyTest do
  @moduledoc """
  The invariants held against interleavings nobody enumerated.

  Each run builds a random sequence of the things that go wrong in production —
  a worker dying mid-step, a bank redelivering a webhook, a company exercising
  its right of first refusal, a transfer agent that never answers — applies them
  to a live saga, and asserts all five invariants after every one.

  The generated sequences matter more than their length. Five events across six
  steps with retries and unwinds is a large space of orderings, and none of them
  are orderings anybody sat down and thought of.
  """

  use Denouement.DataCase, async: false
  use ExUnitProperties

  alias Denouement.Chaos
  alias Denouement.Invariants
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Ledger.Posting
  alias Denouement.Saga.Worker
  alias Denouement.Trade
  alias Denouement.Trades

  @faults [
    :kill_worker_mid_step,
    :bank_failure,
    :esign_failure,
    :rofr_rejection,
    :transfer_agent_timeout,
    :release_failure
  ]

  property "no interleaving of crashes, redeliveries and rejections breaks the ledger" do
    check all(events <- list_of(event(), min_length: 1, max_length: 5), max_runs: 200) do
      reset()

      trade = start_trade()
      drain()

      Enum.each(events, fn event ->
        apply_event(event, trade)
        drain()
        assert_invariants(events, event)
      end)

      assert Trades.get!(trade.id) |> Trade.terminal?(),
             "the saga must always come to rest: #{inspect(events)}"
    end
  end

  defp event do
    one_of([
      tuple({constant(:arm), member_of(@faults)}),
      constant(:replay_webhook),
      constant(:start_another_trade)
    ])
  end

  defp apply_event({:arm, :kill_worker_mid_step}, trade) do
    Chaos.arm_once(:kill_worker_mid_step, trade.id)
  end

  defp apply_event({:arm, fault}, trade), do: Chaos.arm(fault, trade.id)

  defp apply_event(:replay_webhook, _trade) do
    case Denouement.Demo.replay_target() do
      nil -> :ok
      target -> Denouement.Demo.replay_last_webhook(target)
    end
  end

  defp apply_event(:start_another_trade, _trade), do: start_trade()

  defp assert_invariants(events, current) do
    for check <- Invariants.check_all() do
      assert check.status == :ok,
             """
             #{check.id} (#{check.label}) failed after #{inspect(current)}
             sequence: #{inspect(events)}
             detail:   #{check.detail}
             """
    end
  end

  defp start_trade do
    trade =
      Trades.create!(%{
        buyer_id: "buyer-1",
        seller_id: "seller-1",
        company: "Northwind",
        shares: 100,
        price: Decimal.new("37.50"),
        fee_bps: 250
      })

    {:ok, _job} = Worker.enqueue(trade.id)
    trade
  end

  defp drain do
    Oban.drain_queue(queue: :saga, with_recursion: true, with_scheduled: true, with_safety: true)
  end

  defp reset do
    Chaos.reset()
    Repo.delete_all(Posting)
    Repo.delete_all(JournalEntry)
    Repo.delete_all(Oban.Job)
    Repo.delete_all(Trade)
    Repo.update_all(Denouement.Ledger.Account, set: [opening_balance: Decimal.new("0.00")])
  end
end
