defmodule Denouement.Demo do
  @moduledoc """
  Trade generation for the demo. Not part of the settlement engine.
  """

  alias Denouement.Saga.Worker
  alias Denouement.Steps
  alias Denouement.Trade
  alias Denouement.Trades

  @companies ~w(Northwind Initech Umbrella Cyberdyne Soylent Tyrell Wayne Stark)

  def queue(count), do: Enum.map(1..count, &start_trade/1)

  def start_trade(n) do
    trade =
      Trades.create!(%{
        buyer_id: "buyer-#{n}",
        seller_id: "seller-#{n}",
        company: Enum.random(@companies),
        shares: Enum.random(50..500),
        price: Enum.random(1_000..9_000) |> Decimal.new() |> Decimal.div(100),
        fee_bps: Enum.random([150, 175, 200, 250, 300])
      })

    {:ok, _job} = Worker.enqueue(trade.id)
    trade
  end

  @doc "The first trade still in flight that has not yet completed `step`."
  def target(step) do
    Trades.list()
    |> Enum.reject(&Trade.terminal?/1)
    |> Enum.find(fn trade -> not completed?(trade, step) end)
  end

  @doc "The most recent trade with money on the books, so there is a webhook to replay."
  def replay_target do
    Trades.list()
    |> Enum.filter(&moved_money?/1)
    |> List.last()
  end

  defp completed?(%Trade{step_log: log}, step) do
    Enum.any?(
      log,
      &(&1["step"] == step and &1["direction"] == "commit" and &1["result"] == "ok")
    )
  end

  defp moved_money?(%Trade{step_log: log} = trade) do
    Enum.any?(log, fn entry ->
      entry["result"] == "ok" and Steps.legs(entry["step"], trade) != []
    end)
  end

  @doc """
  Runs the last money-moving step again, exactly as a duplicate webhook delivery
  from the bank would.

  Only steps that move money have a webhook to redeliver, which is why this
  looks past the coordination steps for the last one that posted an entry.

  With the idempotency guard on, the correct outcome is that nothing happens —
  no new journal entry, no second transfer. The visible nothing is the feature.
  """
  def replay_last_webhook(%Trade{step_log: log} = trade) do
    log
    |> Enum.filter(&(&1["result"] == "ok" and Steps.legs(&1["step"], trade) != []))
    |> List.last()
    |> case do
      nil -> :nothing_to_replay
      %{"step" => step, "direction" => "commit"} -> Steps.module(step).commit(trade)
      %{"step" => step, "direction" => "revert"} -> Steps.module(step).revert(trade)
    end
  end
end
