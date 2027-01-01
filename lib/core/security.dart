import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:asn1lib/asn1lib.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart' as pc;

import '../models/transfer_models.dart';

/// Standards-based OS secret storage bridge.
///
/// - Windows: Win32 DPAPI (`CryptProtectData` / `CryptUnprotectData`), prefix `dpapi:`.
/// - Android: Android Keystore AES-256-GCM, prefix `aks:`.
/// - Unit tests / other platforms: transparent passthrough (never loses legacy plaintext).
class PlatformSecretStore {
  static const _winCh = MethodChannel('localbridge/window');
  static const _andCh = MethodChannel('localbridge/android');

  static bool get _isTest => Platform.environment.containsKey('FLUTTER_TEST');

  static bool isProtected(String value) =>
      value.startsWith('dpapi:') || value.startsWith('aks:');

  static Future<String> protect(String plaintext) async {
    if (plaintext.isEmpty || isProtected(plaintext) || _isTest) return plaintext;
    final raw = Uint8List.fromList(utf8.encode(plaintext));
    try {
      if (Platform.isWindows) {
        final enc = await _winCh.invokeMethod<Uint8List>('protectSecret', raw);
        if (enc != null && enc.isNotEmpty) {
          return 'dpapi:${base64Encode(enc)}';
        }
      } else if (Platform.isAndroid) {
        final enc = await _andCh.invokeMethod<Uint8List>('protectSecret', raw);
        if (enc != null && enc.isNotEmpty) {
          return 'aks:${base64Encode(enc)}';
        }
      }
    } catch (_) {
      // Fall back cleanly if platform channel is unavailable (headless/test/CLI).
    }
    return plaintext;
  }

  static Future<String> unprotect(String stored) async {
    if (stored.isEmpty) return '';
    if (stored.startsWith('dpapi:')) {
      if (_isTest || !Platform.isWindows) return '';
      try {
        final blob = base64Decode(stored.substring(6));
        final dec = await _winCh.invokeMethod<Uint8List>('unprotectSecret', blob);
        if (dec != null) return utf8.decode(dec);
      } catch (_) {}
      return '';
    }
    if (stored.startsWith('aks:')) {
      if (_isTest || !Platform.isAndroid) return '';
      try {
        final blob = base64Decode(stored.substring(4));
        final dec = await _andCh.invokeMethod<Uint8List>('unprotectSecret', blob);
        if (dec != null) return utf8.decode(dec);
      } catch (_) {}
      return '';
    }
    // Legacy plaintext migration path.
    return stored;
  }
}

/// Standards-based ECDSA P-256 + SHA-256 X.509 v3 TLS identity for LocalBridge.
///
/// Uses `pointycastle` (RFC 6979 deterministic ECDSA P-256) and `asn1lib`
/// (RFC 5280 X.509 v3 + RFC 5958 PKCS#8) so `dart:io`'s BoringSSL `SecurityContext`
/// serves genuine TLS 1.2/1.3 without any custom cryptography or external CA.
class BridgeTlsIdentity {
  final String certPem;
  final String keyPem;
  final Uint8List certDer;
  final String fingerprint; // 64-char lowercase SHA-256 hex of DER certificate

  BridgeTlsIdentity._({
    required this.certPem,
    required this.keyPem,
    required this.certDer,
    required this.fingerprint,
  });

  /// Human-readable 8-character short authentication string (e.g. `A1B2-C3D4`).
  String get shortFingerprint {
    final up = fingerprint.toUpperCase();
    return up.length >= 8 ? '${up.substring(0, 4)}-${up.substring(4, 8)}' : up;
  }

  SecurityContext toServerContext() {
    final ctx = SecurityContext(withTrustedRoots: false);
    ctx.useCertificateChainBytes(ascii.encode(certPem));
    ctx.usePrivateKeyBytes(ascii.encode(keyPem));
    return ctx;
  }

  static String certSha256Hex(X509Certificate cert) =>
      crypto.sha256.convert(cert.der).toString().toLowerCase();

  /// Loads an existing persisted identity from [storageDir], or generates and persists
  /// a fresh ECDSA P-256 X.509 v3 certificate & protected private key.
  static Future<BridgeTlsIdentity> loadOrCreate(Directory storageDir) async {
    await storageDir.create(recursive: true);
    final certFile = File(p.join(storageDir.path, 'tls_cert.pem'));
    final keyFile = File(p.join(storageDir.path, 'tls_key.sec'));
    try {
      if (await certFile.exists() && await keyFile.exists()) {
        final certPem = await certFile.readAsString();
        final rawKey = await keyFile.readAsString();
        final keyPem = await PlatformSecretStore.unprotect(rawKey.trim());
        if (certPem.contains('BEGIN CERTIFICATE') &&
            keyPem.contains('BEGIN PRIVATE KEY')) {
          final der = _decodePem(certPem);
          if (der.isNotEmpty) {
            final identity = BridgeTlsIdentity._(
              certPem: certPem,
              keyPem: keyPem,
              certDer: der,
              fingerprint: crypto.sha256.convert(der).toString().toLowerCase(),
            );
            // Smoke-test BoringSSL parsing before accepting persisted files.
            identity.toServerContext();
            return identity;
          }
        }
      }
    } catch (_) {
      // Regenerate cleanly if corrupted or moved to another OS user profile.
    }

    final generated = generateSelfSigned();
    try {
      await certFile.writeAsString(generated.certPem, flush: true);
      final protectedKey = await PlatformSecretStore.protect(generated.keyPem);
      await keyFile.writeAsString(protectedKey, flush: true);
      if (!Platform.isWindows) {
        try {
          await Process.run('chmod', ['600', keyFile.path]);
        } catch (_) {}
      }
    } catch (_) {}
    return generated;
  }

  /// Generates a fresh RFC 5280 X.509 v3 self-signed ECDSA P-256 certificate
  /// and PKCS#8 private key in PEM format.
  static BridgeTlsIdentity generateSelfSigned({String commonName = 'LocalBridge'}) {
    final rnd = Random.secure();
    final seed = Uint8List.fromList(List<int>.generate(32, (_) => rnd.nextInt(256)));
    final secureRandom = pc.FortunaRandom()..seed(pc.KeyParameter(seed));

    final ecParams = pc.ECCurve_secp256r1();
    final keyGen = pc.ECKeyGenerator()
      ..init(pc.ParametersWithRandom(pc.ECKeyGeneratorParameters(ecParams), secureRandom));
    final pair = keyGen.generateKeyPair();
    final pub = pair.publicKey;
    final priv = pair.privateKey;

    final pubBytes = pub.Q!.getEncoded(false);
    final privBytes = _bigIntToFixedBytes(priv.d!, 32);

    // 1. PKCS#8 PrivateKeyInfo (RFC 5958 + RFC 5915 ECPrivateKey)
    final ecPrivSeq = ASN1Sequence()
      ..add(ASN1Integer.fromInt(1))
      ..add(ASN1OctetString(privBytes))
      ..add(_explicitTagged(1, ASN1BitString(pubBytes)));

    final ecAlgId = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([1, 2, 840, 10045, 2, 1])) // id-ecPublicKey
      ..add(ASN1ObjectIdentifier([1, 2, 840, 10045, 3, 1, 7])); // prime256v1

    final pkcs8 = ASN1Sequence()
      ..add(ASN1Integer.fromInt(0))
      ..add(ecAlgId)
      ..add(ASN1OctetString(ecPrivSeq.encodedBytes));
    final keyPem = _encodePem('PRIVATE KEY', pkcs8.encodedBytes);

    // 2. X.509 v3 TBSCertificate (RFC 5280)
    final serialBytes = List<int>.generate(16, (_) => rnd.nextInt(256));
    serialBytes[0] = (serialBytes[0] & 0x7F) | 0x01; // positive non-zero serial
    var serial = BigInt.zero;
    for (final b in serialBytes) {
      serial = (serial << 8) | BigInt.from(b);
    }

    final sigAlgId = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([1, 2, 840, 10045, 4, 3, 2])); // ecdsa-with-SHA256

    ASN1Sequence buildName(String cn) {
      final atv = ASN1Sequence()
        ..add(ASN1ObjectIdentifier([2, 5, 4, 3])) // CN
        ..add(ASN1UTF8String(cn));
      final rdn = ASN1Set()..add(atv);
      return ASN1Sequence()..add(rdn);
    }

    final now = DateTime.now().toUtc();
    final validity = ASN1Sequence()
      ..add(ASN1UtcTime(now.subtract(const Duration(minutes: 5))))
      ..add(ASN1UtcTime(now.add(const Duration(days: 3650))));

    final spki = ASN1Sequence()
      ..add(ecAlgId)
      ..add(ASN1BitString(pubBytes));

    // Extensions: BasicConstraints(CA:false), KeyUsage(digitalSignature), EKU(serverAuth, clientAuth)
    final extBasic = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([2, 5, 29, 19]))
      ..add(ASN1Boolean(true))
      ..add(ASN1OctetString(ASN1Sequence().encodedBytes));

    final extKeyUsage = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([2, 5, 29, 15]))
      ..add(ASN1Boolean(true))
      ..add(ASN1OctetString(ASN1BitString(const [0x80], unusedbits: 7).encodedBytes));

    final ekuSeq = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([1, 3, 6, 1, 5, 5, 7, 3, 1])) // serverAuth
      ..add(ASN1ObjectIdentifier([1, 3, 6, 1, 5, 5, 7, 3, 2])); // clientAuth
    final extEku = ASN1Sequence()
      ..add(ASN1ObjectIdentifier([2, 5, 29, 37]))
      ..add(ASN1OctetString(ekuSeq.encodedBytes));

    final extensionsSeq = ASN1Sequence()
      ..add(extBasic)
      ..add(extKeyUsage)
      ..add(extEku);

    final tbs = ASN1Sequence()
      ..add(_explicitTagged(0, ASN1Integer.fromInt(2))) // v3
      ..add(ASN1Integer(serial))
      ..add(sigAlgId)
      ..add(buildName(commonName))
      ..add(validity)
      ..add(buildName(commonName))
      ..add(spki)
      ..add(_explicitTagged(3, extensionsSeq));

    final tbsDer = tbs.encodedBytes;

    // RFC 6979 deterministic ECDSA-SHA256 signature via pointycastle
    final signer = pc.ECDSASigner(pc.SHA256Digest(), pc.HMac(pc.SHA256Digest(), 64))
      ..init(true, pc.PrivateKeyParameter<pc.ECPrivateKey>(priv));
    final ecSig = signer.generateSignature(tbsDer) as pc.ECSignature;
    final sigDer = (ASN1Sequence()
          ..add(ASN1Integer(ecSig.r))
          ..add(ASN1Integer(ecSig.s)))
        .encodedBytes;

    final cert = ASN1Sequence()
      ..add(tbs)
      ..add(sigAlgId)
      ..add(ASN1BitString(sigDer));

    final certDer = cert.encodedBytes;
    final certPem = _encodePem('CERTIFICATE', certDer);
    final fp = crypto.sha256.convert(certDer).toString().toLowerCase();

    return BridgeTlsIdentity._(
      certPem: certPem,
      keyPem: keyPem,
      certDer: certDer,
      fingerprint: fp,
    );
  }

  static ASN1Object _explicitTagged(int tagNumber, ASN1Object inner) {
    final innerBytes = inner.encodedBytes;
    final out = BytesBuilder(copy: false);
    out.addByte(0xA0 | (tagNumber & 0x1F));
    _writeDerLength(out, innerBytes.length);
    out.add(innerBytes);
    return ASN1Object.fromBytes(out.toBytes());
  }

  static void _writeDerLength(BytesBuilder out, int len) {
    if (len < 0x80) {
      out.addByte(len);
      return;
    }
    final bytes = <int>[];
    var v = len;
    while (v > 0) {
      bytes.insert(0, v & 0xFF);
      v >>= 8;
    }
    out.addByte(0x80 | bytes.length);
    out.add(bytes);
  }

  static Uint8List _bigIntToFixedBytes(BigInt value, int size) {
    final out = Uint8List(size);
    var v = value;
    for (var i = size - 1; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xFF)).toInt();
      v >>= 8;
    }
    return out;
  }

  static String _encodePem(String label, Uint8List der) {
    final b64 = base64Encode(der);
    final buf = StringBuffer('-----BEGIN $label-----\n');
    for (var i = 0; i < b64.length; i += 64) {
      final end = min(i + 64, b64.length);
      buf.writeln(b64.substring(i, end));
    }
    buf.writeln('-----END $label-----');
    return buf.toString();
  }

  static Uint8List _decodePem(String pem) {
    final lines = pem
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('-----'))
        .join();
    return base64Decode(lines);
  }
}

/// Bounded per-IP brute-force rate limiter for Remote Access Keys (`x-lb-key`).
class RemoteAuthRateLimiter {
  static const int maxTrackedIps = 256;
  static const int maxFailures = 5;
  static const Duration lockoutDuration = Duration(minutes: 15);

  final Map<String, ({int count, DateTime updatedAt})> _entries = {};

  bool isLockedOut(String ip) {
    final entry = _entries[ip];
    if (entry == null) return false;
    if (DateTime.now().difference(entry.updatedAt) > lockoutDuration) {
      _entries.remove(ip);
      return false;
    }
    return entry.count >= maxFailures;
  }

  void recordFailure(String ip) {
    final now = DateTime.now();
    final prev = _entries.remove(ip);
    final nextCount = (prev != null && now.difference(prev.updatedAt) <= lockoutDuration)
        ? prev.count + 1
        : 1;
    _entries[ip] = (count: nextCount, updatedAt: now);
    while (_entries.length > maxTrackedIps) {
      _entries.remove(_entries.keys.first);
    }
  }

  void clearIp(String ip) => _entries.remove(ip);
  void clearAll() => _entries.clear();
}

/// Core network, cryptographic, and sanitization security guards.
class SecurityGuards {
  static const int defaultMaxResponseBytes = 2 * 1024 * 1024; // 2 MB

  /// Generates a 128-bit cryptographically secure access key (26 Base32 chars).
  static String generateRemoteKey() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    // 26 * 5 = 130 bits of CSPRNG entropy.
    return List.generate(26, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
  }

  /// Constant-time key verification.
  static bool verifyRemoteKey(String? supplied, String expected) {
    if (supplied == null || supplied.isEmpty || expected.isEmpty) return false;
    return constantTimeEquals(supplied.trim(), expected.trim());
  }

  /// True for RFC1918 / loopback / link-local addresses.
  ///
  /// CGNAT `100.64.0.0/10` is NOT treated as local by default (protects against
  /// ISP CGNAT neighbors bypassing remote auth). It is only treated as local if
  /// [trustMeshVpn] is explicitly enabled AND this host itself holds a `100.64.0.0/10` IP.
  static bool isLocalAddress(
    InternetAddress addr, {
    bool trustMeshVpn = false,
    Iterable<String> localIps = const [],
  }) {
    if (addr.isLoopback || addr.isLinkLocal) return true;
    final raw = addr.rawAddress;
    if (raw.length != 4) return false;
    final b0 = raw[0], b1 = raw[1];
    if (b0 == 10 || (b0 == 172 && b1 >= 16 && b1 <= 31) || (b0 == 192 && b1 == 168)) {
      return true;
    }
    if (trustMeshVpn && b0 == 100 && b1 >= 64 && b1 <= 127) {
      return localIps.any((ip) {
        final parsed = InternetAddress.tryParse(ip);
        if (parsed == null || parsed.rawAddress.length != 4) return false;
        return parsed.rawAddress[0] == 100 &&
            parsed.rawAddress[1] >= 64 &&
            parsed.rawAddress[1] <= 127;
      });
    }
    return false;
  }

  /// Validates `/api/*` requests against DNS rebinding (`Host`), browser CSRF
  /// (`Origin` / `Sec-Fetch-Site`), and content-type confusion.
  ///
  /// Returns `null` if valid, or a `(statusCode, error)` rejection tuple.
  static ({int status, String error})? validateApiRequest(
    HttpRequest req, {
    required Set<String> localIps,
    required bool isStateChanging,
    required bool requireJson,
    bool remoteEnabled = false,
  }) {
    // 1. CSRF defense: reject cross-site browser requests on state-changing APIs.
    if (isStateChanging) {
      final secFetchSite = req.headers.value('sec-fetch-site')?.toLowerCase();
      if (secFetchSite == 'cross-site') {
        return (status: 403, error: 'cross-site request blocked');
      }
      final origin = req.headers.value('origin');
      if (origin != null && origin.isNotEmpty) {
        final originUri = Uri.tryParse(origin);
        final hostHeader = req.headers.value(HttpHeaders.hostHeader);
        final reqHost = _extractHost(hostHeader);
        if (originUri == null ||
            originUri.host.isEmpty ||
            (reqHost != null && originUri.host.toLowerCase() != reqHost.toLowerCase())) {
          return (status: 403, error: 'cross-origin request blocked');
        }
      }
    }

    // 2. DNS Rebinding defense: verify Host header matches a local IP/loopback
    //    (unless remote access is explicitly enabled and authenticated later).
    final hostHeader = req.headers.value(HttpHeaders.hostHeader);
    if (hostHeader != null && hostHeader.isNotEmpty) {
      final reqHost = _extractHost(hostHeader)?.toLowerCase() ?? '';
      final isLiteralIp = InternetAddress.tryParse(reqHost) != null;
      final isLocalHost = reqHost == 'localhost' ||
          reqHost == '127.0.0.1' ||
          reqHost == '::1' ||
          localIps.contains(reqHost);
      if (!isLocalHost && !isLiteralIp && !remoteEnabled) {
        return (status: 403, error: 'invalid host header');
      }
    }

    // 3. Enforce JSON content type on JSON POST APIs (blocks simple HTML form CSRF).
    if (requireJson) {
      final ct = req.headers.contentType?.mimeType.toLowerCase() ?? '';
      if (ct != 'application/json') {
        return (status: 415, error: 'application/json required');
      }
    }

    return null;
  }

  static String? _extractHost(String? hostHeader) {
    if (hostHeader == null || hostHeader.isEmpty) return null;
    final trimmed = hostHeader.trim();
    if (trimmed.startsWith('[')) {
      final end = trimmed.indexOf(']');
      return end > 1 ? trimmed.substring(1, end) : null;
    }
    final colon = trimmed.lastIndexOf(':');
    return colon > 0 ? trimmed.substring(0, colon) : trimmed;
  }

  /// Sanitizes incoming filenames against path traversal, Windows reserved names,
  /// control characters, and Unicode BiDi override spoofing (`U+202E` etc.).
  static String sanitizeFileName(String name) {
    final cleaned = p
        .basename(name.replaceAll('\\', '/'))
        // Strip BiDi override/isolate/mark characters + ASCII control chars + path chars.
        .replaceAll(RegExp(r'[\u202A-\u202E\u2066-\u2069\u200E\u200F\x00-\x1F\x7F]'), '')
        .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
        .trim()
        .replaceFirst(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty || cleaned == '.' || cleaned == '..') return 'file';
    if (RegExp(r'^(con|prn|aux|nul|com[0-9¹²³]|lpt[0-9¹²³])(\.|$)',
            caseSensitive: false)
        .hasMatch(cleaned)) {
      return '_$cleaned';
    }
    return cleaned;
  }

  /// Reads an HTTP response stream up to [maxBytes] to defend against OOM attacks.
  static Future<String> readBoundedUtf8(
    Stream<List<int>> stream, {
    int maxBytes = defaultMaxResponseBytes,
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final buf = BytesBuilder(copy: false);
    await for (final chunk in stream.timeout(timeout)) {
      if (buf.length + chunk.length > maxBytes) {
        throw const FormatException('Response exceeds maximum allowed size');
      }
      buf.add(chunk);
    }
    return utf8.decode(buf.toBytes(), allowMalformed: true);
  }

  /// Creates an [HttpClient] configured for LocalBridge TOFU / pinned TLS.
  ///
  /// When [expectedFingerprint] is non-empty, ONLY a server presenting that exact
  /// SHA-256 certificate fingerprint is accepted (MITM protection).
  /// When [onObservedFingerprint] is provided, the peer's certificate fingerprint
  /// is reported back so the caller can pin it on first use.
  static HttpClient createTlsHttpClient({
    Duration connectionTimeout = const Duration(seconds: 5),
    Duration idleTimeout = const Duration(seconds: 4),
    String? expectedFingerprint,
    void Function(String fingerprint)? onObservedFingerprint,
  }) {
    final client = HttpClient()
      ..connectionTimeout = connectionTimeout
      ..idleTimeout = idleTimeout;
    final expected = (expectedFingerprint ?? '').trim().toLowerCase();
    client.badCertificateCallback = (X509Certificate cert, String host, int port) {
      final actual = BridgeTlsIdentity.certSha256Hex(cert);
      onObservedFingerprint?.call(actual);
      if (expected.isNotEmpty) {
        return constantTimeEquals(actual, expected);
      }
      // TOFU: accept valid self-signed LocalBridge certificate on first contact.
      return actual.length == 64;
    };
    return client;
  }
}
