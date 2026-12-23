part of '../main.dart';

// ---------------- App lock ----------------
class LockGate extends StatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool locked = st.pin != null;
  DateTime? left;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) left = DateTime.now();
    if (s == AppLifecycleState.resumed && st.pin != null && left != null && DateTime.now().difference(left!).inSeconds > 60) {
      setState(() => locked = true);
    }
  }
  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        if (locked && st.pin != null) Positioned.fill(child: Overlay(initialEntries: [OverlayEntry(builder: (_) => PinPage(onOk: () => setState(() => locked = false)))])),
      ]);
}

class PinPage extends StatefulWidget {
  final VoidCallback onOk;
  const PinPage({super.key, required this.onOk});
  @override
  State<PinPage> createState() => _PinState();
}

class _PinState extends State<PinPage> {
  final c = TextEditingController();
  bool show = false, busy = false;
  String? bad;
  Future<void> submit() async {
    if (busy) return;
    busy = true;
    final pin = en(c.text);
    await upgradeOldPin(pin);
    final err = await verifyPin(pin);
    busy = false;
    if (!mounted) return;
    if (err == null) {
      widget.onOk();
    } else {
      setState(() {
        bad = err;
        c.clear();
      });
    }
  }
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.asset('assets/logo.png', height: 90),
                const SizedBox(height: 14),
                const Text('رمز برنامه را وارد کنید', style: TextStyle(fontSize: 18)),
                const SizedBox(height: 14),
                TextField(
                  controller: c,
                  autofocus: true,
                  obscureText: !show,
                  textAlign: TextAlign.center,
                  onSubmitted: (_) => submit(),
                  onChanged: (_) {
                    if (bad != null) setState(() => bad = null);
                  },
                  decoration: InputDecoration(border: const OutlineInputBorder(), suffixIcon: IconButton(icon: Icon(show ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => show = !show))),
                ),
                SizedBox(height: 28, child: bad != null ? Center(child: Text(bad!, style: const TextStyle(color: Colors.red))) : null),
                const SizedBox(height: 8),
                SizedBox(width: double.infinity, child: FilledButton(onPressed: submit, child: const Padding(padding: EdgeInsets.all(8), child: Text('ورود', style: TextStyle(fontSize: 18))))),
              ]),
            ),
          ),
        ),
      );
}
