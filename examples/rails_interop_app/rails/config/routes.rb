# Rails-owned routes of the existing app. RailsHx does not generate this file:
# `mixed#haxe_shell` and `products` are Haxe-authored controllers, and
# `legacy#home` is the hand-written `LegacyController`.
Rails.application.routes.draw do
  root "mixed#haxe_shell"
  get "/haxe-shell", to: "mixed#haxe_shell"
  get "/legacy-shell", to: "legacy#home"
  resources :products, only: [:index, :create] do
    put :publish, on: :collection
  end
end
