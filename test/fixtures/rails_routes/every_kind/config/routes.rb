# frozen_string_literal: true

# Every kind of route that `hxruby:gen:routes` must turn into a helper or name in
# its output. app.rb loads this file.
Rails.application.routes.draw do
  root "home#index"
  get "(/:locale)/notes", to: "notes#index", as: :notes
  get "(/:locale)/notes/:id", to: "notes#show", as: :note
  get "(/:locale)", to: "home#index", as: :localized_root
  scope "(:lang)", lang: /en|fr/ do
    resources :articles, only: [:index, :show]
    get "home2", to: "home#index", as: :home2
  end
  get "/a(/:year)/b/:id", to: "m#a", as: :middle
  get "/a(/:year(/:month))/c", to: "m#a", as: :nested
  get "/n(/x(/:month)/:need)/c/:id", to: "m#a", as: :nested_two
  get "/*page", to: "pages#show", as: :page
  get "/files/*path/edit", to: "f#e", as: :file_edit
  get "(/*rest)", to: "f#e", as: :rest
  get "/files2(/*path)", to: "f#e", as: :opt_glob
  get "/:slug", to: "f#e", as: :slug
  get "/c/:id", to: "c#s", as: :constrained, constraints: { id: /[0-9]+/ }
  get "/c2/:id", to: "c#s", as: :constrained_space, constraints: { id: /a b|GET /x }
  constraints(AdminOnly) { get "/adm", to: "c#a", as: :adm }
  get "/sub", to: "c#a", as: :sub, constraints: { subdomain: "api" }
  direct(:homepage) { "https://rubyonrails.org" }
  direct(:commentable) { |model, options| [model, options] }
  resolve("Basket") { [:basket] }
  resource :basket, only: :show
  mount Blorgh::Engine => "/blog"
  mount Blorgh::Engine => "/blog2", as: :second_blog
  mount ->(e){[200,{},[]]} => "/rack"
  mount ->(e){[200,{},[]]} => "/named", as: :rack_named
  mount ->(e){[200,{},[]]}, at: "/", as: :rack_root
  match "/any", to: "c#any", via: :all, as: :any
  match "/many", to: "c#any", via: [:get,:post], as: :many
  match "/trace", to: "c#any", via: :trace, as: :traced
  match "/prop", to: "c#any", via: [:propfind, :get], as: :prop
  get "/unnamed/:id/thing", to: "c#u"
  get "/dup/:id", to: "c#u", as: :user_id
  get "/dup2", to: "c#u", as: :userId
  get "/digit", to: "c#u", as: :v_1
  get "/digit2", to: "c#u", as: :v1
  get "/up1", to: "c#u", as: :Admin
  get "/u", to: "c#u", as: :_lead
  get "/dash-name", to: "c#u", as: "dash_name"
  get "/kw/:class", to: "c#u", as: :kw
  get "/kw2/:new/:user_id/:userId", to: "c#u", as: :kw2
  get "/seg.:ext", to: "c#u", as: :seg
  get "/fmt/:id.:format", to: "c#u", as: :fmt
  get "/nofmt", to: "c#u", as: :nofmt, format: false
  get "/reqfmt", to: "c#u", as: :reqfmt, format: true
  get "/café/:id", to: "c#u", as: :cafe
  get "/sp ace", to: "c#u", as: :space
  get "/dollar$x", to: "c#u", as: :dollar
  get "/q'uote", to: "c#u", as: :quote
  get "/red", to: redirect("/x y"), as: :red
  get "/dft(/:id)", to: "c#u", as: :dft, defaults: {id: "1"}
  get "/dft2/:id", to: "c#u", as: :dft2, defaults: {id: "1"}
  get "/rails/x", to: "c#u", as: :rails_custom
  get "/rel_x", to: "c#u", as: :railway
  get "/same", to: "c#u", as: :POST
  get "/:Upper", to: "c#u", as: :upper_seg
  get "/_1x", to: "c#u", as: :_1x
  get "/tree/*path/node/:id", to: "f#e", as: :tree_node
  get "(/:locale)/docs/*path", to: "f#e", as: :doc
  get "/p(/:year)/q/:id", to: "m#a", as: :picked, constraints: { year: /[0-9]+/ }
end
