// ذخیره‌ی چند فایل به‌صورت «یا همه یا هیچ» (بدون Flutter).
import 'dart:convert';
import 'dart:io';

/// اول همه‌ی فایل‌ها با پسوند .new نوشته می‌شوند، بعد فهرست کار (commit.json) ثبت می‌شود.
/// اگر برنامه بعد از ثبت فهرست بسته شود، بار بعد کار تمام می‌شود؛ اگر قبلش بسته شود، هیچ چیزی عوض نشده.
Future<void> commitFiles(String dir, Map<String, List<int>> write, [List<String> delete = const []]) async {
  for (final e in write.entries) {
    await File('$dir/${e.key}.new').writeAsBytes(e.value, flush: true);
  }
  final t = File('$dir/commit.tmp');
  await t.writeAsString(jsonEncode({'write': write.keys.toList(), 'delete': delete}), flush: true);
  await t.rename('$dir/commit.json');
  await recoverCommit(dir);
}

Future<void> recoverCommit(String dir) async {
  final j = File('$dir/commit.json');
  if (!await j.exists()) return;
  final m = jsonDecode(await j.readAsString()) as Map;
  for (final n in List<String>.from(m['write'] as List)) {
    final src = File('$dir/$n.new');
    if (!await src.exists()) continue; // قبلاً جابه‌جا شده
    final dst = File('$dir/$n');
    if (await dst.exists()) await dst.copy('$dir/$n.bak');
    await src.rename(dst.path);
  }
  for (final n in List<String>.from(m['delete'] as List)) {
    for (final x in [n, '$n.bak', '$n.tmp']) {
      final f = File('$dir/$x');
      if (await f.exists()) await f.delete();
    }
  }
  await j.delete();
}
