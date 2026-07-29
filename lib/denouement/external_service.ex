defmodule Denouement.ExternalService do
  @moduledoc """
  One stub for every third party the saga talks to: the bank, the e-sign
  provider, the issuing company, the transfer agent.

  Parameterised rather than written four times, because four near-identical
  stubs is padding. Each call takes a latency profile and, where the demo needs
  one, the fault that can make it fail.

  Calls are idempotent the way real payment APIs are: hand back the same key and
  you get the same reference, not a second transfer. That is what makes a retry
  after a mid-step crash safe on the far side as well as on ours.
  """

  alias Denouement.Chaos

  @latency %{
    bank: 300..320,
    esign: 180..200,
    issuer: 350..400,
    transfer_agent: 450..500
  }

  @doc "Calls a service with no fault armed against it."
  def call(service, key) do
    respond(service, key)
  end

  @doc "Calls a service that fails with `reason` when `fault` is armed for the trade."
  def call(service, key, trade_id, fault, reason) do
    if Chaos.fire?(fault, trade_id) do
      pause(service)
      {:error, reason}
    else
      respond(service, key)
    end
  end

  defp respond(service, key) do
    pause(service)
    {:ok, "#{service}-#{:erlang.phash2(key)}"}
  end

  # Third parties are slow, and the demo is more legible when they look it. The
  # test suite is not, and turns this off.
  defp pause(service) do
    if Application.get_env(:denouement, :external_latency, true) do
      Process.sleep(Enum.random(Map.fetch!(@latency, service)))
    end
  end
end
