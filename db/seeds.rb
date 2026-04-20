Account.find_or_create_by!(kind: :platform) do |account|
  account.balance_cents = 0
end

Account.find_or_create_by!(kind: :external) do |account|
  account.balance_cents = 0
end

[
  "Carlos Miller",
  "Marilyn Martin",
  "Mary Scott",
  "Aaron Gonzales",
  "Elizabeth Brown",
  "Robert Miller",
  "Danny Newton",
  "Jacqueline Anderson",
  "George Brown",
  "Lester Hunt"
].each do |name|
  User.find_or_create_by!(name: name)
end
