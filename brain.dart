// هوش مصنوعی کوچک و آفلاین دستیار: فهمیدن خواسته، عدد و بازه‌ی زمانی. Dart خالص.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'brain_weights.dart';

final Int8List _w = base64Decode(brainData).buffer.asInt8List();

String _norm(String s) {
  s = s.toLowerCase();
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll('۰۱۲۳۴۵۶۷۸۹'[i], '$i').replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  return s.replaceAll('ي', 'ی').replaceAll('ك', 'ک').replaceAll('آ', 'ا').replaceAll('أ', 'ا').replaceAll('\u200c', ' ');
}

List<String> _words(String s) => [for (final m in RegExp(r'[a-z]+|[0-9]+|[\u0621-\u06d3]+').allMatches(_norm(s))) m[0]!];

/// خواسته‌ی کاربر و میزان اطمینان (۰ تا ۱).
(String, double) understand(String text) {
  final w = [for (final x in _words(text)) x.replaceAll(RegExp(r'[0-9]+'), '0')];
  final t = ' ${w.join(' ')} ';
  final grams = [
    for (final x in w) 'w:$x',
    for (var i = 0; i + 1 < w.length; i++) 'b:${w[i]} ${w[i + 1]}',
    for (var n = 2; n <= 4; n++)
      for (var i = 0; i + n <= t.length; i++) t.substring(i, i + n),
  ];
  final v = <int, double>{};
  for (final g in grams) {
    var h = 2166136261;
    for (final c in g.codeUnits) {
      h = ((h ^ c) * 16777619) & 0xffffffff;
    }
    v.update(h % brainDim, (x) => x + 1, ifAbsent: () => 1);
  }
  final len = sqrt(v.values.fold<double>(0, (a, b) => a + b * b));
  final n = brainLabels.length;
  final z = List<double>.generate(n, (k) => brainBias[k]);
  v.forEach((i, x) {
    for (var k = 0; k < n; k++) {
      z[k] += x / len * _w[i * n + k] * brainScale;
    }
  });
  final top = z.reduce(max);
  final e = [for (final x in z) exp(x - top)];
  final best = z.indexOf(top);
  return (brainLabels[best], 1 / e.fold<double>(0, (a, b) => a + b));
}

const _num = {
  'یک': 1, 'یه': 1, 'دو': 2, 'سه': 3, 'چهار': 4, 'پنج': 5, 'شش': 6, 'شیش': 6, 'هفت': 7, 'هشت': 8, 'نه': 9, 'ده': 10,
  'یازده': 11, 'دوازده': 12, 'سیزده': 13, 'چهارده': 14, 'پانزده': 15, 'پونزده': 15, 'شانزده': 16, 'شونزده': 16,
  'هفده': 17, 'هجده': 18, 'نوزده': 19, 'بیست': 20, 'سی': 30, 'چهل': 40, 'پنجاه': 50, 'شصت': 60, 'هفتاد': 70,
  'هشتاد': 80, 'نود': 90, 'صد': 100, 'یکصد': 100, 'دویست': 200, 'سیصد': 300, 'چهارصد': 400, 'پانصد': 500,
  'پونصد': 500, 'ششصد': 600, 'شیشصد': 600, 'هفتصد': 700, 'هشتصد': 800, 'نهصد': 900,
};

/// عددهای داخل جمله به ترتیب؛ مثل «صد و بیست هزار» = ۱۲۰۰۰۰. جای هر عدد هم برمی‌گردد.
List<(int, int, int)> numbers(List<String> w) {
  final out = <(int, int, int)>[];
  var i = 0;
  while (i < w.length) {
    var total = 0, cur = 0, j = i, end = i;
    while (j < w.length) {
      final x = w[j], d = int.tryParse(x) ?? _num[x];
      if (d != null) {
        // «دو صد» یعنی ۲۰۰
        cur = (d == 100 && cur > 0 && cur < 10) ? cur * 100 : cur + d;
      } else if (x == 'هزار') {
        total += max(cur, 1) * 1000;
        cur = 0;
      } else if (x == 'میلیون' || x == 'ملیون') {
        total += max(cur, 1) * 1000000;
        cur = 0;
      } else if (x == 'و' && j > i) {
        j++;
        continue;
      } else {
        break;
      }
      end = ++j;
    }
    if (end > i) {
      out.add((total + cur, i, end));
      i = end;
    } else {
      i++;
    }
  }
  return out;
}

String periodOf(String text) {
  final t = _norm(text);
  if (t.contains('دیروز')) return 'yesterday';
  if (t.contains('هفته')) return 'week';
  if (t.contains(RegExp(r'(^| )ماه'))) return 'month';
  if (t.contains(RegExp('تا حالا|کلا|از اول'))) return 'all';
  return 'today';
}

const _commands = {
  'قیمت', 'فروش', 'خرید', 'رو', 'را', 'بکن', 'کن', 'بشه', 'شود', 'شد', 'بزن', 'بذار', 'چنده', 'چند', 'چقدره', 'چقدر', 'چقه',
  'است', 'هست', 'تومن', 'تومان', 'تا', 'عدد', 'دانه', 'دونه', 'داریم', 'موجودی', 'تعداد', 'از', 'به', 'اضافه', 'زیاد',
  'حذف', 'پاک', 'پاکش', 'کالا', 'کالای', 'مونده', 'مانده', 'باقی', 'تموم', 'شده', 'تغییر', 'بده', 'این', 'بعد', 'آوردم',
  'اوردم', 'وارد', 'انبار', 'لیست', 'بردار', 'دیگه', 'نمیارم', 'کنش', 'حذفش', 'مغازه', 'تو', 'لطفا', 'بگو', 'ببین', 'خب',
  'چن', 'میشه', 'ثبت', 'بهش', 'و', 'هزار', 'میلیون',
};

/// اسم کالا و عدد را از جمله جدا می‌کند. [money] برای مبلغ و [count] برای تعداد.
({String name, int? money, int? count}) slots(String intent, String text) {
  final w = _words(text);
  final nums = numbers(w);
  final used = <int>{};
  int? money, count;
  void use((int, int, int) n) {
    for (var i = n.$2; i < n.$3; i++) {
      used.add(i);
    }
  }

  if (nums.isNotEmpty && (intent == 'set_sell' || intent == 'set_buy' || intent == 'expense')) {
    // بزرگ‌ترین عدد مبلغ است؛ عددهای دیگر ممکن است جزو اسم کالا باشند.
    final n = nums.reduce((a, b) => b.$1 >= a.$1 ? b : a);
    money = n.$1;
    use(n);
  }
  if (nums.isNotEmpty && (intent == 'add_qty' || intent == 'set_qty')) {
    // تعداد: عددی که بعدش «تا/عدد» آمده، وگرنه آخرین عدد در «تعیین» و اولین عدد در «افزودن».
    const unit = {'تا', 'عدد', 'دانه', 'دونه'};
    final n = nums.where((n) => n.$3 < w.length && unit.contains(w[n.$3])).firstOrNull ?? (intent == 'set_qty' ? nums.last : nums.first);
    count = n.$1;
    use(n);
  }
  final name = [for (var i = 0; i < w.length; i++) if (!used.contains(i) && !_commands.contains(w[i])) w[i]].join(' ');
  return (name: name, money: money, count: count);
}
