// ===== F-3: SEEDED RANDOMNESS (bit-exact with the web build) =====
// mulberry32 on unsigned 32-bit ints, with an explicit 16-bit-split multiply so
// it gives identical numbers on the Dart VM, AOT and dart2js (web).

const int _mask = 0xFFFFFFFF;

int _imul(int a, int b) {
  final ah = (a >> 16) & 0xFFFF, al = a & 0xFFFF;
  final bh = (b >> 16) & 0xFFFF, bl = b & 0xFFFF;
  return ((((ah * bl + al * bh) & 0xFFFF) << 16) + al * bl) & _mask;
}

/// Returns a generator of doubles in [0, 1), identical to index.html's
/// `mulberry32(seed)`.
double Function() mulberry32(int seed) {
  var a = seed & _mask;
  return () {
    a = (a + 0x6D2B79F5) & _mask;
    var t = _imul(a ^ (a >> 15), 1 | a);
    t = ((t + _imul(t ^ (t >> 7), 61 | t)) & _mask) ^ t;
    return ((t ^ (t >> 14)) & _mask) / 4294967296;
  };
}

int randInt(double Function() rnd, int n) => (rnd() * n).floor();

/// Fisher-Yates from the end, consuming the generator exactly like the web build.
List<T> shuffled<T>(double Function() rnd, List<T> arr) {
  final a = List<T>.of(arr);
  for (var i = a.length - 1; i > 0; i--) {
    final j = randInt(rnd, i + 1);
    final tmp = a[i];
    a[i] = a[j];
    a[j] = tmp;
  }
  return a;
}

/// Stable sort (JavaScript's Array.prototype.sort is stable; Dart's List.sort
/// is not, and the generator relies on stability for its tie orders).
List<T> stableSorted<T>(List<T> list, int Function(T a, T b) cmp) {
  if (list.length < 2) return List<T>.of(list);
  final mid = list.length ~/ 2;
  final l = stableSorted(list.sublist(0, mid), cmp), r = stableSorted(list.sublist(mid), cmp);
  final out = <T>[];
  var i = 0, j = 0;
  while (i < l.length && j < r.length) {
    if (cmp(r[j], l[i]) < 0) {
      out.add(r[j++]);
    } else {
      out.add(l[i++]);
    }
  }
  while (i < l.length) {
    out.add(l[i++]);
  }
  while (j < r.length) {
    out.add(r[j++]);
  }
  return out;
}

/// JavaScript Math.round (halves round toward +infinity).
int jsRound(double x) => (x + 0.5).floor();
