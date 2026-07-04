defmodule DustWeb.StripeWebhookControllerTest do
  use DustWeb.ConnCase, async: true
  use Oban.Testing, repo: Dust.Repo

  alias Dust.Billing.StripeEvent
  alias Dust.Repo

  @webhook_secret "whsec_test_secret"

  defp event_payload(event_id) do
    Jason.encode!(%{
      "id" => event_id,
      "object" => "event",
      "type" => "customer.subscription.updated",
      "data" => %{"object" => %{"id" => "sub_test_1", "object" => "subscription"}}
    })
  end

  defp sign(payload, secret \\ @webhook_secret) do
    timestamp = System.system_time(:second)

    signature =
      :hmac
      |> :crypto.mac(:sha256, secret, "#{timestamp}.#{payload}")
      |> Base.encode16(case: :lower)

    "t=#{timestamp},v1=#{signature}"
  end

  defp post_webhook(conn, payload, signature) do
    conn
    |> put_req_header("content-type", "application/json")
    |> put_req_header("stripe-signature", signature)
    |> post(~p"/webhooks/stripe", payload)
  end

  test "records the event and enqueues processing", %{conn: conn} do
    payload = event_payload("evt_valid_1")
    conn = post_webhook(conn, payload, sign(payload))

    assert response(conn, 200)

    event = Repo.get_by!(StripeEvent, stripe_event_id: "evt_valid_1")
    assert event.type == "customer.subscription.updated"
    assert event.payload["data"]["object"]["id"] == "sub_test_1"
    assert event.processed_at == nil

    assert_enqueued(
      worker: Dust.Workers.StripeEventProcessor,
      args: %{"stripe_event_id" => "evt_valid_1"}
    )
  end

  test "duplicate deliveries are acked without a second job", %{conn: conn} do
    payload = event_payload("evt_dup_1")

    assert response(post_webhook(conn, payload, sign(payload)), 200)
    assert response(post_webhook(conn, payload, sign(payload)), 200)

    assert Repo.aggregate(StripeEvent, :count) >= 1
    assert [%StripeEvent{}] = Repo.all_by(StripeEvent, stripe_event_id: "evt_dup_1")

    jobs = all_enqueued(worker: Dust.Workers.StripeEventProcessor)
    assert Enum.count(jobs, &(&1.args["stripe_event_id"] == "evt_dup_1")) == 1
  end

  test "rejects a bad signature", %{conn: conn} do
    payload = event_payload("evt_bad_sig")
    conn = post_webhook(conn, payload, sign(payload, "whsec_wrong"))

    assert response(conn, 400)
    assert Repo.get_by(StripeEvent, stripe_event_id: "evt_bad_sig") == nil
  end

  test "rejects a missing signature header", %{conn: conn} do
    payload = event_payload("evt_no_sig")

    conn =
      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/webhooks/stripe", payload)

    assert response(conn, 400)
  end

  test "rejects a tampered payload", %{conn: conn} do
    payload = event_payload("evt_tampered")
    signature = sign(payload)
    tampered = String.replace(payload, "sub_test_1", "sub_evil_9")

    conn = post_webhook(conn, tampered, signature)

    assert response(conn, 400)
    assert Repo.get_by(StripeEvent, stripe_event_id: "evt_tampered") == nil
  end
end
