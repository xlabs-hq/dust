defmodule Dust.Billing.StripeConfigTest do
  use ExUnit.Case, async: true

  alias Dust.Billing.StripeConfig

  test "configured? is true with test config" do
    assert StripeConfig.configured?()
  end

  test "price_id resolves plan/interval pairs" do
    assert StripeConfig.price_id("pro", "month") == "price_pro_monthly_test"
    assert StripeConfig.price_id("team", "year") == "price_team_yearly_test"
    assert StripeConfig.price_id("enterprise", "month") == nil
  end

  test "plan_for_price reverse-maps known prices" do
    assert StripeConfig.plan_for_price("price_pro_monthly_test") == {:ok, "pro"}
    assert StripeConfig.plan_for_price("price_pro_yearly_test") == {:ok, "pro"}
    assert StripeConfig.plan_for_price("price_team_monthly_test") == {:ok, "team"}
    assert StripeConfig.plan_for_price("price_someone_elses") == :error
    assert StripeConfig.plan_for_price(nil) == :error
  end
end
