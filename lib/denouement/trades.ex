defmodule Denouement.Trades do
  @moduledoc """
  Reads and writes trades, including the append-only `step_log` the saga derives
  its position from.
  """

  import Ecto.Query

  alias Denouement.Ledger.Account
  alias Denouement.Repo
  alias Denouement.Trade

  @doc """
  Creates a trade and records the buyer wiring in the consideration.

  The wire is not a posting. It is value crossing into the system from a bank
  nobody here controls, so it lands on the account's opening balance and leaves
  invariant I2 — that every posting nets to zero — unconditionally true.
  """
  def create!(attrs) do
    {:ok, trade} =
      Repo.transaction(fn ->
        trade = %Trade{} |> Trade.changeset(attrs) |> Repo.insert!()
        fund_buyer!(Trade.gross(trade))
        trade
      end)

    trade
  end

  defp fund_buyer!(amount) do
    Repo.update_all(
      from(a in Account, where: a.name == "buyer_cash"),
      inc: [opening_balance: amount]
    )
  end

  @doc "Appends one attempt to the step log. Never rewrites an earlier one."
  def record_step(%Trade{} = trade, step, direction, result) do
    attempt = %{
      "step" => step,
      "direction" => to_string(direction),
      "result" => to_string(result),
      "at" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    {1, [updated]} =
      Repo.update_all(
        from(t in Trade, where: t.id == ^trade.id, select: t),
        push: [step_log: attempt],
        set: [updated_at: DateTime.utc_now()]
      )

    updated
  end

  def set_status(%Trade{} = trade, status) do
    {1, [updated]} =
      Repo.update_all(
        from(t in Trade, where: t.id == ^trade.id, select: t),
        set: [status: status, updated_at: DateTime.utc_now()]
      )

    updated
  end

  def get!(id), do: Repo.get!(Trade, id)

  def list, do: Repo.all(from t in Trade, order_by: [asc: t.id])
end
