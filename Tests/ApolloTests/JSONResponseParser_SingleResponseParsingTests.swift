@_spi(Execution) @_spi(Internal) @_spi(Unsafe) import ApolloAPI
@_spi(Execution) import ApolloInternalTestHelpers
import Nimble
import XCTest

@testable @_spi(Execution) @_spi(Internal) import Apollo

#warning("TODO: We need a to test to make sure that there is either data or errors in the result?")
class JSONResponseParser_SingleResponseParsingTests: XCTestCase {

  // MARK: Parsing Tests (Extensions)

  func test__parsing__givenExtensionWithEmptyValue_extensionShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "extensions": [:] as JSONValue
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.extensions).to(equal([:]))
  }

  func test__parsing__givenExtensionWithEmptyValue_andData_extensionShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "data": ["human": NSNull()],
      "extensions": [:] as JSONValue,
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.extensions).to(equal([:]))
  }

  func test__parsing__givenExtensionWithChildValue_extensionShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "data": ["human": NSNull()],
      "extensions": ["parentKey": ["childKey": "someValue"]],
    ] as JSONObject

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.extensions?["parentKey"]).to(equal(["childKey": "someValue"]))
  }

  func test__parsing__givenMissingExtensions_extensionShouldBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "data": ["human": NSNull()]
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.extensions).to(beNil())
  }

  // MARK: Parsing Tests (Errors)

  func test__parsing__givenErrorWithMessage_errorMessageShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "errors": [
        [
          "message": "Some error"
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.errors?.first?.message).to(equal("Some error"))
  }

  func test__parsing__givenErrorWithLocation_errorLocationShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "errors": [
        [
          "message": "Some error",
          "locations": [
            ["line": 1, "column": 2]
          ]
        ]
      ]
    ] as JSONObject

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.errors?.first?.message).to(equal("Some error"))
    expect(result.errors?.first?.locations?.first?.line).to(equal(1))
    expect(result.errors?.first?.locations?.first?.column).to(equal(2))
  }

  func test__parsing__givenErrorWithPath_errorPathShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "errors": [
        [
          "message": "Some error",
          "path": ["Some field", 1],
        ]
      ] as JSONValue
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.errors?.first?.message).to(equal("Some error"))
    expect(result.errors?.first?.path?[0]).to(equal(.field("Some field")))
    expect(result.errors?.first?.path?[1]).to(equal(.index(1)))
  }

  func test__parsing__givenErrorWithCustomKey_errorCustomKeyShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "errors": [
        [
          "message": "Some error",
          "userMessage": "Some message",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.errors?.first?.message).to(equal("Some error"))
    expect(result.errors?.first?["userMessage"] as? String).to(equal("Some message"))
  }

  func test__parsing__givenMultipleErrors_shouldReturnAllErrors() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "errors": [
        [
          "message": "Some error"
        ],
        [
          "message": "Another error"
        ],
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<MockSelectionSet>> = try await parser.parseSingleResponse(body: body)
    let result = response.result

    // then
    expect(result.errors?[0].message).to(equal("Some error"))
    expect(result.errors?[1].message).to(equal("Another error"))
  }

  // MARK: - Cache RecordSet Tests

  fileprivate class HeroQueryRoot: MockSelectionSet, @unchecked Sendable {
    override class var __selections: [Selection] {
      [
        .field("hero", Hero?.self)
      ]
    }

    var hero: Hero { __data["hero"] }

    class Hero: MockSelectionSet, @unchecked Sendable {
      override class var __selections: [Selection] {
        [
          .field("__typename", String.self),
          .field("name", String.self),
        ]
      }

      var name: String { __data["name"] }
    }
  }

  func test__parsing__givenCachePolicyFetchIgnoringCacheCompletely_cacheRecordSetShouldBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: false)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(beNil())
  }

  func test__parsing__givenCachePolicyFetchIgnoringCacheData_cacheRecordSetShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(
      equal(
        RecordSet(records: [
          Record(
            key: "QUERY_ROOT.hero",
            [
              "name": "Luke Skywalker",
              "__typename": "Hero",
            ]
          ),
          Record(
            key: "QUERY_ROOT",
            [
              "hero": CacheReference("QUERY_ROOT.hero")
            ]
          ),
        ])
      )
    )
  }

  func test__parsing__givenCachePolicyReturnCacheDataAndFetch_cacheRecordSetShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(
      equal(
        RecordSet(records: [
          Record(
            key: "QUERY_ROOT.hero",
            [
              "name": "Luke Skywalker",
              "__typename": "Hero",
            ]
          ),
          Record(
            key: "QUERY_ROOT",
            [
              "hero": CacheReference("QUERY_ROOT.hero")
            ]
          ),
        ])
      )
    )
  }

  func test__parsing__givenCachePolicyReturnCacheDataDontFetch_cacheRecordSetShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(
      equal(
        RecordSet(records: [
          Record(
            key: "QUERY_ROOT.hero",
            [
              "name": "Luke Skywalker",
              "__typename": "Hero",
            ]
          ),
          Record(
            key: "QUERY_ROOT",
            [
              "hero": CacheReference("QUERY_ROOT.hero")
            ]
          ),
        ])
      )
    )
  }

  func test__parsing__givenCachePolicyReturnCacheDataElseFetch_cacheRecordSetShouldNotBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(
      equal(
        RecordSet(records: [
          Record(
            key: "QUERY_ROOT.hero",
            [
              "name": "Luke Skywalker",
              "__typename": "Hero",
            ]
          ),
          Record(
            key: "QUERY_ROOT",
            [
              "hero": CacheReference("QUERY_ROOT.hero")
            ]
          ),
        ])
      )
    )
  }

  func test__parsing__givenCachePolicyDefault_cacheRecordSetShouldBeNil() async throws {
    // given
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)

    let body = [
      "data": [
        "hero": [
          "__typename": "Hero",
          "name": "Luke Skywalker",
        ]
      ]
    ]

    // when
    let response: ParsedResult<MockQuery<HeroQueryRoot>> = try await parser.parseSingleResponse(body: body)
    let result = response.result
    let recordSet = response.cacheRecords

    // then  
    expect(result.data?.hero.name).to(equal("Luke Skywalker"))
    expect(recordSet).to(
      equal(
        RecordSet(records: [
          Record(
            key: "QUERY_ROOT.hero",
            [
              "name": "Luke Skywalker",
              "__typename": "Hero",
            ]
          ),
          Record(
            key: "QUERY_ROOT",
            [
              "hero": CacheReference("QUERY_ROOT.hero")
            ]
          ),
        ])
      )
    )
  }
}

/// Parses serialized JSON, so that the values have the types `JSONSerialization` produces.
@MainActor
class JSONResponseParser_FoundationValueTests: XCTestCase {

  private func parse<S: MockSelectionSet>(
    _ json: String,
    as: S.Type
  ) async throws -> ParsedResult<MockQuery<S>> {
    let parser = JSONResponseParser(response: .mock(), operationVariables: nil, includeCacheRecords: true)
    return try await parser.parseSingleResponse(data: Data(json.utf8))
  }

  struct AnyJSON: CustomScalarType, Hashable {
    let summary: String

    init(_jsonValue value: JSONValue) throws {
      if let object = value as? JSONObject {
        let nested = (object["nested"] as? JSONObject)?["flag"] as? Bool
        let list = (object["list"] as? [JSONValue])?.compactMap { $0 as? Int }
        summary = "object \(nested as Any) \(list as Any)"
      } else if let list = value as? [JSONValue] {
        summary = "list \(list.count) \((list.first as? JSONObject)?["a"] as? String as Any)"
      } else {
        summary = "scalar \(value)"
      }
    }

    var _jsonValue: JSONValue { summary }
  }

  func test__customScalar__givenObjectListAndBool_castsToSwiftJSONTypes() async throws {
    class GivenSelectionSet: MockSelectionSet, @unchecked Sendable {
      override class var __selections: [Selection] {[
        .field("object", AnyJSON.self),
        .field("list", AnyJSON.self),
        .field("bool", AnyJSON.self),
        .field("scalars", [AnyJSON].self),
      ]}
    }

    let data = try await parse(
      #"{"data":{"object":{"nested":{"flag":true},"list":[1,2]},"list":[{"a":"b"}],"bool":true,"scalars":[1,"x",1.5,{"list":[3]}]}}"#,
      as: GivenSelectionSet.self
    ).result.data

    expect((data?.object as AnyJSON?)?.summary).to(equal("object Optional(true) Optional([1, 2])"))
    expect((data?.list as AnyJSON?)?.summary).to(equal("list 1 Optional(\"b\")"))
    expect((data?.bool as AnyJSON?)?.summary).to(equal("scalar true"))
    expect((data?.scalars as [AnyJSON]?)?.map(\.summary)).to(equal([
      "scalar 1", "scalar x", "scalar 1.5", "object nil Optional([3])",
    ]))
  }

  func test__scalars__givenAllScalarTypesAndNull_parsesValues() async throws {
    class GivenSelectionSet: MockSelectionSet, @unchecked Sendable {
      override class var __selections: [Selection] {[
        .field("string", String.self),
        .field("int", Int.self),
        .field("double", Double.self),
        .field("bool", Bool.self),
        .field("intAsString", String.self),
        .field("null", String?.self),
        .field("matrix", [[Int?]].self),
      ]}
    }

    let data = try await parse(
      #"{"data":{"string":"é","int":1,"double":1.5,"bool":false,"intAsString":12,"null":null,"matrix":[[1,null],[]]}}"#,
      as: GivenSelectionSet.self
    ).result.data

    expect(data?.string as String?).to(equal("é"))
    expect(data?.int as Int?).to(equal(1))
    expect(data?.double as Double?).to(equal(1.5))
    expect(data?.bool as Bool?).to(equal(false))
    expect(data?.intAsString as String?).to(equal("12"))
    expect(data?.__data._data["matrix"] as? [[Int?]]).to(equal([[1, nil], []]))
  }

  func test__cacheKeys__givenNumericAndNestedKeys_normalizesRecords() async throws {
    class GivenSelectionSet: MockSelectionSet, @unchecked Sendable {
      override class var __selections: [Selection] {[.field("heroes", [Hero].self)]}

      class Hero: MockSelectionSet, @unchecked Sendable {
        override class var __selections: [Selection] {[
          .field("__typename", String.self),
          .field("id", Int.self),
          .field("active", Bool.self),
        ]}
      }
    }
    MockSchemaMetadata.stub_objectTypeForTypeName({ _ in nil })
    MockSchemaMetadata.stub_cacheKeyInfoForType_Object({ _, json in
      guard let id = json["id"] as? Int32 else { return nil }
      let owner = (json["owner"] as ObjectData?)?["id"] as? Int32
      let tag = (json["tags"] as ListData?)?[0] as? Int32
      let score = json["score"] as? Double
      return CacheKeyInfo(id: "\(id)-\(owner as Any)-\(tag as Any)-\(score as Any)")
    })

    let records = try await parse(
      #"{"data":{"heroes":[{"__typename":"Hero","id":42,"active":true,"owner":{"id":7},"tags":[5],"score":2.5},{"__typename":"Hero","id":12,"active":false}]}}"#,
      as: GivenSelectionSet.self
    ).cacheRecords

    let first = records?["Hero:42-Optional(7)-Optional(5)-Optional(2.5)"]
    expect(first?["id"] as? Int).to(equal(42))
    expect(first?["active"] as? Bool).to(equal(true))
    expect(first?["id"] is any FixedWidthInteger).to(beTrue())
    expect(records?["Hero:12-nil-nil-nil"]?["active"] as? Bool).to(equal(false))
  }

  func test__errorsAndExtensions__givenNestedValues_castsToSwiftJSONTypes() async throws {
    class GivenSelectionSet: MockSelectionSet, @unchecked Sendable {
      override class var __selections: [Selection] {[.field("name", String?.self)]}
    }

    let result = try await parse(
      #"{"data":{"name":null},"errors":[{"message":"m","path":["a",1],"extensions":{"code":"X","deep":{"k":true}}}],"extensions":{"cost":{"n":3}}}"#,
      as: GivenSelectionSet.self
    ).result

    expect(result.errors?.first?.message).to(equal("m"))
    expect(result.errors?.first?.path).to(equal([.field("a"), .index(1)]))
    expect((result.errors?.first?.extensions?["deep"] as? JSONObject)?["k"] as? Bool).to(equal(true))
    expect((result.extensions?["cost"] as? JSONObject)?["n"] as? Int).to(equal(3))
  }

  func test__deserialize__givenFieldNamedData_convertsNestedValues() throws {
    let json = #"{"data":{"$reference":"A"},"list":{"data":[{"$reference":"B"}]}}"#
    let object = try JSONSerializationFormat.deserialize(data: Data(json.utf8)) as JSONObject

    expect((object["data"] as? JSONObject)?["$reference"] as? String).to(equal("A"))
    expect(((object["list"] as? JSONObject)?["data"] as? [JSONObject])?.first?["$reference"] as? String).to(equal("B"))
  }
}
