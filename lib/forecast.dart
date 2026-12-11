// پیش‌بینی موجودی (بدون Flutter و بدون اینترنت): از روی سرعت فروش هر کالا.
import 'logic.dart';

class Forecast {
  final Product p;
  final double perDay; // میانگین فروش روزانه
  final int sold; // تعداد فروخته‌شده در بازه
  final double? daysLeft; // null یعنی فروش نداشته
  final int suggest; // تعداد پیشنهادی خرید
  Forecast(this.p, this.perDay, this.sold, this.daysLeft, this.suggest);
}

/// فروش هر کالا (تعداد خالص، بعد از برگشتی‌ها) در [window] روز اخیر.
Map<String, int> soldInWindow(List<Invoice> inv, DateTime now, int window) {
  final from = now.subtract(Duration(days: window));
  final m = <String, int>{};
  for (final v in inv) {
    if (v.voided || v.date.isBefore(from) || v.date.isAfter(now)) continue;
    for (final l in v.lines) {
      final q = netQ(l);
      if (q > 0) m['${l['id']}'] = (m['${l['id']}'] ?? 0) + q;
    }
  }
  return m;
}

/// کالاهایی که طبق سرعت فروش تا [horizon] روز دیگر تمام می‌شوند.
/// [cover] = برای چند روز فروش، خرید پیشنهاد شود.
List<Forecast> forecastStock(List<Product> prods, List<Invoice> inv, DateTime now, {int window = 30, int horizon = 14, int cover = 30}) {
  final sold = soldInWindow(inv, now, window);
  final out = <Forecast>[];
  for (final p in prods) {
    final s = sold[p.id] ?? 0;
    if (s <= 0) continue;
    final rate = s / window;
    final left = p.qty <= 0 ? 0.0 : p.qty / rate;
    if (left > horizon) continue;
    final need = (rate * cover).ceil() - p.qty;
    out.add(Forecast(p, rate, s, left, need < 1 ? 1 : need));
  }
  out.sort((a, b) => a.daysLeft!.compareTo(b.daysLeft!));
  return out;
}
