Account.find_or_create_by!(kind: :platform) do |account|
  account.balance_cents = 0
end

Account.find_or_create_by!(kind: :external) do |account|
  account.balance_cents = 0
end

[
  "Adil Yarulin",
  "Carlos Miller",
  "Jacqueline Anderson",
  "Lester Hunt"
].each do |name|
  user = User.find_or_create_by!(name: name)

  Order.find_or_create_by!(user: user) do |order|
    order.total_amount_cents = 10_00
  end
end
