import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// Entry descriptor for streaming uncompressed STORE ZIP/ZIP64 generation.
class ZipStreamEntry {
  final String pathInZip;
  final Stream<List<int>> Function() openStream;
  final DateTime? modified;

  ZipStreamEntry({
    required this.pathInZip,
    required this.openStream,
    this.modified,
  });
}

/// Pure-Dart zero-RAM streaming ZIP / ZIP64 archive builder (method 0: STORE).
///
/// Streams multi-file bundles directly into an HTTP response without buffering
/// full files in RAM. Automatically upgrades to **ZIP64** (APPNOTE 4.5) whenever
/// any entry size, archive offset, or entry count exceeds classic 32-bit/16-bit
/// ZIP limits (>4 GiB or >=65,535 entries), and supports cooperative cancellation.
class StreamingZipBuilder {
  static const int _maxUint32 = 0xFFFFFFFF;
  static const int _maxUint16 = 0xFFFF;

  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (var n = 0; n < 256; n++) {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[n] = c;
    }
    return table;
  }

  static int _updateCrc(int crc, List<int> data) {
    var c = crc;
    for (var i = 0; i < data.length; i++) {
      c = _crcTable[(c ^ data[i]) & 0xFF] ^ (c >>> 8);
    }
    return c;
  }

  static ({int dosTime, int dosDate}) _encodeDosDateTime(DateTime dt) {
    final local = dt.toLocal();
    final year = (local.year - 1980).clamp(0, 127);
    final dosDate = (year << 9) | (local.month << 5) | local.day;
    final dosTime = (local.hour << 11) | (local.minute << 5) | (local.second >> 1);
    return (dosTime: dosTime, dosDate: dosDate);
  }

  static String _sanitizeZipPath(String raw) {
    final cleaned = raw
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty && s != '.' && s != '..')
        .join('/');
    return cleaned.isEmpty ? 'file' : cleaned;
  }

  /// Generates a valid ZIP/ZIP64 byte stream on the fly.
  ///
  /// Set [forceZip64] to `true` (e.g. in tests or when known total > 4 GiB) to
  /// always emit ZIP64 data descriptors and ZIP64 EOCD records.
  static Stream<List<int>> build(
    List<ZipStreamEntry> entries, {
    void Function(int bytes)? onBytesWritten,
    bool Function()? isCancelled,
    bool forceZip64 = false,
  }) async* {
    final centralDirRecords = <_CentralDirRecord>[];
    final usedNames = <String>{};
    var offset = 0;
    var usedZip64 = forceZip64 || entries.length >= _maxUint16;

    for (final entry in entries) {
      if (isCancelled?.call() == true) {
        throw const FormatException('ZIP stream cancelled');
      }

      var safePath = _sanitizeZipPath(entry.pathInZip);
      if (!usedNames.add(safePath.toLowerCase())) {
        var suffix = 1;
        final dot = safePath.lastIndexOf('.');
        final base = dot > 0 ? safePath.substring(0, dot) : safePath;
        final ext = dot > 0 ? safePath.substring(dot) : '';
        while (!usedNames.add('$base ($suffix)$ext'.toLowerCase())) {
          suffix++;
        }
        safePath = '$base ($suffix)$ext';
      }

      final nameBytes = utf8.encode(safePath);
      final dt = _encodeDosDateTime(entry.modified ?? DateTime.now());
      final localHeaderOffset = offset;
      final entryUsesZip64Header =
          forceZip64 || localHeaderOffset >= _maxUint32;
      if (entryUsesZip64Header) usedZip64 = true;

      // Local File Header (30 bytes + filename [+ optional 20-byte ZIP64 extra])
      // Flags: bit 3 (0x0008 = data descriptor follows) | bit 11 (0x0800 = UTF-8)
      final lfhExtra = entryUsesZip64Header ? _buildZip64LocalExtra() : const <int>[];
      final lfh = ByteData(30);
      lfh.setUint32(0, 0x04034B50, Endian.little);
      lfh.setUint16(4, entryUsesZip64Header ? 45 : 20, Endian.little); // 4.5 for ZIP64
      lfh.setUint16(6, 0x0808, Endian.little); // GP flags (data descriptor + UTF-8)
      lfh.setUint16(8, 0, Endian.little); // Method: 0 (STORE)
      lfh.setUint16(10, dt.dosTime, Endian.little);
      lfh.setUint16(12, dt.dosDate, Endian.little);
      lfh.setUint32(14, 0, Endian.little); // CRC32 in data descriptor
      lfh.setUint32(18, entryUsesZip64Header ? _maxUint32 : 0, Endian.little);
      lfh.setUint32(22, entryUsesZip64Header ? _maxUint32 : 0, Endian.little);
      lfh.setUint16(26, nameBytes.length, Endian.little);
      lfh.setUint16(28, lfhExtra.length, Endian.little);

      final headerChunk = Uint8List(30 + nameBytes.length + lfhExtra.length)
        ..setRange(0, 30, lfh.buffer.asUint8List())
        ..setRange(30, 30 + nameBytes.length, nameBytes)
        ..setRange(30 + nameBytes.length, 30 + nameBytes.length + lfhExtra.length, lfhExtra);
      yield headerChunk;
      offset += headerChunk.length;
      onBytesWritten?.call(headerChunk.length);

      // Stream file body directly while accumulating CRC32 & 64-bit size
      var crc = 0xFFFFFFFF;
      var fileSize = 0;
      await for (final chunk in entry.openStream()) {
        if (isCancelled?.call() == true) {
          throw const FormatException('ZIP stream cancelled');
        }
        if (chunk.isEmpty) continue;
        crc = _updateCrc(crc, chunk);
        fileSize += chunk.length;
        offset += chunk.length;
        yield chunk;
        onBytesWritten?.call(chunk.length);
      }
      final finalCrc = (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;

      final entryNeedsZip64 =
          entryUsesZip64Header || fileSize >= _maxUint32 || localHeaderOffset >= _maxUint32;
      if (entryNeedsZip64) usedZip64 = true;

      // Data Descriptor: 24 bytes for ZIP64 (64-bit sizes) or 16 bytes for ZIP32
      final Uint8List ddBytes;
      if (entryUsesZip64Header || fileSize >= _maxUint32) {
        final dd64 = ByteData(24);
        dd64.setUint32(0, 0x08074B50, Endian.little);
        dd64.setUint32(4, finalCrc, Endian.little);
        dd64.setUint64(8, fileSize, Endian.little);
        dd64.setUint64(16, fileSize, Endian.little);
        ddBytes = dd64.buffer.asUint8List();
      } else {
        final dd32 = ByteData(16);
        dd32.setUint32(0, 0x08074B50, Endian.little);
        dd32.setUint32(4, finalCrc, Endian.little);
        dd32.setUint32(8, fileSize, Endian.little);
        dd32.setUint32(12, fileSize, Endian.little);
        ddBytes = dd32.buffer.asUint8List();
      }
      yield ddBytes;
      offset += ddBytes.length;
      onBytesWritten?.call(ddBytes.length);

      centralDirRecords.add(
        _CentralDirRecord(
          nameBytes: nameBytes,
          crc32: finalCrc,
          size: fileSize,
          dosTime: dt.dosTime,
          dosDate: dt.dosDate,
          localHeaderOffset: localHeaderOffset,
          zip64: entryNeedsZip64,
        ),
      );
    }

    // Central Directory
    final cdStartOffset = offset;
    var cdSize = 0;
    for (final rec in centralDirRecords) {
      final needSize64 = rec.size >= _maxUint32 || forceZip64;
      final needOffset64 = rec.localHeaderOffset >= _maxUint32 || forceZip64;
      final needCdZip64 = rec.zip64 || needSize64 || needOffset64;
      if (needCdZip64) usedZip64 = true;

      final extraFields = needCdZip64
          ? _buildZip64CentralExtra(
              size: needSize64 ? rec.size : null,
              localOffset: needOffset64 ? rec.localHeaderOffset : null,
            )
          : const <int>[];

      final cdh = ByteData(46);
      cdh.setUint32(0, 0x02014B50, Endian.little);
      cdh.setUint16(4, needCdZip64 ? 45 : 20, Endian.little);
      cdh.setUint16(6, needCdZip64 ? 45 : 20, Endian.little);
      cdh.setUint16(8, 0x0808, Endian.little);
      cdh.setUint16(10, 0, Endian.little); // STORE
      cdh.setUint16(12, rec.dosTime, Endian.little);
      cdh.setUint16(14, rec.dosDate, Endian.little);
      cdh.setUint32(16, rec.crc32, Endian.little);
      cdh.setUint32(20, needSize64 ? _maxUint32 : rec.size, Endian.little);
      cdh.setUint32(24, needSize64 ? _maxUint32 : rec.size, Endian.little);
      cdh.setUint16(28, rec.nameBytes.length, Endian.little);
      cdh.setUint16(30, extraFields.length, Endian.little);
      cdh.setUint16(32, 0, Endian.little); // Comment length
      cdh.setUint16(34, 0, Endian.little); // Disk start
      cdh.setUint16(36, 0, Endian.little); // Internal attr
      cdh.setUint32(38, 0, Endian.little); // External attr
      cdh.setUint32(
        42,
        needOffset64 ? _maxUint32 : rec.localHeaderOffset,
        Endian.little,
      );

      final cdChunk = Uint8List(46 + rec.nameBytes.length + extraFields.length)
        ..setRange(0, 46, cdh.buffer.asUint8List())
        ..setRange(46, 46 + rec.nameBytes.length, rec.nameBytes)
        ..setRange(
          46 + rec.nameBytes.length,
          46 + rec.nameBytes.length + extraFields.length,
          extraFields,
        );
      yield cdChunk;
      cdSize += cdChunk.length;
      offset += cdChunk.length;
      onBytesWritten?.call(cdChunk.length);
    }

    final needsEocd64 = usedZip64 ||
        centralDirRecords.length >= _maxUint16 ||
        cdSize >= _maxUint32 ||
        cdStartOffset >= _maxUint32;

    if (needsEocd64) {
      final zip64EocdOffset = offset;
      // ZIP64 End of Central Directory Record (56 bytes)
      final eocd64 = ByteData(56);
      eocd64.setUint32(0, 0x06064B50, Endian.little);
      eocd64.setUint64(4, 44, Endian.little); // Size of remaining record
      eocd64.setUint16(12, 45, Endian.little); // Version made by
      eocd64.setUint16(14, 45, Endian.little); // Version needed
      eocd64.setUint32(16, 0, Endian.little); // Disk number
      eocd64.setUint32(20, 0, Endian.little); // Disk with CD
      eocd64.setUint64(24, centralDirRecords.length, Endian.little);
      eocd64.setUint64(32, centralDirRecords.length, Endian.little);
      eocd64.setUint64(40, cdSize, Endian.little);
      eocd64.setUint64(48, cdStartOffset, Endian.little);
      final eocd64Bytes = eocd64.buffer.asUint8List();
      yield eocd64Bytes;
      offset += eocd64Bytes.length;
      onBytesWritten?.call(eocd64Bytes.length);

      // ZIP64 End of Central Directory Locator (20 bytes)
      final locator = ByteData(20);
      locator.setUint32(0, 0x07064B50, Endian.little);
      locator.setUint32(4, 0, Endian.little); // Disk with ZIP64 EOCD
      locator.setUint64(8, zip64EocdOffset, Endian.little);
      locator.setUint32(16, 1, Endian.little); // Total disks
      final locBytes = locator.buffer.asUint8List();
      yield locBytes;
      offset += locBytes.length;
      onBytesWritten?.call(locBytes.length);
    }

    // Standard End of Central Directory Record (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054B50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(
      8,
      centralDirRecords.length >= _maxUint16 ? _maxUint16 : centralDirRecords.length,
      Endian.little,
    );
    eocd.setUint16(
      10,
      centralDirRecords.length >= _maxUint16 ? _maxUint16 : centralDirRecords.length,
      Endian.little,
    );
    eocd.setUint32(12, cdSize >= _maxUint32 ? _maxUint32 : cdSize, Endian.little);
    eocd.setUint32(
      16,
      cdStartOffset >= _maxUint32 ? _maxUint32 : cdStartOffset,
      Endian.little,
    );
    eocd.setUint16(20, 0, Endian.little);
    final eocdBytes = eocd.buffer.asUint8List();
    yield eocdBytes;
    onBytesWritten?.call(eocdBytes.length);
  }

  /// ZIP64 extended information extra field for Local File Header (20 bytes).
  static Uint8List _buildZip64LocalExtra() {
    final bd = ByteData(20);
    bd.setUint16(0, 0x0001, Endian.little); // ZIP64 header ID
    bd.setUint16(2, 16, Endian.little); // Data size (2 x uint64)
    bd.setUint64(4, 0, Endian.little); // Uncompressed size (in data descriptor)
    bd.setUint64(12, 0, Endian.little); // Compressed size (in data descriptor)
    return bd.buffer.asUint8List();
  }

  /// ZIP64 extended information extra field for Central Directory Header.
  static Uint8List _buildZip64CentralExtra({int? size, int? localOffset}) {
    final dataLen = (size != null ? 16 : 0) + (localOffset != null ? 8 : 0);
    if (dataLen == 0) return Uint8List(0);
    final bd = ByteData(4 + dataLen);
    bd.setUint16(0, 0x0001, Endian.little);
    bd.setUint16(2, dataLen, Endian.little);
    var pos = 4;
    if (size != null) {
      bd.setUint64(pos, size, Endian.little);
      pos += 8;
      bd.setUint64(pos, size, Endian.little);
      pos += 8;
    }
    if (localOffset != null) {
      bd.setUint64(pos, localOffset, Endian.little);
    }
    return bd.buffer.asUint8List();
  }
}

class _CentralDirRecord {
  final List<int> nameBytes;
  final int crc32;
  final int size;
  final int dosTime;
  final int dosDate;
  final int localHeaderOffset;
  final bool zip64;

  _CentralDirRecord({
    required this.nameBytes,
    required this.crc32,
    required this.size,
    required this.dosTime,
    required this.dosDate,
    required this.localHeaderOffset,
    required this.zip64,
  });
}
