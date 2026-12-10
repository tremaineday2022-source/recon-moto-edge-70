import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart RFC 1321 MD5 hex digest (used for Gravatar email lookups).
String md5Hex(String input) {
  final bytes = utf8.encode(input);
  final bitLen = bytes.length * 8;
  final padLen = ((56 - (bytes.length + 1) % 64) + 64) % 64;
  final padded = Uint8List(bytes.length + 1 + padLen + 8);
  padded.setRange(0, bytes.length, bytes);
  padded[bytes.length] = 0x80;

  final lenData = ByteData.sublistView(padded, padded.length - 8);
  lenData.setUint32(0, bitLen & 0xFFFFFFFF, Endian.little);
  lenData.setUint32(4, (bitLen ~/ 0x100000000) & 0xFFFFFFFF, Endian.little);

  const shifts = <int>[
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ];

  const k = <int>[
    0xd76aa478, 0xe8c7b756, 0x242070db, 0xc1bdceee,
    0xf57c0faf, 0x4787c62a, 0xa8304613, 0xfd469501,
    0x698098d8, 0x8b44f7af, 0xffff5bb1, 0x895cd7be,
    0x6b901122, 0xfd987193, 0xa679438e, 0x49b40821,
    0xf61e2562, 0xc040b340, 0x265e5a51, 0xe9b6c7aa,
    0xd62f105d, 0x02441453, 0xd8a1e681, 0xe7d3fbc8,
    0x21e1cde6, 0xc33707d6, 0xf4d50d87, 0x455a14ed,
    0xa9e3e905, 0xfcefa3f8, 0x676f02d9, 0x8d2a4c8a,
    0xfffa3942, 0x8771f681, 0x6d9d6122, 0xfde5380c,
    0xa4beea44, 0x4bdecfa9, 0xf6bb4b60, 0xbebfbc70,
    0x289b7ec6, 0xeaa127fa, 0xd4ef3085, 0x04881d05,
    0xd9d4d039, 0xe6db99e5, 0x1fa27cf8, 0xc4ac5665,
    0xf4292244, 0x432aff97, 0xab9423a7, 0xfc93a039,
    0x655b59c3, 0x8f0ccc92, 0xffeff47d, 0x85845dd1,
    0x6fa87e4f, 0xfe2ce6e0, 0xa3014314, 0x4e0811a1,
    0xf7537e82, 0xbd3af235, 0x2ad7d2bb, 0xeb86d391,
  ];

  int a0 = 0x67452301;
  int b0 = 0xefcdab89;
  int c0 = 0x98badcfe;
  int d0 = 0x10325476;

  final view = ByteData.sublistView(padded);
  final m = List<int>.filled(16, 0);

  for (int offset = 0; offset < padded.length; offset += 64) {
    for (int j = 0; j < 16; j++) {
      m[j] = view.getUint32(offset + j * 4, Endian.little);
    }

    int a = a0;
    int b = b0;
    int c = c0;
    int d = d0;

    for (int i = 0; i < 64; i++) {
      int f;
      int g;
      if (i < 16) {
        f = (b & c) | ((~b & 0xFFFFFFFF) & d);
        g = i;
      } else if (i < 32) {
        f = (d & b) | ((~d & 0xFFFFFFFF) & c);
        g = (5 * i + 1) % 16;
      } else if (i < 48) {
        f = b ^ c ^ d;
        g = (3 * i + 5) % 16;
      } else {
        f = c ^ (b | (~d & 0xFFFFFFFF));
        g = (7 * i) % 16;
      }

      f = (f + a + k[i] + m[g]) & 0xFFFFFFFF;
      a = d;
      d = c;
      c = b;
      final s = shifts[i];
      final rot = ((f << s) | (f >>> (32 - s))) & 0xFFFFFFFF;
      b = (b + rot) & 0xFFFFFFFF;
    }

    a0 = (a0 + a) & 0xFFFFFFFF;
    b0 = (b0 + b) & 0xFFFFFFFF;
    c0 = (c0 + c) & 0xFFFFFFFF;
    d0 = (d0 + d) & 0xFFFFFFFF;
  }

  final out = Uint8List(16);
  final outView = ByteData.sublistView(out);
  outView.setUint32(0, a0, Endian.little);
  outView.setUint32(4, b0, Endian.little);
  outView.setUint32(8, c0, Endian.little);
  outView.setUint32(12, d0, Endian.little);

  return out.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
