defmodule Denouement.Steps.EscrowFunds do
  @moduledoc """
  Moves the buyer's consideration into escrow.

  The first step that touches money, and therefore the first one that can leave
  the system inconsistent if it half-succeeds.
  """

  @behaviour Denouement.Step

  alias Denouement.{Chaos, ExternalService, Idempotency, Ledger, Trade}

  @step "escrow_funds"

  @impl true
  def execute(%Trade{} = trade) do
    key = Idempotency.key(trade.id, @step, :execute)

    with {:ok, reference} <-
           ExternalService.call(:bank, key, trade.id, :bank_failure, :bank_declined) do
      Chaos.maybe_kill(trade.id)
      post(trade, :execute, key, legs(trade), "Escrow funds · #{reference}")
    end
  end

  @impl true
  def compensate(%Trade{} = trade) do
    key = Idempotency.key(trade.id, @step, :compensate)

    with {:ok, reference} <- ExternalService.call(:bank, key) do
      post(trade, :compensate, key, Ledger.reverse(legs(trade)), "Refund buyer · #{reference}")
    end
  end

  @impl true
  def compensable?, do: true

  @impl true
  def max_attempts, do: 3

  @impl true
  def legs(%Trade{} = trade) do
    gross = Trade.gross(trade)
    [{"buyer_cash", Decimal.negate(gross)}, {"escrow", gross}]
  end

  defp post(trade, direction, key, legs, memo) do
    Ledger.post_once(%{
      trade_id: trade.id,
      step: @step,
      direction: direction,
      idempotency_key: key,
      memo: memo,
      legs: legs
    })
  end
end
