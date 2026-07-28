defmodule Denouement.Steps.ExecuteDocuments do
  @moduledoc "Collects both parties' signatures at the e-sign provider."

  @behaviour Denouement.Step

  alias Denouement.ExternalService
  alias Denouement.Idempotency
  alias Denouement.Trade

  @step "execute_documents"

  @impl true
  def commit(%Trade{} = trade) do
    with {:ok, _envelope} <-
           ExternalService.call(
             :esign,
             key(trade, :commit),
             trade.id,
             :esign_failure,
             :envelope_rejected
           ),
         do: :ok
  end

  @impl true
  def revert(%Trade{} = trade) do
    with {:ok, _envelope} <- ExternalService.call(:esign, key(trade, :revert)), do: :ok
  end

  @impl true
  def revertible?, do: true

  @impl true
  def max_attempts, do: 3

  @doc "External coordination only. No money moves at this step."
  @impl true
  def legs(%Trade{}), do: []

  defp key(trade, direction), do: Idempotency.build_stable_key(trade.id, @step, direction)
end
