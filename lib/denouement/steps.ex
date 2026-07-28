defmodule Denouement.Steps do
  @moduledoc """
  The saga's step sequence and the lookup from a logged step name to its module.

  Everything here is pure data and pure functions, which is what lets
  `Denouement.Saga.advance/1` consult it without reaching for a database.
  """

  alias Denouement.Steps.{
    EscrowFunds,
    ExecuteDocuments,
    ExecuteRofrWaiver,
    NotifyTransferAgent,
    ReleaseToSeller,
    Settle
  }

  # Volunteered flaw: this belongs in the database, not in a module attribute.
  # Compliance should be able to insert a step without a deploy.
  @sequence [
    {"escrow_funds", EscrowFunds},
    {"execute_documents", ExecuteDocuments},
    {"execute_rofr_waiver", ExecuteRofrWaiver},
    {"notify_transfer_agent", NotifyTransferAgent},
    {"release_to_seller", ReleaseToSeller},
    {"settle", Settle}
  ]

  @order Enum.map(@sequence, &elem(&1, 0))
  @modules Map.new(@sequence)

  def order, do: @order

  def first, do: hd(@order)

  def last, do: List.last(@order)

  def module(step), do: Map.fetch!(@modules, step)

  def legs(step, trade), do: module(step).legs(trade)

  def next(step) do
    case Enum.drop_while(@order, &(&1 != step)) do
      [^step, following | _] -> following
      [^step] -> nil
    end
  end

  def previous(step) do
    case Enum.take_while(@order, &(&1 != step)) do
      [] -> nil
      earlier -> List.last(earlier)
    end
  end
end
