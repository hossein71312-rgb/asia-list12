import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'main.dart';

/// سطل بازیافت: هر چیزی که حذف می‌شود ۳۰ روز اینجا می‌ماند.
const trashDays = 30;

class TrashItem {
  String k; // p کالا، c مشتری، e هزینه، s تأمین‌کننده، q چک
  DateTime at;
  Map<String, dynamic> d;
  TrashItem(this.k, this.at, this.d);
  Map<String, dynamic> toJson() => {'k': k, 'at': at.toIso8601String(), 'd': d};
  String get title {
    switch (k) {
      case 'p':
      case 'c':
      case 's':
        return '${d['name'] ?? ''}';
      case 'e':
        final n = '${d['note'] ?? ''}';
        return '${d['cat'] ?? 'هزینه'}${n.isEmpty ? '' : ' — $n'}';
      default:
        return '${d['party'] ?? ''}'.isEmpty ? 'چک' : '${d['party']}';
    }
  }

  String get kind => const {'p': 'کالا', 'c': 'مشتری', 'e': 'هزینه', 's': 'تأمین‌کننده', 'q': 'چک'}[k] ?? '';
  IconData get icon => const {
        'p': Icons.inventory_2_outlined,
        'c': Icons.person_outline,
        'e': Icons.payments_outlined,
        's': Icons.local_shipping_outlined,
        'q': Icons.request_quote_outlined,
      }[k] ?? Icons.delete_outline;
  String get info {
    switch (k) {
      case 'p':
        return 'موجودی ${money((d['qty'] ?? 0) as int)} | قیمت ${money((d['sell'] ?? 0) as int)}';
      case 'c':
      case 's':
        return '${d['phone'] ?? ''}';
      default:
        return money((d['amt'] ?? 0) as int);
    }
  }
}

List<TrashItem> trash = [];

/// گزارش رویدادها: چه چیزی، کی حذف / بازیابی / پاک شد (حداکثر ۵۰۰ مورد آخر).
class EventLog {
  String act; // del حذف، restore بازیابی، purge حذف دائمی، auto پاک‌سازی خودکار
  String kind, title;
  DateTime at;
  EventLog(this.act, this.kind, this.title, this.at);
  Map<String, dynamic> toJson() => {'a': act, 'k': kind, 't': title, 'at': at.toIso8601String()};
}

List<EventLog> events = [];
Future<void> saveEvents() => wData('events.json', jsonEncode(events.map((e) => e.toJson()).toList()));
Future<void> _ev(String act, TrashItem t) async {
  events.insert(0, EventLog(act, t.kind, t.title, DateTime.now()));
  if (events.length > 500) events.removeRange(500, events.length);
  await saveEvents();
}

Future<void> saveTrash() => wData('trash.json', jsonEncode(trash.map((e) => e.toJson()).toList()));

bool _photoUsed(String photo) {
  if (items.any((p) => p.photo == photo)) return true;
  return trash.any((t) => t.k == 'p' && t.d['photo'] == photo);
}

Future<void> _dropPhoto(String? photo) async {
  if (photo == null || photo.isEmpty || _photoUsed(photo)) return;
  try {
    final f = File('${docDir.path}/photos/$photo');
    if (await f.exists()) await f.delete();
  } catch (_) {}
}

Future<void> loadTrash() async {
  trash = [];
  events = [];
  try {
    final f = fData('events.json');
    if (await f.exists()) {
      final a = jsonDecode(await f.readAsString());
      if (a is List) {
        for (final e in a) {
          try {
            final m = Map<String, dynamic>.from(e);
            events.add(EventLog('${m['a']}', '${m['k']}', '${m['t']}', DateTime.parse(m['at'])));
          } catch (_) {}
        }
      }
    }
  } catch (_) {}
  try {
    final f = fData('trash.json');
    if (await f.exists()) {
      final a = jsonDecode(await f.readAsString());
      if (a is List) {
        for (final e in a) {
          try {
            final m = Map<String, dynamic>.from(e);
            trash.add(TrashItem('${m['k']}', DateTime.parse(m['at']), Map<String, dynamic>.from(m['d'])));
          } catch (_) {}
        }
      }
    }
  } catch (_) {}
  final old = trash.where((t) => DateTime.now().difference(t.at).inDays >= trashDays).toList();
  if (old.isNotEmpty) {
    trash.removeWhere((t) => old.contains(t));
    for (final t in old) {
      if (t.k == 'p') await _dropPhoto(t.d['photo'] as String?);
      await _ev('auto', t);
    }
    await saveTrash();
  }
}

/// قبل از حذف واقعی صدا بزنید.
Future<void> trashAdd(String k, Map<String, dynamic> d) async {
  final t = TrashItem(k, DateTime.now(), Map<String, dynamic>.from(jsonDecode(jsonEncode(d))));
  trash.insert(0, t);
  await saveTrash();
  await _ev('del', t);
}

String _when(DateTime t) => '${shamsi(t)}  ${fa('${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}')}';

class TrashPage extends StatefulWidget {
  const TrashPage({super.key});
  @override
  State<TrashPage> createState() => _TrashState();
}

class _TrashState extends State<TrashPage> {
  String filter = '';

  Future<void> restore(TrashItem t) async {
    try {
      switch (t.k) {
        case 'p':
          final p = Product.fromJson(t.d);
          if (items.any((x) => x.id == p.id)) break;
          p.updated = DateTime.now();
          items.add(p);
          await saveDb();
          break;
        case 'c':
          final cu = Customer.fromJson(t.d);
          if (customers.any((x) => x.id == cu.id)) break;
          customers.add(cu);
          await saveCust();
          break;
        case 'e':
          final ex = Expense.fromJson(t.d);
          if (expenses.any((x) => x.id == ex.id)) break;
          expenses.add(ex);
          await saveExp();
          break;
        case 's':
          final su = Supplier.fromJson(t.d);
          if (suppliers.any((x) => x.id == su.id)) break;
          suppliers.add(su);
          await saveSup();
          break;
        case 'q':
          final ch = Cheque.fromJson(t.d);
          if (cheques.any((x) => x.id == ch.id)) break;
          cheques.add(ch);
          await saveChq();
          break;
      }
      trash.remove(t);
      await saveTrash();
      await _ev('restore', t);
      if (mounted) {
        snack(context, 'بازیابی شد: ${t.title}');
        setState(() {});
      }
    } catch (e, s) {
      logErr(e, s);
      if (mounted) snack(context, 'بازیابی انجام نشد');
    }
  }

  Future<void> purge(TrashItem t) async {
    if (!await confirmDlg(context, 'برای همیشه پاک شود؟ دیگر قابل بازیابی نیست.', 'پاک شود')) return;
    trash.remove(t);
    if (t.k == 'p') await _dropPhoto(t.d['photo'] as String?);
    await saveTrash();
    await _ev('purge', t);
    if (mounted) setState(() {});
  }

  Future<void> emptyAll() async {
    if (trash.isEmpty) return;
    if (!await confirmDlg(context, 'همه‌ی موارد حذف‌شده برای همیشه پاک شوند؟', 'پاک شود')) return;
    final ps = trash.where((t) => t.k == 'p').map((t) => t.d['photo'] as String?).toList();
    final all = List<TrashItem>.from(trash);
    trash.clear();
    for (final x in ps) {
      await _dropPhoto(x);
    }
    await saveTrash();
    for (final t in all) {
      await _ev('purge', t);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final l = trash.where((t) => filter.isEmpty || t.k == filter).toList();
    const tabs = {'': 'همه', 'p': 'کالا', 'c': 'مشتری', 'e': 'هزینه', 's': 'تأمین‌کننده', 'q': 'چک'};
    return Scaffold(
      appBar: AppBar(title: const Text('حذف‌شده‌ها'), actions: [
        IconButton(tooltip: 'گزارش رویدادها', icon: const Icon(Icons.history), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsPage()))),
        IconButton(tooltip: 'خالی کردن', icon: const Icon(Icons.delete_forever_outlined), onPressed: emptyAll),
      ]),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(8), children: [
            for (final e in tabs.entries)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: ChoiceChip(label: Text(e.value), selected: filter == e.key, onSelected: (_) => setState(() => filter = e.key)),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Text('موارد حذف‌شده ${fa('$trashDays')} روز اینجا می‌مانند و بعد خودکار پاک می‌شوند.', style: const TextStyle(fontSize: 12)),
        ),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('چیزی حذف نشده'))
              : ListView(padding: const EdgeInsets.all(8), children: [
                  for (final t in l)
                    Card(
                      child: ListTile(
                        leading: _lead(t),
                        title: Text(t.title),
                        subtitle: Text('${t.kind}${t.info.isEmpty ? '' : ' | ${t.info}'}\nحذف: ${_when(t.at)}  (${fa('${(trashDays - DateTime.now().difference(t.at).inDays).clamp(0, trashDays)}')} روز تا پاک‌سازی)'),
                        isThreeLine: true,
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(tooltip: 'بازیابی', icon: Icon(Icons.restore, color: Colors.green.shade700), onPressed: () => restore(t)),
                          IconButton(tooltip: 'حذف دائمی', icon: const Icon(Icons.close, color: Colors.red), onPressed: () => purge(t)),
                        ]),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }

  Widget _lead(TrashItem t) {
    if (t.k == 'p') {
      final ph = t.d['photo'];
      if (ph is String && ph.isNotEmpty) {
        final f = File('${docDir.path}/photos/$ph');
        if (f.existsSync()) return CircleAvatar(backgroundImage: FileImage(f));
      }
    }
    return CircleAvatar(child: Icon(t.icon));
  }
}

class EventsPage extends StatelessWidget {
  const EventsPage({super.key});
  @override
  Widget build(BuildContext context) {
    const acts = {
      'del': ['حذف شد', Icons.delete_outline, Colors.red],
      'restore': ['بازیابی شد', Icons.restore, Colors.green],
      'purge': ['برای همیشه پاک شد', Icons.delete_forever_outlined, Colors.grey],
      'auto': ['پاک‌سازی خودکار (۳۰ روز)', Icons.auto_delete_outlined, Colors.grey],
    };
    return Scaffold(
      appBar: AppBar(title: const Text('گزارش رویدادها')),
      body: events.isEmpty
          ? const Center(child: Text('هنوز رویدادی ثبت نشده'))
          : ListView(padding: const EdgeInsets.all(8), children: [
              for (final e in events)
                Card(
                  child: ListTile(
                    leading: Icon((acts[e.act]?[1] ?? Icons.info_outline) as IconData, color: acts[e.act]?[2] as Color?),
                    title: Text('${e.kind}: ${e.title}'),
                    subtitle: Text('${acts[e.act]?[0] ?? e.act}\n${_when(e.at)}'),
                    isThreeLine: true,
                  ),
                ),
            ]),
    );
  }
}
