//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift project authors.
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
//
//===----------------------------------------------------------------------===//

// FIXME: document
@_cdecl("swift_isEscapingClosureAtFileLocation")
func swift_isEscapingClosureAtFileLocation(
  object: UnsafeRawPointer,
  filename: UnsafePointer<CUnsignedChar>,
  filenameLength: Int32,
  line: Int32,
  column: Int32,
  type: UInt
) -> Bool {
  false
}
