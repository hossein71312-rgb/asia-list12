// تحلیل جمله‌ی گفتاری مثل «دو تا کابل شارژ» (بدون Flutter و بدون اینترنت).
import 'logic.dart';

class VoiceItem {
  final int qty;
  final String name;
  VoiceItem(this.qty, this.name);
}

const _ones = {
  'صفر': 0, 'یک': 1, 'دو': 2, 'سه': 3, 'چهار': 4, 'پنج': 5, 'شش': 6, 'شیش': 6, 'هفت': 7, 'هشت': 8, 'نه': 9, 'ده': 10,
  'یازده': 11, 'دوازده': 12, 'سیزده': 13, 'چهارده': 14, 'پانزده': 15, 'شانزده': 16, 'هفده': 17, 'هجده': 18, 'نوزده': 19,
};
const _tens = {'بیست': 20, 'سی': 30, 'چهل': 40, 'پنجاه': 50, 'شصت': 60, 'هفتاد': 70, 'هشتاد': 80, 'نود': 90, 'صد': 100};
const _fill = {'تا', 'عدد', 'دانه', 'تایی', 'عدد‌'};

int? _num(String t) {
  if (RegExp(r'^\d+$').hasMatch(t)) return int.parse(t);
  return _ones[t] ?? _tens[t];
}

/// از ابتدای [w] یک عدد (رقمی یا حروفی، مثل «بیست و پنج») می‌خواند؛ (عدد، تعداد کلمه‌ی مصرف‌شده).
(int, int)? _readNumber(List<String> w, int at) {
  if (at >= w.length) return null;
  final a = _num(w[at]);
  if (a == null) return null;
  var total = a, used = 1;
  if (_tens.containsKey(w[at]) && at + 2 < w.length + 0 && w[at + 1] == 'و') {
    final b = _ones[w[at + 2]];
    if (b != null && b > 0 && b < 10) {
      total += b;
      used = 3;
    }
  }
  return (total, used);
}

VoiceItem parseVoice(String text) {
  final w = hn(text).split(' ').where((e) => e.isNotEmpty).toList();
  if (w.isEmpty) return VoiceItem(1, '');
  var qty = 1;
  var rest = w;
  final lead = _readNumber(w, 0);
  if (lead != null && w.length > lead.$2) {
    qty = lead.$1;
    rest = w.sublist(lead.$2);
  } else {
    // عدد در آخر جمله: «کابل شارژ پنج تا»
    var end = w.length;
    while (end > 1 && _fill.contains(w[end - 1])) {
      end--;
    }
    for (var s = end - 1; s >= 1; s--) {
      final n = _readNumber(w, s);
      if (n != null && s + n.$2 == end) {
        qty = n.$1;
        rest = w.sublist(0, s);
        break;
      }
    }
  }
  while (rest.isNotEmpty && _fill.contains(rest.first)) {
    rest = rest.sublist(1);
  }
  if (qty < 1) qty = 1;
  return VoiceItem(qty, rest.join(' '));
}

/// کالاهایی که همه‌ی کلمه‌های [name] در نامشان هست؛ نزدیک‌ترین‌ها اول.
List<Product> matchProducts(String name, List<Product> list, {int max = 6}) {
  final q = hn(name).split(' ').where((e) => e.isNotEmpty).toList();
  if (q.isEmpty) return [];
  final scored = <MapEntry<Product, int>>[];
  for (final p in list) {
    final n = hn(p.name);
    if (!q.every((t) => n.contains(t))) continue;
    final extra = n.split(' ').length - q.length;
    scored.add(MapEntry(p, n == q.join(' ') ? -1 : extra));
  }
  scored.sort((a, b) => a.value.compareTo(b.value));
  return scored.take(max).map((e) => e.key).toList();
}
