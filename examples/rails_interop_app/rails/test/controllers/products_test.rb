require "test_helper"

# `ProductsController` is generated from Haxe. `Product` is the hand-written
# class in app/models/product.rb. These tests run both against a database.
class ProductsTest < ActionDispatch::IntegrationTest
  test "generated controller writes and reads the rails owned model" do
    post "/products", params: { product: { name: "  Green   tea ", price_cents: 499, is_listed: true } }

    assert_response :created
    product = Product.find_by!(name: "Green tea")
    assert_equal 499, product.price_cents
    # The Haxe controller does not permit `is_listed`.
    assert_not product.is_listed

    put "/products/publish"
    assert_response :no_content
    assert product.reload.is_listed

    get "/products"
    assert_equal "Green tea $4.99", @response.body
  end

  test "generated controller reports a validation of the rails owned model" do
    post "/products", params: { product: { name: "", price_cents: 499 } }

    assert_response :unprocessable_entity
    assert_equal 0, Product.count
  end
end
