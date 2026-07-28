defmodule Denouement.Steps.ReleaseToSeller do
  @moduledoc """
  Releases escrow to the seller, net of the platform fee.

  Past the pivot point. By the time this runs the cap table has already been
  amended at the transfer agent, so a failure here cannot be unwound — it is
  parked for a human instead.
  """

  @behaviour Denouement.Step

  alias Denouement.ExternalService
  alias Denouement.Idempotency
  alias Denouement.Ledger
  alias Denouement.Trade

  @step "release_to_seller"

  @impl true
  def commit(%Trade{} = trade) do
    key = Idempotency.key(trade.id, @step, :commit)

    with {:ok, reference} <-
           ExternalService.call(:bank, key, trade.id, :release_failure, :bank_declined) do
      Ledger.post_once(%{
        trade_id: trade.id,
        step: @step,
        direction: :commit,
        idempotency_key: key,
        memo: "Release to seller · #{reference}",
        legs: legs(trade)
      })
    end
  end

  @impl true
  def revert(%Trade{}), do: {:error, :not_revertible}

  @impl true
  def revertible?, do: false

  @impl true
  def max_attempts, do: 3

  @doc """
  Three legs, and the only place in the saga where rounding can break an entry.

  `gross` and `fee` each round to cents on their own. The seller's leg is then
  derived by subtraction rather than rounded a third time, so the legs sum to
  exactly zero and invariant I1 holds by construction rather than by luck.
  """
  @impl true
  def legs(%Trade{} = trade) do
    [
      {"escrow", Decimal.negate(Trade.gross(trade))},
      {"seller_cash", Trade.net_to_seller(trade)},
      {"platform_fees", Trade.fee(trade)}
    ]
  end
end
