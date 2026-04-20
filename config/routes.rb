Rails.application.routes.draw do
  resources :orders, only: [] do
    post :complete, on: :member
    post :cancel, on: :member
  end
  resources :users, only: [ :new, :create ] do
    post :top_up, on: :member
    post :place_order, on: :member
  end

  resources :journal_entries, only: [ :index ]

  get "up" => "rails/health#show", :as => :rails_health_check

  root "dashboards#show"
end
