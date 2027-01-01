// پیدا کردن کالا از روی متن شنیده‌شده (که ممکن است غلط داشته باشد). Dart خالص.
import 'dart:math';

/// کلمه‌های انگلیسیِ رایج در اسم کالاها، به شکلی که فارسی گفته می‌شوند.
const _latin = {
  'micro': 'میکرو', 'type': 'تایپ', 'typc': 'تایپ سی', 'typ': 'تایپ', 'c': 'سی', 'usb': 'یو اس بی', 'aux': 'ای یو ایکس',
  'otg': 'او تی جی', 'led': 'ال ای دی', 'bulb': 'لامپ', 'cable': 'کابل', 'cabl': 'کابل', 'data': 'دیتا', 'car': 'ماشین',
  'holder': 'هولدر', 'carholder': 'هولدر ماشین', 'ofy': 'اوفی', 'ofyi': 'اوفی', 'ldnio': 'الدینیو', 'ldinio': 'الدینیو',
  'samsung': 'سامسونگ', 'sam': 'سامسونگ', 'jbl': 'جی بی ال', 'airpods': 'ایرپاد', 'pd': 'پی دی', 'not': 'نوت',
  'note': 'نوت', 'poco': 'پوکو', 'rm': 'ردمی', 'vabi': 'وبی', 'fns': 'اف ان اس', 'lenovo': 'لنوو', 'mini': 'مینی',
};

/// حرف‌هایی که صدای یکسان دارند یکی می‌شوند.
const _same = {
  'ي': 'ی', 'ك': 'ک', 'ة': 'ه', 'آ': 'ا', 'أ': 'ا', 'إ': 'ا', 'ؤ': 'و', 'ئ': 'ی', 'ص': 'س', 'ث': 'س', 'ذ': 'ز', 'ض': 'ز',
  'ظ': 'ز', 'ط': 'ت', 'ح': 'ه', 'غ': 'ق',
};

const _skip = {'تا', 'عدد', 'دونه', 'یه', 'یک', 'دو', 'سه', 'چهار', 'پنج', 'رو', 'را', 'قیمت', 'چند', 'چنده', 'داریم', 'موجودی', 'فروختم', 'بده', 'تومن', 'تومان'};

List<String> tokens(String text) {
  var s = text.toLowerCase();
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i');
  }
  s = s.split('').map((c) => _same[c] ?? c).join();
  final out = <String>[];
  for (final m in RegExp(r'[a-z]+|[0-9]+|[\u0621-\u06d3]+').allMatches(s.replaceAll('\u200c', ''))) {
    final w = m[0]!;
    out.addAll((_latin[w] ?? w).split(' ').map((p) => p.split('').map((c) => _same[c] ?? c).join()));
  }
  return out;
}

double _similar(String a, String b) {
  if (a == b) return 1;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1));
    }
    prev = cur;
  }
  return 1 - prev[b.length] / max(a.length, b.length);
}

/// نزدیک‌ترین [limit] اسم به متن گفته‌شده، به ترتیب شباهت.
List<String> matchNames(String heard, List<String> names, {int limit = 3}) {
  final q = tokens(heard).where((t) => !_skip.contains(t)).toList();
  if (q.isEmpty) return [];
  final docs = [for (final n in names) tokens(n)];
  // کلمه‌ای که در کالاهای کمتری هست ارزش بیشتری دارد.
  double weight(String t) {
    var df = 0;
    for (final d in docs) {
      if (d.any((w) => _similar(t, w) >= 0.75)) df++;
    }
    return 1 + log((names.length + 1) / (df + 1));
  }

  final w = [for (final t in q) weight(t)];
  final total = w.fold(0.0, (a, b) => a + b);
  final scored = <(double, String)>[];
  for (var k = 0; k < names.length; k++) {
    // جفت‌کلمه‌های چسبیده هم بررسی می‌شوند، مثل «پاور بانک» و «پاوربانک».
    final d = docs[k];
    final cand = {...d, for (var i = 0; i + 1 < d.length; i++) d[i] + d[i + 1]};
    var score = 0.0;
    for (var i = 0; i < q.length; i++) {
      var best = 0.0;
      for (final c in cand) {
        best = max(best, _similar(q[i], c));
      }
      if (best >= 0.4) score += w[i] * best * best;
    }
    // در امتیاز برابر، اسم کوتاه‌تر جلوتر است.
    if (score / total > 0.25) scored.add((score / total - d.length * 0.002, names[k]));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final s in scored.take(limit)) s.$2];
}
