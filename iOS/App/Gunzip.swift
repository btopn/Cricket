import Compression
import Foundation

enum Gunzip {
  // The archive has already passed its SHA-256 check, so only the container
  // needs reading here. Work in small pieces to keep memory flat.
  static func expand(_ archive: Data, to output: FileHandle) throws {
    let problem = Failure("Could not unpack model.")
    let start = archive.startIndex
    guard archive.count > 18, archive[start] == 0x1F, archive[start + 1] == 0x8B,
      archive[start + 2] == 8
    else { throw problem }
    let flags = archive[start + 3]
    var position = start + 10
    if flags & 4 != 0 {
      guard position + 2 <= archive.endIndex else { throw problem }
      position += 2 + Int(archive[position]) + Int(archive[position + 1]) << 8
    }
    for flag: UInt8 in [8, 16] where flags & flag != 0 {
      guard position < archive.endIndex, let end = archive[position...].firstIndex(of: 0) else {
        throw problem
      }
      position = end + 1
    }
    if flags & 2 != 0 { position += 2 }
    let end = archive.endIndex - 8
    guard position < end else { throw problem }
    do {
      var written = 0
      let filter = try OutputFilter(.decompress, using: .zlib) { piece in
        guard let piece else { return }
        written += piece.count
        try output.write(contentsOf: piece)
      }
      while position < end {
        try Task.checkCancellation()
        let next = min(end, position + 1 << 18)
        try filter.write(archive.subdata(in: position..<next))
        position = next
      }
      try filter.finalize()
      let size = (0..<4).reduce(0) { $0 | Int(archive[end + 4 + $1]) << (8 * $1) }
      guard written & 0xFFFF_FFFF == size else { throw problem }
    } catch is CancellationError {
      throw CancellationError()
    } catch { throw problem }
  }
}
