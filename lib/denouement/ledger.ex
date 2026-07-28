defmodule Denouement.Ledger do
  @moduledoc """
  The only writer to `postings`.

  Every movement of money in this system passes through `post/1`, which refuses
  to write an entry whose legs do not sum to zero, and which relies on a unique
  index over `idempotency_key` to make a repeated attempt a no-op. The check
  therefore exists twice: once in application code you can read, and once in the
  database, where it holds even when the application code is wrong.
  """

  import Ecto.Query

  alias Denouement.Ledger.Account
  alias Denouement.Ledger.JournalEntry
  alias Denouement.Ledger.Posting
  alias Denouement.Repo

  @typedoc "One leg: an account name and a signed amount. Positive in, negative out."
  @type leg :: {String.t(), Decimal.t()}

  @type entry :: %{
          trade_id: integer,
          step: String.t(),
          direction: :commit | :revert,
          idempotency_key: String.t(),
          memo: String.t(),
          legs: [leg]
        }

  @zero Decimal.new(0)

  @doc """
  Writes a journal entry and its legs in one transaction.

  Returns `{:duplicate, entry}` when the idempotency key has already been used.
  That is a success rather than an error — it is the system declining to move
  money twice — but the caller and the demo both need to see which happened.
  """
  @spec post(entry) ::
          {:ok, JournalEntry.t()} | {:duplicate, JournalEntry.t()} | {:error, :unbalanced}
  def post(%{legs: legs} = entry) do
    if balanced?(legs), do: write(entry), else: {:error, :unbalanced}
  end

  @doc """
  Posts, treating a deduplicated entry as the success it is.

  A step retrying after a crash does not care whether this attempt wrote the
  entry or found it already there. It cares that the money moved exactly once.
  """
  @spec post_once(entry) :: :ok | {:error, :unbalanced}
  def post_once(entry) do
    case post(entry) do
      {:error, reason} -> {:error, reason}
      _written_or_deduplicated -> :ok
    end
  end

  @doc "The legs that undo an entry."
  @spec reverse([leg]) :: [leg]
  def reverse(legs) do
    Enum.map(legs, fn {account, amount} -> {account, Decimal.negate(amount)} end)
  end

  @doc "Current balance of every account: `opening_balance + Σ postings`."
  def balances do
    posted =
      from(p in Posting, group_by: p.account_id, select: {p.account_id, sum(p.amount)})
      |> Repo.all()
      |> Map.new()

    Account
    |> Repo.all()
    |> Map.new(fn account ->
      {account.name, Decimal.add(account.opening_balance, Map.get(posted, account.id, @zero))}
    end)
  end

  @doc "Journal entries, newest first, with their legs resolved to account names."
  def recent_entries(limit) do
    legs = from(p in Posting, join: a in assoc(p, :account), preload: [account: a])

    Repo.all(
      from e in JournalEntry,
        order_by: [desc: e.id],
        limit: ^limit,
        preload: [postings: ^legs]
    )
  end

  defp balanced?(legs) do
    legs
    |> Enum.reduce(@zero, fn {_account, amount}, sum -> Decimal.add(sum, amount) end)
    |> Decimal.equal?(@zero)
  end

  defp write(entry) do
    {:ok, result} =
      Repo.transaction(fn ->
        %JournalEntry{}
        |> Ecto.Changeset.change(Map.delete(entry, :legs))
        |> Repo.insert(on_conflict: :nothing, conflict_target: :idempotency_key)
        |> case do
          {:ok, %JournalEntry{id: nil}} ->
            {:duplicate, Repo.get_by!(JournalEntry, idempotency_key: entry.idempotency_key)}

          {:ok, written} ->
            {:ok, write_legs(written, entry.legs)}
        end
      end)

    result
  end

  defp write_legs(%JournalEntry{id: id} = written, legs) do
    now = DateTime.utc_now()
    ids = account_ids()

    rows =
      Enum.map(legs, fn {account, amount} ->
        %{
          journal_entry_id: id,
          account_id: Map.fetch!(ids, account),
          amount: amount,
          inserted_at: now
        }
      end)

    Repo.insert_all(Posting, rows)
    written
  end

  defp account_ids do
    from(a in Account, select: {a.name, a.id}) |> Repo.all() |> Map.new()
  end
end
