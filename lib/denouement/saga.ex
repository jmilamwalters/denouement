defmodule Denouement.Saga do
  @moduledoc """
  The saga's decision, as a pure function over its recorded history.

  `advance/1` reads a step log and says what should happen next. It performs no
  I/O, holds no state, and never asks what time it is, so every failure and
  unwind path in the system can be tested without a database, a job queue or a
  clock. The worker that calls it does the I/O and nothing else.
  """

  alias Denouement.Saga.State
  alias Denouement.Steps

  @type action ::
          {:continue, String.t()}
          | {:compensate, String.t()}
          | {:done, :settled | :refunded | :requires_intervention}

  @doc """
  Decides the next action from what has already happened.

  A failed compensation is the one case with nowhere left to go: the unwind
  itself broke, so the trade is parked for a human rather than retried into a
  worse state.
  """
  @spec advance(State.t()) :: action
  def advance(%State{log: log}) do
    case {failed(log, :compensate), failed(log, :execute)} do
      {nil, nil} -> forward(log)
      {nil, step} -> unwind(step, log)
      {_broken_unwind, _} -> {:done, :requires_intervention}
    end
  end

  defp forward(log) do
    done = completed(log, :execute)

    case Enum.find(Steps.order(), &(&1 not in done)) do
      nil -> {:done, :settled}
      step -> {:continue, step}
    end
  end

  # Past the pivot point a third party has already acted on our instruction, so
  # there is no unwind to run. Park the trade and raise it for a human.
  defp unwind(failed_step, log) do
    if Steps.module(failed_step).compensable?() do
      compensate_next(log)
    else
      {:done, :requires_intervention}
    end
  end

  # Only steps that succeeded have anything to undo, and they are undone in the
  # reverse of the order they ran.
  defp compensate_next(log) do
    undone = completed(log, :compensate)

    log
    |> completed(:execute)
    |> Enum.reverse()
    |> Enum.find(&(&1 not in undone))
    |> case do
      nil -> {:done, :refunded}
      step -> {:compensate, step}
    end
  end

  defp completed(log, direction) do
    for %{step: step, direction: ^direction, result: :ok} <- log, do: step
  end

  defp failed(log, direction) do
    Enum.find_value(log, fn
      %{step: step, direction: ^direction, result: :error} -> step
      _ -> nil
    end)
  end
end
