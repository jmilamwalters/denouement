defmodule Denouement.Steps.NotifyTransferAgent do
  @moduledoc """
  Has the transfer agent amend the company's cap table.

  This is the saga's pivot point. The step itself can still be reversed, by
  filing a correcting entry, but everything after it cannot: once escrow has
  been released, no instruction of ours brings it back.
  """

  @behaviour Denouement.Step

  alias Denouement.{ExternalService, Idempotency, Trade}

  @step "notify_transfer_agent"

  @impl true
  def execute(%Trade{} = trade) do
    key = Idempotency.build_stable_key(trade.id, @step, :execute)

    with {:ok, _filing} <-
           ExternalService.call(:transfer_agent, key, trade.id, :transfer_agent_timeout, :timeout),
         do: :ok
  end

  @impl true
  def compensate(%Trade{} = trade) do
    key = Idempotency.build_stable_key(trade.id, @step, :compensate)

    with {:ok, _reversal} <- ExternalService.call(:transfer_agent, key), do: :ok
  end

  @impl true
  def compensable?, do: true

  @impl true
  def max_attempts, do: 3

  @doc "External coordination only. No money moves at this step."
  @impl true
  def legs(%Trade{}), do: []
end
