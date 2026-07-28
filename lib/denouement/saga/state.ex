defmodule Denouement.Saga.State do
  @moduledoc """
  The saga's position, as a plain struct.

  Everything `Denouement.Saga.advance/1` needs to decide what happens next is in
  here, which is why the decision can be made without a database, a job queue or
  a clock — and why a worker that dies mid-flight loses nothing. The position
  lives in Postgres, not in a process.
  """

  alias Denouement.Trade

  @enforce_keys [:trade_id]
  defstruct [:trade_id, log: []]

  @type attempt :: %{
          step: String.t(),
          direction: :execute | :compensate,
          result: :ok | :error
        }

  @type t :: %__MODULE__{trade_id: integer, log: [attempt]}

  def from_trade(%Trade{id: id, step_log: log}) do
    %__MODULE__{trade_id: id, log: Enum.map(log, &decode/1)}
  end

  defp decode(%{"step" => step, "direction" => direction, "result" => result}) do
    %{
      step: step,
      direction: String.to_existing_atom(direction),
      result: String.to_existing_atom(result)
    }
  end
end
