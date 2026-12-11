// v1.9: one-tap backup to send out of the phone, stock forecast page, "new product" flag for the Rubika bot catalog.
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shamsi_date/shamsi_date.dart';
import 'forecast.dart';
import 'main.dart';
import 'sync.dart';

/// Makes a backup zip and opens the share sheet (Rubika, Bale, Telegram, e-mail, ...).
Future<void> backupNow(BuildContext c) async {
  try {
    final ar = Archive();
    for (final n in dataFiles) {
      final f = fData(n);
      if (await f.exists()) {
        final b = await f.readAsBytes();
        ar.addFile(ArchiveFile(n, b.length, b));
      }
    }
    final ph = Directory('${docDir.path}/photos');
    if (await ph.exists()) {
      for (final e in ph.listSync()) {
        if (e is File) {
          final b = await e.readAsBytes();
          ar.addFile(ArchiveFile('photos/${e.uri.pathSegments.last}', b.length, b));
        }
      }
    }
    final data = ZipEncoder().encode(ar);
    if (data == null) return;
    final tmp = await getTemporaryDirectory();
    final j = Jalali.now();
    final path = '${tmp.path}/asia-backup-${j.year}-${j.month}-${j.day}.zip';
    await File(path).writeAsBytes(data);
    st.lastBackup = DateTime.now().toIso8601String();
    await saveSt();
    await xShareFiles([XFile(path)], text: 'پشتیبان لیست قیمت');
  } catch (e, s) {
    logErr(e, s);
    if (c.mounted) snack(c, 'پشتیبان‌گیری انجام نشد');
  }
}

/// Ids already sent in an earlier bot catalog. null = never exported before.
Future<Set<String>?> botSentIds() async {
  try {
    final f = fData('botsent.json');
    if (!await f.exists()) return null;
    final a = jsonDecode(await f.readAsString());
    return a is List ? a.map((e) => '$e').toSet() : null;
  } catch (_) {
    return null;
  }
}

Future<void> botMarkSent(Iterable<String> ids) async {
  try {
    final old = await botSentIds() ?? <String>{};
    await fData('botsent.json').writeAsString(jsonEncode({...old, ...ids}.toList()), flush: true);
  } catch (e, s) {
    logErr(e, s);
  }
}

class ForecastPage extends StatefulWidget {
  const ForecastPage({super.key});
  @override
  State<ForecastPage> createState() => _ForecastState();
}

class _ForecastState extends State<ForecastPage> {
  int horizon = 14;

  String listText(List<Forecast> l) {
    final b = StringBuffer('لیست خرید پیشنهادی ${st.shop} — ${shamsi(DateTime.now())}\n\n');
    for (final f in l) {
      b.writeln('${f.p.name}: ${fa('${f.suggest}')} عدد');
    }
    return b.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    final l = forecastStock(items, invoices, DateTime.now(), horizon: horizon);
    return Scaffold(
      appBar: AppBar(
        title: const Text('پیش‌بینی موجودی'),
        actions: [IconButton(tooltip: 'ارسال لیست خرید', icon: const Icon(Icons.share), onPressed: l.isEmpty ? null : () => xShareText(listText(l)))],
      ),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Wrap(spacing: 8, children: [
          for (final d in const [7, 14, 30]) ChoiceChip(label: Text('تا ${fa('$d')} روز آینده'), selected: horizon == d, onSelected: (_) => setState(() => horizon = d)),
        ]),
        Card(child: ListTile(title: Text('${fa('${l.length}')} کالا تا ${fa('$horizon')} روز دیگر تمام می‌شود'), subtitle: const Text('بر اساس فروش ۳۰ روز اخیر'))),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('فعلاً کالایی در خطر تمام شدن نیست'))),
        for (final f in l)
          Card(
            child: ListTile(
              title: Text(f.p.name),
              subtitle: Text('موجودی ${fa('${f.p.qty}')} • روزی ${fa(f.perDay.toStringAsFixed(1))} عدد فروش'),
              trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text(f.daysLeft! < 1 ? 'تمام شده' : '${fa('${f.daysLeft!.round()}')} روز دیگر', style: TextStyle(fontWeight: FontWeight.bold, color: f.daysLeft! <= 3 ? Colors.red : Colors.orange)),
                Text('بخر: ${fa('${f.suggest}')}', style: const TextStyle(fontSize: 12)),
              ]),
            ),
          ),
        Padding(padding: const EdgeInsets.all(8), child: Text('عدد پیشنهادی برای ۳۰ روز فروش است. این پیش‌بینی ساده است و فصل یا مناسبت‌ها را نمی‌داند.', style: TextStyle(fontSize: 11, color: cSub))),
      ]),
    );
  }
}
