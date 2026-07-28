defmodule Denouement.Steps.Settle do
  @moduledoc """
  Marks the trade settled.

  Nothing left to do and nothing left to undo — the money moved at the previous
  step and the cap table moved before that.
  """

  @behaviour Denouement.Step

  alias Denouement.Trade

  @impl true
  def execute(%Trade{}), do: :ok

  @impl true
  def compensate(%Trade{}), do: {:error, :not_compensable}

  @impl true
  def compensable?, do: false

  @impl true
  def max_attempts, do: 1

  @doc "Terminal marking only. No money moves at this step."
  @impl true
  def legs(%Trade{}), do: []
end
