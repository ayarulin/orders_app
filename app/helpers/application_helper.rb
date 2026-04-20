module ApplicationHelper
  def money_from_cents(cents)
    number_to_currency(cents.to_i / 100.0, unit: "$")
  end
end
