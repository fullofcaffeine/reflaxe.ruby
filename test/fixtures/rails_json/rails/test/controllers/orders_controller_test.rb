require "test_helper"

class OrdersControllerTest < ActionDispatch::IntegrationTest
  ORDER = {
    customer: "Ada", stage: "open", express: false, lines: [{ sku: "K1", count: 2, labels: ["red"] }, { sku: "K2", count: 3.0 }],
    note: nil, address: { city: "Paris" }, extras: { wrap: 1, "Gift Card" => 2.5 }, admin: true
  }.freeze

  test "the body has the values of the typedef, and no other key" do
    post "/orders", params: ORDER, as: :json

    assert_response :created
    assert_equal({
      "order" => {
        "customer" => "Ada", "stage" => "open",
        "lines" => [{ "sku" => "K1", "count" => 2, "labels" => ["red"] }, { "sku" => "K2", "count" => 3, "labels" => nil }],
        "express" => false, "note" => nil, "address" => { "city" => "Paris", "zip" => nil }, "extras" => { "wrap" => 1.0, "Gift Card" => 2.5 }
      },
      "count" => 5
    }, response.parsed_body)
  end

  test "a wrong value is a bad request that names its place" do
    {
      ORDER.except(:customer) => "customer is missing: it must be a string",
      ORDER.merge(customer: 7) => "customer must be a string",
      ORDER.merge(customer: ["Ada"]) => "customer must be a string",
      ORDER.merge(stage: "sold") => "stage must be one of draft, open",
      ORDER.merge(express: "yes") => "express must be true or false",
      ORDER.merge(lines: { sku: "K1" }) => "lines must be a list",
      ORDER.merge(lines: [{ sku: "K1", count: 1 }, { sku: "K2", count: 1.5 }]) => "lines[1].count must be a whole number",
      ORDER.merge(lines: [{ sku: "K1", count: "1" }]) => "lines[0].count must be a whole number",
      ORDER.merge(lines: ["K1"]) => "lines[0] must be an object",
      ORDER.merge(address: "Paris") => "address must be an object",
      ORDER.merge(address: {}) => "address.city is missing: it must be a string",
      ORDER.merge(extras: { wrap: "1" }) => "extras.wrap must be a number"
    }.each do |body, message|
      post "/orders", params: body, as: :json

      assert_response :bad_request, message
      assert_equal({ "error" => message }, response.parsed_body)
    end
  end

  test "infinity is no number, and a large id is a whole number" do
    body = ORDER.merge(lines: [{ sku: "K1", count: 2**40 }]).to_json
    post "/orders", params: body, headers: { "CONTENT_TYPE" => "application/json" }
    assert_equal 2**40, response.parsed_body["count"]

    post "/orders", params: body.sub('"wrap":1', '"wrap":1e999'), headers: { "CONTENT_TYPE" => "application/json" }
    assert_response :bad_request
    assert_equal({ "error" => "extras.wrap must be a number" }, response.parsed_body)
  end

  test "a list is a body too" do
    post "/orders/many", params: [{ sku: "K1", count: 1 }, { sku: "K2", count: 1 }], as: :json
    assert_equal({ "skus" => %w[K1 K2] }, response.parsed_body)

    post "/orders/many", params: { sku: "K1" }, as: :json
    assert_equal({ "error" => "The JSON body is missing: it must be a list" }, response.parsed_body)
  end

  test "an object with any keys, and one value, are bodies too" do
    post "/orders/priorities", params: { K1: 2, K2: 1 }, as: :json
    assert_equal({ "high" => ["K1"] }, response.parsed_body)

    post "/orders/priorities", params: { K1: 3 }, as: :json
    assert_equal({ "error" => "K1 must be one of 1, 2" }, response.parsed_body)

    json = { "CONTENT_TYPE" => "application/json" }
    post "/orders/rename", params: '"Ada"', headers: json
    assert_equal({ "name" => "Ada" }, response.parsed_body)

    post "/orders/rename", params: '{"name":"Ada"}', headers: json
    assert_equal({ "error" => "The JSON body is missing: it must be a string" }, response.parsed_body)
  end

  test "a body with another content type is no JSON body" do
    [
      { params: ORDER.to_json, headers: { "CONTENT_TYPE" => "text/plain" } },
      { params: { K1: "2" } },
      {}
    ].each do |request|
      post "/orders/priorities", **request

      assert_response :bad_request
      assert_equal({ "error" => "The request has no JSON body" }, response.parsed_body)
    end
  end

  test "text that is not JSON is a bad request" do
    post "/orders", params: '{"customer":', headers: { "CONTENT_TYPE" => "application/json" }

    assert_response :bad_request
  end
end
