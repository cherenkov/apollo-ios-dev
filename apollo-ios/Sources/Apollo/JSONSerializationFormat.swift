import Foundation
@_spi(Internal) import ApolloAPI

@_spi(Internal)
public final class JSONSerializationFormat {
  public class func serialize(value: any JSONEncodable) throws -> Data {
    return try JSONSerialization.sortedData(withJSONObject: value._jsonValue)
  }

  public class func serialize(value: JSONObject) throws -> Data {
    return try JSONSerialization.sortedData(withJSONObject: value)
  }

  private class func deserializeJSONValue(data: Data) throws -> JSONValue {
    return try JSONSerialization.jsonObject(with: data, options: []) as! JSONValue
  }

  public class func deserialize(data: Data) throws -> [JSONValue] {
    let value = try deserializeJSONValue(data: data)
    guard let array = value as? [JSONValue] else {
      throw JSONDecodingError.couldNotConvert(value: value, to: [JSONValue].self)
    }
    return array
  }

  public class func deserialize(data: Data) throws -> JSONObject {
    let value = try deserializeJSONValue(data: data)
    return try JSONObject(_jsonValue: value)
  }

  /// Deserializes a response body, leaving the containers in its `data` entry for ``JSONContainer`` to open.
  class func deserializeResponseBody(data: Data) throws -> JSONObject {
    let value = try deserializeJSONValue(data: data)
    guard let body = JSONContainer.object(value) else {
      throw JSONDecodingError.couldNotConvert(value: value, to: JSONObject.self)
    }
    return body
  }
}

/// Opens the containers of a deserialized JSON response one level at a time.
///
/// Nested containers stay Foundation objects until they are opened, or converted by `boxed(_:)`.
enum JSONContainer {
  static func object(_ value: JSONValue) -> JSONObject? {
    guard type(of: value) is AnyClass else { return value as? JSONObject }
    guard let object = value as? NSDictionary else { return nil }
    var result = JSONObject(minimumCapacity: object.count)
    for (key, element) in object { result[key as! String] = self.element(element) }
    return result
  }

  static func array(_ value: JSONValue) -> [JSONValue]? {
    guard type(of: value) is AnyClass else { return value as? [JSONValue] }
    guard let array = value as? NSArray else { return nil }
    var result: [JSONValue] = []
    result.reserveCapacity(array.count)
    for element in array { result.append(self.element(element)) }
    return result
  }

  static func boxed(_ value: JSONValue) -> JSONValue {
    guard type(of: value) is AnyClass else { return value }
    return (value as! AnyHashable) as Any as! JSONValue
  }

  private static func element(_ value: Any) -> JSONValue {
    switch value as AnyObject {
    case let string as NSString: return string as String
    case is NSNull: return NSNull()
    case is NSNumber: return boxed(value as! JSONValue)
    default: return value as! JSONValue
    }
  }
}

extension JSONSerialization {

  /// Uses `sortedKeys` to create a stable representation of JSON objects.
  ///
  /// - Parameter object: The object to serialize
  /// - Returns: The serialized data
  /// - Throws: Errors related to the serialization of data.
  static func sortedData(withJSONObject object: Any) throws -> Data {
    return try self.data(withJSONObject: object, options: [.sortedKeys])
  }
}
