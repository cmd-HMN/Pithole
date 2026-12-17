/// Pure-Dart geohash encoder matching backend/app/agent/tools.py bit-for-bit.
const _base32 = '0123456789bcdefghjkmnpqrstuvwxyz';

String encodeGeohash(double lat, double lon, {int precision = 7}) {
  var latLo = -90.0;
  var latHi = 90.0;
  var lonLo = -180.0;
  var lonHi = 180.0;
  var bits = 0;
  var ch = 0;
  var even = true;
  final out = StringBuffer();

  while (out.length < precision) {
    if (even) {
      final mid = (lonLo + lonHi) / 2.0;
      if (lon >= mid) {
        ch = (ch << 1) | 1;
        lonLo = mid;
      } else {
        ch <<= 1;
        lonHi = mid;
      }
    } else {
      final mid = (latLo + latHi) / 2.0;
      if (lat >= mid) {
        ch = (ch << 1) | 1;
        latLo = mid;
      } else {
        ch <<= 1;
        latHi = mid;
      }
    }
    even = !even;
    bits++;
    if (bits == 5) {
      out.write(_base32[ch]);
      bits = 0;
      ch = 0;
    }
  }
  return out.toString();
}
