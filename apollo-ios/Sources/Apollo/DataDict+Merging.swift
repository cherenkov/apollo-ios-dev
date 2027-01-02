import Foundation
@_spi(Internal) @_spi(Unsafe) import ApolloAPI

// MARK: Internal

extension DataDict {
  public enum MergeError: Error, LocalizedError, Equatable {
    case emptyMergePath
    case dataTypeNotAccessibleByPathComponent(PathComponent)
    case invalidPathComponentForDataType(PathComponent, String)
    case cannotFindPathComponent(PathComponent)
    case incrementalMergeNeedsDataDict
    case cannotOverwriteFieldData(DataDict.FieldValue, DataDict.FieldValue)

    public var errorDescription: String? {
      switch self {
      case .emptyMergePath:
        return "The merge path cannot be empty."

      case let .dataTypeNotAccessibleByPathComponent(pathComponent):
        return "The data type at \(pathComponent) is not accessible by path component."

      case let .invalidPathComponentForDataType(pathComponent, dataType):
        return "Invalid path component \(pathComponent) for data type \(dataType)."

      case let .cannotFindPathComponent(pathComponent):
        return "Path component \(pathComponent) is an invalid key or out-of-bounds index."

      case .incrementalMergeNeedsDataDict:
        return "Invalid data type for incremental merge, expected DataDict."

      case let .cannotOverwriteFieldData(current, new):
        return "Incremental data merge cannot overwrite field data value '\(current)' with mismatched value '\(new)'."
      }
    }

    public static func ==(lhs: MergeError, rhs: MergeError) -> Bool {
      switch (lhs, rhs) {
      case
        (.emptyMergePath, .emptyMergePath),
        (.incrementalMergeNeedsDataDict, .incrementalMergeNeedsDataDict):
        return true

      case
        (.dataTypeNotAccessibleByPathComponent(let lhsComponent),
         .dataTypeNotAccessibleByPathComponent(let rhsComponent)),
        (.cannotFindPathComponent(let lhsComponent),
         .cannotFindPathComponent(let rhsComponent)):
        return lhsComponent == rhsComponent

      case let
        (.invalidPathComponentForDataType(lhsComponent, lhsDataType),
         .invalidPathComponentForDataType(rhsComponent, rhsDataType)):
        return lhsComponent == rhsComponent && lhsDataType == rhsDataType

      case let
        (.cannotOverwriteFieldData(lhsCurrent, lhsNew),
         .cannotOverwriteFieldData(rhsCurrent, rhsNew)):
        return AnySendableHashable.equatableCheck(lhsCurrent, rhsCurrent) &&
        AnySendableHashable.equatableCheck(lhsNew, rhsNew)

      default:
        return false
      }
    }
  }

  /// A `DataDict` to merge and the target path at which it should be merged.
  typealias MergeItem = (dataDict: DataDict, path: [PathComponent])

  /// Creates a new `DataDict` instance by merging the given items into this `DataDict` in order.
  ///
  /// - Parameter items: The `DataDict`s to merge and their target paths.
  /// - Returns: A new `DataDict` with the combined keys and values of this `DataDict` and the `items`.
  func merging(_ items: [MergeItem]) throws -> DataDict {
    var result = self
    try result.merge(items[...], depth: 0)
    return result
  }

  fileprivate func merging(fieldsOf newDataDict: DataDict) throws -> DataDict {
    let mergedData = try _data.merging(newDataDict._data) { current, new in
      if !AnySendableHashable.equatableCheck(current, new) {
        throw MergeError.cannotOverwriteFieldData(current, new)
      }

      return current
    }

    let mergedFulfilledFragments = _fulfilledFragments
      .union(newDataDict._fulfilledFragments)

    let mergedDeferredFragments = _deferredFragments
      .subtracting(newDataDict._fulfilledFragments)
      .union(newDataDict._deferredFragments)

    return DataDict(
      data: mergedData,
      fulfilledFragments: mergedFulfilledFragments,
      deferredFragments: mergedDeferredFragments
    )
  }
}

// MARK: - Private

/// Functions that provide the ability to get and set a value when type-specific access to the
/// underlying data storage is required.
fileprivate protocol PathComponentAccessible {
  func value(at path: PathComponent) throws -> DataDict.FieldValue?
  mutating func set(value newValue: DataDict.FieldValue?, at path: PathComponent) throws
}

extension PathComponentAccessible {
  /// Merges the items in order, using the path component at `depth` of each item.
  ///
  /// Accessing and replacing a list takes time proportional to its length, so consecutive items for the same value are
  /// merged into it together.
  fileprivate mutating func merge(_ items: ArraySlice<DataDict.MergeItem>, depth: Int) throws {
    var remainingItems = items

    while let path = remainingItems.first?.path {
      guard depth < path.count else {
        throw DataDict.MergeError.emptyMergePath
      }

      let component = path[depth]
      let isTarget = path.count == depth + 1
      let group = remainingItems.prefix {
        $0.path.dropFirst(depth).first == component && ($0.path.count == depth + 1) == isTarget
      }
      remainingItems.removeFirst(group.count)

      switch try value(at: component) {
      case var dict as DataDict where isTarget:
        for item in group {
          dict = try dict.merging(fieldsOf: item.dataDict)
        }
        try set(value: dict, at: component)

      case _ where isTarget:
        throw DataDict.MergeError.incrementalMergeNeedsDataDict

      case var dict as DataDict:
        try dict.merge(group, depth: depth + 1)
        try set(value: dict, at: component)

      case var array as [DataDict.FieldValue?]:
        try array.merge(group, depth: depth + 1)
        try set(value: array as DataDict.FieldValue, at: component)

      default:
        throw DataDict.MergeError.dataTypeNotAccessibleByPathComponent(component)
      }
    }
  }
}

extension DataDict: PathComponentAccessible {
  fileprivate func value(at path: PathComponent) throws -> DataDict.FieldValue? {
    let key = try validatedKeyFromPath(path)

    return self._data[key]
  }

  fileprivate mutating func set(value: DataDict.FieldValue?, at path: PathComponent) throws {
    let key = try validatedKeyFromPath(path)

    self._data[key] = value
  }

  private func validatedKeyFromPath(_ path: PathComponent) throws -> String {
    guard case let .field(key) = path else {
      throw DataDict.MergeError.invalidPathComponentForDataType(path, "DataDict")
    }

    guard _data.keys.contains(key) else {
      throw DataDict.MergeError.cannotFindPathComponent(path)
    }

    return key
  }
}

extension Array: PathComponentAccessible where Element == DataDict.FieldValue? {
  fileprivate func value(at path: PathComponent) throws -> DataDict.FieldValue? {
    let index = try validatedIndexFromPath(path)

    return self[index]
  }

  fileprivate mutating func set(value: DataDict.FieldValue?, at path: PathComponent) throws {
    let index = try validatedIndexFromPath(path)

    self[index] = value
  }

  private func validatedIndexFromPath(_ path: PathComponent) throws -> Int {
    guard case let .index(index) = path else {
      throw DataDict.MergeError.invalidPathComponentForDataType(path, "Array")
    }

    guard index < endIndex else {
      throw DataDict.MergeError.cannotFindPathComponent(path)
    }

    return index
  }
}
