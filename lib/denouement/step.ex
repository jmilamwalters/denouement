defmodule Denouement.Step do
  @moduledoc """
  The contract every saga step implements.

  `commit/1` and `revert/1` live next to each other in every step module
  and are written at the same sitting. An undo bolted on after an incident is a
  different, and worse, artifact than one designed alongside the do.
  """

  alias Denouement.Ledger
  alias Denouement.Trade

  @doc "Performs the step's outward effect, then posts its ledger entry, if any."
  @callback commit(Trade.t()) :: :ok | {:error, term}

  @doc """
  Reverses it. Every step defines one, including the steps whose reversal is
  nothing at all — an intentional no-op and a forgotten undo look identical at
  runtime and completely different in review.
  """
  @callback revert(Trade.t()) :: :ok | {:error, term}

  @doc """
  Whether this step can be undone at all.

  False past the saga's pivot point, where a third party has already acted on
  our instruction and no amount of local bookkeeping takes it back.
  """
  @callback revertible?() :: boolean

  @doc "The signed legs this step posts. Empty for steps that only coordinate."
  @callback legs(Trade.t()) :: [Ledger.leg()]

  @doc """
  How many times this step is worth trying before the saga treats the failure
  as real. A slow transfer agent deserves more patience than a rejection from
  the issuer, which will say no just as firmly on the fourth attempt.
  """
  @callback max_attempts() :: pos_integer
end
