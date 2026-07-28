defmodule Denouement.Steps.ExecuteDocuments do
  @moduledoc "Collects both parties' signatures at the e-sign provider."

  @behaviour Denouement.Step

  alias Denouement.{ExternalService, Idempotency, Trade}

  @step "execute_documents"

  @impl true
  def execute(%Trade{} = trade) do
    with {:ok, _envelope} <-
           ExternalService.call(
             :esign,
             key(trade, :execute),
             trade.id,
             :esign_failure,
             :envelope_rejected
           ),
         do: :ok
  end

  @impl true
  def compensate(%Trade{} = trade) do
    with {:ok, _envelope} <- ExternalService.call(:esign, key(trade, :compensate)), do: :ok
  end

  @impl true
  def compensable?, do: true

  @impl true
  def max_attempts, do: 3

  @doc "External coordination only. No money moves at this step."
  @impl true
  def legs(%Trade{}), do: []

  defp key(trade, direction), do: Idempotency.build_stable_key(trade.id, @step, direction)
end
