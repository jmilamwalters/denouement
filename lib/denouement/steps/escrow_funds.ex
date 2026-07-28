defmodule Denouement.Steps.EscrowFunds do
  @moduledoc """
  Moves the buyer's consideration into escrow.

  The first step that touches money, and therefore the first one that can leave
  the system inconsistent if it half-succeeds.
  """

  @behaviour Denouement.Step

  alias Denouement.Chaos
  alias Denouement.ExternalService
  alias Denouement.Idempotency
  alias Denouement.Ledger
  alias Denouement.Trade

  @step "escrow_funds"

  @impl true
  def commit(%Trade{} = trade) do
    key = Idempotency.key(trade.id, @step, :commit)

    with {:ok, reference} <-
           ExternalService.call(:bank, key, trade.id, :bank_failure, :bank_declined) do
      Chaos.maybe_kill(trade.id)
      post(trade, :commit, key, legs(trade), "Escrow funds · #{reference}")
    end
  end

  @impl true
  def revert(%Trade{} = trade) do
    key = Idempotency.key(trade.id, @step, :revert)

    with {:ok, reference} <- ExternalService.call(:bank, key) do
      post(trade, :revert, key, Ledger.reverse(legs(trade)), "Refund buyer · #{reference}")
    end
  end

  @impl true
  def revertible?, do: true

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
