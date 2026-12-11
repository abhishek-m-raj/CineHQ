import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart AES-GCM (SP 800-38D) authenticated decryption helper.
class AesGcm {
  static const List<int> _sbox = [
    0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7, 0xab, 0x76,
    0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf, 0x9c, 0xa4, 0x72, 0xc0,
    0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5, 0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15,
    0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a, 0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75,
    0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e, 0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84,
    0x53, 0xd1, 0x00, 0xed, 0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf,
    0xd0, 0xef, 0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
    0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff, 0xf3, 0xd2,
    0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d, 0x64, 0x5d, 0x19, 0x73,
    0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee, 0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb,
    0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c, 0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79,
    0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5, 0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08,
    0xba, 0x78, 0x25, 0x2e, 0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a,
    0x70, 0x3e, 0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
    0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55, 0x28, 0xdf,
    0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f, 0xb0, 0x54, 0xbb, 0x16,
  ];

  static const List<int> _rcon = [
    0x00, 0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36,
  ];

  /// Decodes a base64 or URL-safe base64 string (with or without padding).
  static Uint8List decodeBase64Url(String input) {
    final normalized = input.trim().replaceAll('-', '+').replaceAll('_', '/');
    final mod = normalized.length % 4;
    if (mod == 1) {
      throw const FormatException('Invalid base64url length');
    }
    final padded = mod == 0 ? normalized : normalized + ('=' * (4 - mod));
    return base64.decode(padded);
  }

  /// Decodes a hex string into raw bytes.
  static Uint8List decodeHex(String hex) {
    final clean = hex.trim();
    if (clean.length.isOdd) {
      throw const FormatException('Hex string must have even length');
    }
    final out = Uint8List(clean.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(clean.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  /// Decrypts [cipherWithTag] (ciphertext followed by 16-byte auth tag) using
  /// AES-128/192/256-GCM with 12-byte [iv] and optional [aad].
  static Uint8List decrypt({
    required Uint8List key,
    required Uint8List iv,
    required Uint8List cipherWithTag,
    Uint8List? aad,
  }) {
    if (iv.length != 12) {
      throw ArgumentError.value(iv.length, 'iv.length', 'Expected 12-byte IV');
    }
    if (cipherWithTag.length < 16) {
      throw const FormatException('Ciphertext too short for GCM auth tag');
    }

    final roundKeys = _expandKey(key);
    final nr = roundKeys.length ~/ 16 - 1;

    final ciphertextLen = cipherWithTag.length - 16;
    final ciphertext = Uint8List.sublistView(cipherWithTag, 0, ciphertextLen);
    final providedTag = Uint8List.sublistView(cipherWithTag, ciphertextLen);

    final hashSubkey = _encryptBlock(Uint8List(16), roundKeys, nr);

    final j0 = Uint8List(16)..setRange(0, 12, iv);
    j0[15] = 1;

    final aadBytes = aad ?? Uint8List(0);
    final s = _ghash(hashSubkey, aadBytes, ciphertext);
    final eJ0 = _encryptBlock(j0, roundKeys, nr);
    var diff = 0;
    for (var i = 0; i < 16; i++) {
      diff |= (s[i] ^ eJ0[i]) ^ providedTag[i];
    }
    if (diff != 0) {
      throw const FormatException('AES-GCM authentication tag mismatch');
    }

    final counter = Uint8List.fromList(j0);
    _incrementCounter(counter);
    return _gctr(roundKeys, nr, counter, ciphertext);
  }

  /// Decrypts a base64url payload formatted as `IV (12 bytes) || ciphertext || tag (16 bytes)`.
  static String decryptBase64UrlToUtf8({
    required Uint8List key,
    required String encodedPayload,
  }) {
    final raw = decodeBase64Url(encodedPayload);
    if (raw.length < 28) {
      throw const FormatException('Encrypted payload too short');
    }
    final iv = Uint8List.sublistView(raw, 0, 12);
    final body = Uint8List.sublistView(raw, 12);
    final plain = decrypt(key: key, iv: iv, cipherWithTag: body);
    return utf8.decode(plain);
  }

  static Uint8List _expandKey(Uint8List key) {
    final nk = key.length ~/ 4;
    if (nk != 4 && nk != 6 && nk != 8) {
      throw ArgumentError.value(key.length, 'key.length', 'Invalid AES key size');
    }
    final nr = nk + 6;
    final totalWords = 4 * (nr + 1);
    final w = Uint8List(totalWords * 4);
    w.setRange(0, key.length, key);

    for (var i = nk; i < totalWords; i++) {
      final prev = (i - 1) * 4;
      var t0 = w[prev];
      var t1 = w[prev + 1];
      var t2 = w[prev + 2];
      var t3 = w[prev + 3];

      if (i % nk == 0) {
        final rot0 = _sbox[t1] ^ _rcon[i ~/ nk];
        final rot1 = _sbox[t2];
        final rot2 = _sbox[t3];
        final rot3 = _sbox[t0];
        t0 = rot0;
        t1 = rot1;
        t2 = rot2;
        t3 = rot3;
      } else if (nk > 6 && i % nk == 4) {
        t0 = _sbox[t0];
        t1 = _sbox[t1];
        t2 = _sbox[t2];
        t3 = _sbox[t3];
      }

      final back = (i - nk) * 4;
      final curr = i * 4;
      w[curr] = w[back] ^ t0;
      w[curr + 1] = w[back + 1] ^ t1;
      w[curr + 2] = w[back + 2] ^ t2;
      w[curr + 3] = w[back + 3] ^ t3;
    }
    return w;
  }

  static int _xtime(int x) => ((x << 1) ^ ((x & 0x80) != 0 ? 0x1b : 0)) & 0xff;

  static Uint8List _encryptBlock(Uint8List input, Uint8List roundKeys, int nr) {
    final s = Uint8List.fromList(input);
    for (var i = 0; i < 16; i++) {
      s[i] ^= roundKeys[i];
    }

    for (var round = 1; round <= nr; round++) {
      for (var i = 0; i < 16; i++) {
        s[i] = _sbox[s[i]];
      }

      // ShiftRows (column-major state)
      var tmp = s[1];
      s[1] = s[5];
      s[5] = s[9];
      s[9] = s[13];
      s[13] = tmp;

      tmp = s[2];
      s[2] = s[10];
      s[10] = tmp;
      tmp = s[6];
      s[6] = s[14];
      s[14] = tmp;

      tmp = s[15];
      s[15] = s[11];
      s[11] = s[7];
      s[7] = s[3];
      s[3] = tmp;

      if (round < nr) {
        for (var c = 0; c < 4; c++) {
          final i = c * 4;
          final a0 = s[i];
          final a1 = s[i + 1];
          final a2 = s[i + 2];
          final a3 = s[i + 3];
          final t = a0 ^ a1 ^ a2 ^ a3;
          s[i] = a0 ^ t ^ _xtime(a0 ^ a1);
          s[i + 1] = a1 ^ t ^ _xtime(a1 ^ a2);
          s[i + 2] = a2 ^ t ^ _xtime(a2 ^ a3);
          s[i + 3] = a3 ^ t ^ _xtime(a3 ^ a0);
        }
      }

      final rkOffset = round * 16;
      for (var i = 0; i < 16; i++) {
        s[i] ^= roundKeys[rkOffset + i];
      }
    }

    return s;
  }

  static void _incrementCounter(Uint8List counter) {
    for (var i = 15; i >= 12; i--) {
      counter[i] = (counter[i] + 1) & 0xff;
      if (counter[i] != 0) break;
    }
  }

  static Uint8List _gctr(
    Uint8List roundKeys,
    int nr,
    Uint8List initialCounter,
    Uint8List input,
  ) {
    final output = Uint8List(input.length);
    final counter = Uint8List.fromList(initialCounter);
    for (var offset = 0; offset < input.length; offset += 16) {
      final keystream = _encryptBlock(counter, roundKeys, nr);
      final blockLen =
          (offset + 16 <= input.length) ? 16 : (input.length - offset);
      for (var i = 0; i < blockLen; i++) {
        output[offset + i] = input[offset + i] ^ keystream[i];
      }
      _incrementCounter(counter);
    }
    return output;
  }

  static Uint8List _ghash(Uint8List h, Uint8List aad, Uint8List cipher) {
    final y = Uint8List(16);

    void processPadded(Uint8List data) {
      for (var offset = 0; offset < data.length; offset += 16) {
        final blockLen =
            (offset + 16 <= data.length) ? 16 : (data.length - offset);
        for (var i = 0; i < blockLen; i++) {
          y[i] ^= data[offset + i];
        }
        _gfMul(y, h);
      }
    }

    processPadded(aad);
    processPadded(cipher);

    final lenBlock = Uint8List(16);
    final aadBits = aad.length * 8;
    final cipherBits = cipher.length * 8;
    final bd = ByteData.sublistView(lenBlock);
    bd.setUint64(0, aadBits);
    bd.setUint64(8, cipherBits);
    for (var i = 0; i < 16; i++) {
      y[i] ^= lenBlock[i];
    }
    _gfMul(y, h);
    return y;
  }

  static void _gfMul(Uint8List x, Uint8List y) {
    final z = Uint8List(16);
    final v = Uint8List.fromList(y);

    for (var i = 0; i < 16; i++) {
      final byte = x[i];
      for (var bit = 7; bit >= 0; bit--) {
        if ((byte & (1 << bit)) != 0) {
          for (var j = 0; j < 16; j++) {
            z[j] ^= v[j];
          }
        }
        final lsb = v[15] & 1;
        for (var j = 15; j > 0; j--) {
          v[j] = ((v[j] >> 1) | ((v[j - 1] & 1) << 7)) & 0xff;
        }
        v[0] = (v[0] >> 1) & 0xff;
        if (lsb != 0) {
          v[0] ^= 0xe1;
        }
      }
    }

    x.setAll(0, z);
  }
}
