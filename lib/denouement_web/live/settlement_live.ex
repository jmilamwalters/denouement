defmodule DenouementWeb.SettlementLive do
  @moduledoc """
  The whole screen. Three panels and a chaos toolbar.

  Nothing here polls. Every worker broadcasts on one PubSub topic and this view
  reloads what it shows in response — including the invariants, which are
  recomputed from scratch on each tick.
  """

  use DenouementWeb, :live_view

  import DenouementWeb.Panels.Invariants, only: [invariant_panel: 1]
  import DenouementWeb.Panels.Journal, only: [journal: 1]
  import DenouementWeb.Panels.Toolbar, only: [toolbar: 1]
  import DenouementWeb.Panels.TradeRail, only: [trade_rail: 1]

  alias Denouement.Chaos
  alias Denouement.Demo
  alias Denouement.Events
  alias Denouement.Invariants
  alias Denouement.Ledger
  alias Denouement.Trades

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Events.subscribe()
    {:ok, load(socket)}
  end

  @impl true
  def handle_info(:trades_changed, socket), do: {:noreply, load(socket)}

  @impl true
  def handle_event("queue_trades", %{"count" => count}, socket) do
    Demo.queue(String.to_integer(count))
    {:noreply, load(socket)}
  end

  def handle_event("kill_worker", _params, socket) do
    {:noreply, arm(socket, &Chaos.arm_once/2, :kill_worker_mid_step, "escrow_funds")}
  end

  def handle_event("transfer_agent_timeout", _params, socket) do
    {:noreply, arm(socket, &Chaos.arm/2, :transfer_agent_timeout, "notify_transfer_agent")}
  end

  def handle_event("rofr_rejection", _params, socket) do
    {:noreply, arm(socket, &Chaos.arm/2, :rofr_rejection, "execute_rofr_waiver")}
  end

  def handle_event("replay_webhook", _params, socket) do
    case Demo.replay_target() do
      nil -> {:noreply, note(socket, "No trade has moved money yet.")}
      trade -> {:noreply, replay(socket, trade)}
    end
  end

  def handle_event("toggle_guard", _params, socket) do
    disabled = Chaos.toggle_idempotency_guard()
    {:noreply, socket |> assign(guard_disabled: disabled) |> note(guard_note(disabled))}
  end

  defp arm(socket, arming, fault, step) do
    case Demo.target(step) do
      nil ->
        note(socket, "No trade is in flight before #{step}.")

      trade ->
        arming.(fault, trade.id)
        note(socket, "Armed #{fault} on trade ##{trade.id}.")
    end
  end

  defp replay(socket, trade) do
    Demo.replay_last_webhook(trade)
    load(note(socket, "Redelivered the bank's webhook for trade ##{trade.id}."))
  end

  defp guard_note(true), do: "Guard OFF — keys now carry the attempt number."
  defp guard_note(false), do: "Guard ON — keys are stable across retries."

  defp note(socket, message), do: assign(socket, note: message)

  defp load(socket) do
    assign(socket,
      trades: Trades.list(),
      entries: Ledger.recent_entries(24),
      checks: Invariants.check_all(),
      guard_disabled: Chaos.idempotency_disabled?(),
      note: Map.get(socket.assigns, :note)
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex h-screen flex-col gap-3 p-4">
      <.toolbar guard_disabled={@guard_disabled} note={@note} />

      <div class="grid min-h-0 flex-1 grid-cols-1 gap-3 lg:grid-cols-[minmax(0,5fr)_minmax(0,4fr)_22rem]">
        <.trade_rail trades={@trades} />
        <.journal entries={@entries} />
        <.invariant_panel checks={@checks} />
      </div>
    </div>
    """
  end
end
