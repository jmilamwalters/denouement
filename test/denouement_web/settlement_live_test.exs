defmodule DenouementWeb.SettlementLiveTest do
  @moduledoc """
  The demo, driven through the real event handlers.

  Act one: trades run under a forced failure and every invariant stays green.
  Act two: the guard comes off, one webhook is redelivered, and conservation
  keeps insisting everything is fine while three other invariants disagree.
  """

  use DenouementWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Denouement.Chaos

  setup do
    Chaos.reset()
    on_exit(&Chaos.reset/0)
    :ok
  end

  test "mounts with every invariant green and no trades", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert render(view) =~ "Every posting nets to zero"
    assert green_count(view) == 5
  end

  test "queued trades settle under a ROFR rejection with every invariant green", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    render_click(view, "queue_trades", %{"count" => "20"})
    render_click(view, "rofr_rejection")
    drain()

    html = render(view)

    assert html =~ "refunded", "the rejected trade must have unwound"
    assert html =~ "settled", "the others must have gone through"
    assert green_count(view) == 5
  end

  test "the guard toggle announces which key it is handing out", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert render(view) =~ "Idempotency guard: ON"

    assert render_click(view, "toggle_guard") =~ "⚠ Idempotency guard: OFF"
    assert render(view) =~ "keys now carry the attempt number"
  end

  test "with the guard off, a redelivered webhook reddens I3, I4 and I5 only", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    render_click(view, "queue_trades", %{"count" => "1"})
    drain()

    render_click(view, "toggle_guard")
    render_click(view, "replay_webhook")

    html = render(view)

    assert html =~ "floor", "an account has been driven through its floor"
    assert html =~ "commit entries for", "one step has two entries where it should have one"
    assert html =~ "posted", "the trade no longer matches what its step log implies"

    assert green_count(view) == 2,
           "I1 and I2 cannot see a duplicate, because a duplicate is perfectly balanced"
  end

  defp drain do
    Oban.drain_queue(queue: :saga, with_recursion: true, with_scheduled: true, with_safety: true)
  end

  defp green_count(view) do
    view
    |> render()
    |> then(&Regex.scan(~r/text-emerald-400">\s*✓/, &1))
    |> length()
  end
end
