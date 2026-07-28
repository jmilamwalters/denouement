defmodule Denouement.Steps.ExecuteRofrWaiver do
  @moduledoc """
  Obtains the issuing company's waiver of its right of first refusal.

  The step that most often kills a trade, and it kills it after the buyer's
  money has already moved into escrow. There is no rolling back a wire, so the
  saga unwinds instead.
  """

  @behaviour Denouement.Step

  alias Denouement.ExternalService
  alias Denouement.Idempotency
  alias Denouement.Trade

  @step "execute_rofr_waiver"

  @impl true
  def commit(%Trade{} = trade) do
    key = Idempotency.build_stable_key(trade.id, @step, :commit)

    with {:ok, _waiver} <-
           ExternalService.call(:issuer, key, trade.id, :rofr_rejection, :rofr_exercised),
         do: :ok
  end

  @doc """
  Deliberately nothing.

  Asking for a waiver leaves nothing behind to undo — no document, no ledger
  entry, no instruction at a third party. This clause exists so that a reader
  can tell the difference between a reversal that is unnecessary and one that
  was forgotten. At runtime those two look identical.
  """
  @impl true
  def revert(%Trade{}), do: :ok

  @impl true
  def revertible?, do: true

  @doc "A company that has exercised its right of first refusal will say so again."
  @impl true
  def max_attempts, do: 2

  @doc "External coordination only. No money moves at this step."
  @impl true
  def legs(%Trade{}), do: []
end
