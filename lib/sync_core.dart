// Pure Dart (no Flutter). Merge engine for syncing the phone and Windows apps.
// Stock is merged as per-device change counters (never as absolute numbers),
// so sales made on both devices add up correctly.
import 'secure.dart';
import 'dart:convert';

const syncCols = <String, String>{'p': 'products', 'c': 'customers', 'e': 'expenses', 's': 'suppliers', 'q': 'cheques'};

int _int(dynamic v) => v is num ? v.toInt() : (int.tryParse('$v') ?? 0);

String syncHash(String s) {
  var a = 0x811c9dc5, b = 5381;
  for (final c in s.codeUnits) {
    a = ((a ^ c) * 0x01000193) & 0xFFFFFFFF;
    b = ((b * 33) ^ c) & 0xFFFFFFFF;
  }
  return '${a.toRadixString(16)}-${b.toRadixString(16)}-${s.length}';
}

Map<String, dynamic> _map(dynamic x) => Map<String, dynamic>.from(x as Map);
List<Map<String, dynamic>> _list(dynamic x) => x is List ? x.map((e) => _map(e)).toList() : <Map<String, dynamic>>[];

class Contrib {
  int seq;
  Map<String, int> q;
  Contrib(this.seq, this.q);
  Map<String, dynamic> toJson() => {'seq': seq, 'q': q};
  factory Contrib.fromJson(dynamic j) {
    final m = _map(j);
    final q = <String, int>{};
    if (m['q'] is Map) {
      (m['q'] as Map).forEach((k, v) => q['$k'] = _int(v));
    }
    return Contrib(_int(m['seq']), q);
  }
}

class SyncState {
  String self, name, code, lastIp, last;
  final Map<String, Contrib> contrib;
  final Map<String, int> seen;
  final Map<String, String> fp, mt, tomb;
  SyncState({required this.self, required this.name, required this.code, this.lastIp = '', this.last = '', Map<String, Contrib>? contrib, Map<String, int>? seen, Map<String, String>? fp, Map<String, String>? mt, Map<String, String>? tomb})
      : contrib = contrib ?? {},
        seen = seen ?? {},
        fp = fp ?? {},
        mt = mt ?? {},
        tomb = tomb ?? {};

  factory SyncState.create(String name, int salt) {
    final t = DateTime.now().microsecondsSinceEpoch;
    return SyncState(self: 'd${t.toRadixString(36)}${(salt % 1296).toRadixString(36)}', name: name, code: randomCode());
  }

  Map<String, dynamic> toJson() => {
        'self': self,
        'name': name,
        'code': code,
        'lastIp': lastIp,
        'last': last,
        'contrib': contrib.map((k, v) => MapEntry(k, v.toJson())),
        'seen': seen,
        'fp': fp,
        'mt': mt,
        'tomb': tomb,
      };

  factory SyncState.fromJson(dynamic j) {
    final m = _map(j);
    final s = SyncState(self: '${m['self']}', name: '${m['name'] ?? ''}', code: '${m['code'] ?? ''}'.length < 16 ? randomCode() : '${m['code']}', lastIp: '${m['lastIp'] ?? ''}', last: '${m['last'] ?? ''}');
    if (m['contrib'] is Map) (m['contrib'] as Map).forEach((k, v) => s.contrib['$k'] = Contrib.fromJson(v));
    if (m['seen'] is Map) (m['seen'] as Map).forEach((k, v) => s.seen['$k'] = _int(v));
    for (final e in {'fp': s.fp, 'mt': s.mt, 'tomb': s.tomb}.entries) {
      if (m[e.key] is Map) (m[e.key] as Map).forEach((k, v) => e.value['$k'] = '$v');
    }
    return s;
  }
}

class SyncData {
  List<Map<String, dynamic>> products, customers, expenses, suppliers, cheques, invoices;
  SyncData({List<Map<String, dynamic>>? products, List<Map<String, dynamic>>? customers, List<Map<String, dynamic>>? expenses, List<Map<String, dynamic>>? suppliers, List<Map<String, dynamic>>? cheques, List<Map<String, dynamic>>? invoices})
      : products = products ?? [],
        customers = customers ?? [],
        expenses = expenses ?? [],
        suppliers = suppliers ?? [],
        cheques = cheques ?? [],
        invoices = invoices ?? [];

  List<Map<String, dynamic>> col(String code) {
    switch (code) {
      case 'p':
        return products;
      case 'c':
        return customers;
      case 'e':
        return expenses;
      case 's':
        return suppliers;
      default:
        return cheques;
    }
  }

  void setCol(String code, List<Map<String, dynamic>> v) {
    switch (code) {
      case 'p':
        products = v;
        break;
      case 'c':
        customers = v;
        break;
      case 'e':
        expenses = v;
        break;
      case 's':
        suppliers = v;
        break;
      default:
        cheques = v;
    }
  }
}

class MergeStats {
  int newProducts = 0, updatedProducts = 0, removed = 0, newInvoices = 0, renumbered = 0, conflicts = 0, otherNew = 0;
  String get summary => 'کالای جدید: $newProducts | کالای ویرایش‌شده: $updatedProducts | حذف‌شده: $removed | فاکتور جدید: $newInvoices | سایر موارد جدید: $otherNew${renumbered > 0 ? ' | فاکتور با شماره‌ی عوض‌شده: $renumbered' : ''}${conflicts > 0 ? ' | تداخل: $conflicts' : ''}';
}

String _fp(String code, Map<String, dynamic> j) {
  final c = Map<String, dynamic>.from(j);
  if (code == 'p') {
    c.remove('qty');
    c.remove('hist');
    c.remove('updated');
  } else if (code == 's') {
    c.remove('led');
  }
  return syncHash(jsonEncode(c));
}

/// Records local changes (stock deltas, edited and deleted records).
/// Must be called with the current local data whenever it may have changed.
bool syncNote(SyncState s, SyncData d, String now, {bool stamp = true}) {
  var changed = false;
  final own = s.contrib.putIfAbsent(s.self, () => Contrib(0, {}));
  var deltaChanged = false;
  for (final p in d.products) {
    final id = '${p['id']}';
    final q = _int(p['qty']);
    final old = s.seen[id] ?? 0;
    if (q != old) {
      own.q[id] = (own.q[id] ?? 0) + (q - old);
      deltaChanged = true;
    }
    if (s.seen[id] != q) {
      s.seen[id] = q;
      changed = true;
    }
  }
  if (deltaChanged) {
    own.seq++;
    changed = true;
  }
  final present = <String>{};
  for (final code in syncCols.keys) {
    for (final j in d.col(code)) {
      final key = '$code:${j['id']}';
      present.add(key);
      final f = _fp(code, j);
      if (s.fp[key] != f) {
        s.fp[key] = f;
        s.mt[key] = stamp ? now : '';
        changed = true;
      }
      final t = s.tomb[key];
      if (t != null && (s.mt[key] ?? '').compareTo(t) > 0) {
        s.tomb.remove(key);
        changed = true;
      }
    }
  }
  for (final k in s.fp.keys.toList()) {
    if (!present.contains(k)) {
      s.fp.remove(k);
      s.tomb[k] = now;
      changed = true;
    }
  }
  return changed;
}

Map<String, dynamic> syncPackage(SyncState s, SyncData d, String now) => {
      'v': 1,
      'self': s.self,
      'name': s.name,
      'time': now,
      'contrib': s.contrib.map((k, v) => MapEntry(k, v.toJson())),
      'tomb': s.tomb,
      'mt': s.mt,
      for (final e in syncCols.entries) e.value: d.col(e.key),
      'invoices': d.invoices,
    };

List<Map<String, dynamic>> _unionBy(List<dynamic> a, List<dynamic> b, String sortKey) {
  final seen = <String>{};
  final out = <Map<String, dynamic>>[];
  for (final x in [...a, ...b]) {
    final m = _map(x);
    if (seen.add(jsonEncode(m))) out.add(m);
  }
  if (out.every((e) => e[sortKey] != null)) {
    out.sort((x, y) => '${x[sortKey]}'.compareTo('${y[sortKey]}'));
  }
  return out;
}

int _score(Map<String, dynamic> v) => (v['pays'] is List ? (v['pays'] as List).length : 0) + (v['rets'] is List ? (v['rets'] as List).length : 0) + (v['void'] == true ? 1 : 0);

/// Merges a remote package into the local state and returns the merged data.
/// Mutates [s] (device counters, modification times and tombstones).
SyncData syncMerge(SyncState s, SyncData local, Map<String, dynamic> pkg, MergeStats st) {
  // 1) stock counters: for every device keep the newest version of its own counters
  if (pkg['contrib'] is Map) {
    (pkg['contrib'] as Map).forEach((k, v) {
      final r = Contrib.fromJson(v);
      final mine = s.contrib['$k'];
      if (mine == null || r.seq > mine.seq) s.contrib['$k'] = r;
    });
  }
  // 2) deletions
  if (pkg['tomb'] is Map) {
    (pkg['tomb'] as Map).forEach((k, v) {
      final cur = s.tomb['$k'];
      if (cur == null || '$v'.compareTo(cur) > 0) s.tomb['$k'] = '$v';
    });
  }
  final rmt = <String, String>{};
  if (pkg['mt'] is Map) (pkg['mt'] as Map).forEach((k, v) => rmt['$k'] = '$v');

  final out = SyncData();
  for (final e in syncCols.entries) {
    final code = e.key;
    final lm = {for (final j in local.col(code)) '${j['id']}': j};
    final rm = {for (final j in _list(pkg[e.value])) '${j['id']}': j};
    final ids = <String>{...lm.keys, ...rm.keys};
    final res = <Map<String, dynamic>>[];
    for (final id in ids) {
      final key = '$code:$id';
      final l = lm[id], r = rm[id];
      final lt = s.mt[key] ?? '', rt = rmt[key] ?? '';
      Map<String, dynamic> win;
      String wt;
      if (l == null) {
        win = Map<String, dynamic>.from(r!);
        wt = rt;
      } else if (r == null) {
        win = Map<String, dynamic>.from(l);
        wt = lt;
      } else {
        final c = rt.compareTo(lt);
        final takeR = c > 0 || (c == 0 && jsonEncode(r).compareTo(jsonEncode(l)) > 0);
        win = Map<String, dynamic>.from(takeR ? r : l);
        wt = takeR ? rt : lt;
        if (takeR && code == 'p' && jsonEncode(_stripQty(r)) != jsonEncode(_stripQty(l))) st.updatedProducts++;
        if (code == 'p') {
          win['hist'] = _unionBy(_list(l['hist']), _list(r['hist']), 'd');
        } else if (code == 's') {
          win['led'] = _unionBy(_list(l['led']), _list(r['led']), 'd');
        } else if (code == 'q') {
          win['done'] = (l['done'] == true) || (r['done'] == true);
        }
      }
      final t = s.tomb[key];
      if (t != null && t.compareTo(wt) >= 0) {
        if (l != null) st.removed++;
        continue;
      }
      if (t != null) s.tomb.remove(key);
      final m = lt.compareTo(rt) >= 0 ? lt : rt;
      s.mt[key] = m;
      if (l == null) {
        if (code == 'p') {
          st.newProducts++;
        } else {
          st.otherNew++;
        }
      }
      res.add(win);
    }
    if (code == 'p') {
      for (final p in res) {
        final id = '${p['id']}';
        var q = 0;
        for (final c in s.contrib.values) {
          q += c.q[id] ?? 0;
        }
        p['qty'] = q;
      }
    }
    out.setCol(code, res);
  }

  // invoices: identified by their exact creation time
  final byDate = <String, Map<String, dynamic>>{};
  for (final v in local.invoices) {
    byDate['${v['date']}'] = Map<String, dynamic>.from(v);
  }
  for (final r in _list(pkg['invoices'])) {
    final d = '${r['date']}';
    final l = byDate[d];
    if (l == null) {
      byDate[d] = r;
      st.newInvoices++;
    } else {
      final sl = _score(l), sr = _score(r);
      Map<String, dynamic> win;
      if (sr != sl) {
        win = Map<String, dynamic>.from(sr > sl ? r : l);
      } else {
        final a = Map<String, dynamic>.from(l)..remove('no');
        final b = Map<String, dynamic>.from(r)..remove('no');
        final ja = jsonEncode(a), jb = jsonEncode(b);
        if (ja != jb) st.conflicts++;
        win = Map<String, dynamic>.from(jb.compareTo(ja) > 0 ? r : l);
      }
      win['no'] = _int(l['no']) > _int(r['no']) ? _int(l['no']) : _int(r['no']);
      byDate[d] = win;
    }
  }
  final all = byDate.values.toList()..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
  var maxNo = 0;
  for (final v in all) {
    if (_int(v['no']) > maxNo) maxNo = _int(v['no']);
  }
  final used = <int>{};
  for (final v in all) {
    final n = _int(v['no']);
    if (!used.add(n)) {
      maxNo++;
      v['no'] = maxNo;
      used.add(maxNo);
      st.renumbered++;
    }
  }
  out.invoices = all;
  return out;
}

Map<String, dynamic> _stripQty(Map<String, dynamic> p) => Map<String, dynamic>.from(p)
  ..remove('qty')
  ..remove('hist')
  ..remove('updated');

/// After a merge has been applied, make the bookkeeping match the merged data
/// so that merging is not mistaken for a local edit.
void syncRebase(SyncState s, SyncData d) {
  // «seen» را پاک نمی‌کنیم: اگر کالایی حذف و بعد بازیابی شود، موجودی‌اش دوباره جمع نشود
  for (final p in d.products) {
    s.seen['${p['id']}'] = _int(p['qty']);
  }
  s.fp.clear();
  for (final code in syncCols.keys) {
    for (final j in d.col(code)) {
      final key = '$code:${j['id']}';
      s.fp[key] = _fp(code, j);
      s.mt.putIfAbsent(key, () => '');
    }
  }
}

class SyncEngine {
  SyncState s;
  final SyncData Function() read;
  final Future<void> Function(SyncData d) write;
  final Future<void> Function(SyncState s) save;
  Future<void> _lock = Future<void>.value();
  SyncEngine(this.s, this.read, this.write, this.save);

  String _now() => DateTime.now().toUtc().toIso8601String();

  Future<void> note() async {
    if (syncNote(s, read(), _now())) await save(s);
  }

  Future<T> _locked<T>(Future<T> Function() f) {
    final c = _lock.then((_) => f());
    _lock = c.then((_) {}, onError: (_) {});
    return c;
  }

  Future<Map<String, dynamic>> package() => _locked(() async {
        await note();
        return syncPackage(s, read(), _now());
      });

  Future<MergeStats> mergeIn(Map<String, dynamic> pkg) => _locked(() async {
        if (pkg['v'] != 1 || pkg['contrib'] == null) throw Exception('این فایل، بسته‌ی همگام‌سازی این برنامه نیست');
        if ('${pkg['self']}' == s.self) throw Exception('این بسته از همین دستگاه ساخته شده است');
        await note();
        final st = MergeStats();
        final merged = syncMerge(s, read(), pkg, st);
        syncRebase(s, merged);
        s.last = _now();
        await write(merged);
        await save(s);
        return st;
      });
}
