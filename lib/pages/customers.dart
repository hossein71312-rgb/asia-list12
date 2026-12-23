part of '../main.dart';

// ---------------- Customers ----------------
Future<bool> custDialog(BuildContext context, [Customer? c]) async {
  final n = TextEditingController(text: c?.name ?? '');
  final ph = TextEditingController(text: c?.phone ?? '');
  final nt = TextEditingController(text: c?.note ?? '');
  final r = await showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(c == null ? 'مشتری جدید' : 'ویرایش مشتری'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: n, decoration: const InputDecoration(labelText: 'نام')),
        TextField(controller: ph, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'تلفن')),
        TextField(controller: nt, decoration: const InputDecoration(labelText: 'یادداشت')),
      ]),
      actions: [
        if (c != null) TextButton(onPressed: () => Navigator.pop(context, 'del'), child: const Text('حذف', style: TextStyle(color: Colors.red))),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(context, 'ok'), child: const Text('ذخیره')),
      ],
    ),
  );
  if (r == 'del' && c != null) {
    if (debtOf(c) > 0) {
      if (context.mounted) snack(context, 'این مشتری بدهی دارد؛ اول بدهی را تسویه کنید');
      return false;
    }
    await trashAdd('c', c.toJson());
    customers.remove(c);
    await saveCust();
    return true;
  }
  if (r == 'ok' && n.text.trim().isNotEmpty) {
    final name = n.text.trim();
    if (c == null) {
      customers.add(Customer(id: '${DateTime.now().millisecondsSinceEpoch}', name: name, phone: en(ph.text).trim(), note: nt.text.trim()));
    } else {
      final old = c.name.trim();
      c.name = name;
      c.phone = en(ph.text).trim();
      c.note = nt.text.trim();
      if (old != name) {
        final dupOld = customers.any((x) => x != c && hn(x.name) == hn(old));
        for (final v in invoices) {
          if (v.cid == c.id || (v.cid.isEmpty && !dupOld && hn(v.customer) == hn(old))) {
            v.customer = name;
            v.cid = c.id;
          }
        }
        await saveInv();
      }
    }
    await saveCust();
    return true;
  }
  return false;
}

class CustomersPage extends StatefulWidget {
  final bool pick;
  const CustomersPage({super.key, this.pick = false});
  @override
  State<CustomersPage> createState() => _CustState();
}

class _CustState extends State<CustomersPage> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final k = norm(q);
    final l = customers.where((c) => k.isEmpty || norm(c.name).contains(k) || c.phone.contains(k)).toList()..sort((a, b) => a.name.compareTo(b.name));
    return Scaffold(
      appBar: AppBar(title: Text(widget.pick ? 'انتخاب مشتری' : 'مشتریان')),
      floatingActionButton: FloatingActionButton(onPressed: () async { if (await custDialog(context)) setState(() {}); }, child: const Icon(Icons.person_add)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: TextField(decoration: InputDecoration(hintText: 'جست‌وجوی نام یا تلفن', prefixIcon: const Icon(Icons.search), filled: true, fillColor: cFill, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), onChanged: (v) => setState(() => q = v)),
        ),
        Expanded(
          child: l.isEmpty
              ? const Center(child: Text('مشتری‌ای ثبت نشده'))
              : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                  for (final c in l)
                    Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text(c.name.isEmpty ? '?' : c.name[0])),
                        title: Text(c.name),
                        subtitle: Text('${c.phone.isEmpty ? '' : '${fa(c.phone)} • '}خرید: ${money(boughtOf(c))}'),
                        trailing: debtOf(c) > 0 ? Text(money(debtOf(c)), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold)) : null,
                        onTap: () async {
                          if (widget.pick) {
                            Navigator.pop(context, c);
                          } else {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => CustomerPage(c)));
                            setState(() {});
                          }
                        },
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}

class CustomerPage extends StatefulWidget {
  final Customer c;
  const CustomerPage(this.c, {super.key});
  @override
  State<CustomerPage> createState() => _CustDetailState();
}

class _CustDetailState extends State<CustomerPage> {
  Future<void> receive() async {
    final c = widget.c;
    final t = TextEditingController(text: fa('${debtOf(c)}'));
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('دریافتی از ${c.name}'),
        content: TextField(controller: t, keyboardType: TextInputType.number, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ثبت')),
        ],
      ),
    );
    if (ok != true) return;
    var left = pInt(t.text);
    final l = invOf(c).where((v) => v.debt > 0).toList()..sort((a, b) => a.date.compareTo(b.date));
    for (final v in l) {
      if (left <= 0) break;
      final a = left > v.debt ? v.debt : left;
      v.paid += a;
      v.pays.add({'d': DateTime.now().toIso8601String(), 'a': a});
      left -= a;
    }
    await saveInv();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final l = invOf(c)..sort((a, b) => b.date.compareTo(a.date));
    final debt = debtOf(c);
    return Scaffold(
      appBar: AppBar(title: Text(c.name), actions: [
        if (debt > 0) IconButton(tooltip: 'ارسال یادآوری بدهی', icon: const Icon(Icons.send_outlined), onPressed: () => remindDebt(l.firstWhere((v) => v.debt > 0))),
        IconButton(
          icon: const Icon(Icons.edit),
          onPressed: () async {
            if (await custDialog(context, c)) {
              if (!mounted) return;
              if (!customers.contains(c)) {
                Navigator.pop(context);
              } else {
                setState(() {});
              }
            }
          },
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (c.phone.isNotEmpty) Text('تلفن: ${fa(c.phone)}'),
              if (c.note.isNotEmpty) Text('یادداشت: ${c.note}'),
              const SizedBox(height: 6),
              Text('جمع خرید: ${money(boughtOf(c))} تومان', style: const TextStyle(fontSize: 16)),
              Text('مانده‌ی بدهی: ${money(debt)} تومان', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: debt > 0 ? Colors.red : Colors.green)),
            ]),
          ),
        ),
        if (debt > 0) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: FilledButton.icon(onPressed: receive, icon: const Icon(Icons.payments), label: const Text('ثبت دریافتی از مشتری'))),
        const Padding(padding: EdgeInsets.fromLTRB(8, 12, 8, 4), child: Text('فاکتورها', style: TextStyle(fontWeight: FontWeight.bold))),
        if (l.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('هنوز فاکتوری ندارد')),
        for (final v in l)
          Card(
            child: ListTile(
              title: Text('فاکتور ${fa('${v.no}')} — ${shamsi(v.date)}${v.voided ? ' (باطل)' : ''}'),
              subtitle: v.debt > 0 ? Text('مانده ${money(v.debt)}', style: TextStyle(color: Colors.orange.shade800)) : null,
              trailing: Text('${money(v.total)} تومان', style: TextStyle(fontWeight: FontWeight.bold, decoration: v.voided ? TextDecoration.lineThrough : null)),
              onTap: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoicePage(v)));
                if (mounted) setState(() {});
              },
            ),
          ),
      ]),
    );
  }
}
