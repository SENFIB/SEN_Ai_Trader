import 'package:flutter/material.dart';
import 'engine.dart';

class RiskBanner extends StatelessWidget {
  const RiskBanner({super.key});
  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFB71C1C),
      child: SafeArea(
        bottom: false,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(children: [
            Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'هشدار مهم: ترید ریسک بالایی دارد و ممکن است کل سرمایه از بین برود. '
                'هرگونه سود یا زیان کاملاً بر عهده کاربر است و سودی تضمین نمی‌شود.',
                style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class HomePage extends StatefulWidget {
  final Engine e;
  const HomePage(this.e, {super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!widget.e.accepted) _showWarning();
    });
  }

  void _showWarning() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('⚠️ هشدار ریسک'),
        content: const Text(
          'معامله‌گری در بازارهای مالی ریسک بسیار بالایی دارد و ممکن است تمام سرمایه‌ی شما از بین برود.\n\n'
          'SEN Ai Trader هیچ سودی را تضمین نمی‌کند. تمام ریسک، سود و زیان ناشی از استفاده از این برنامه '
          'بر عهده‌ی خود کاربر است.\n\nپیشنهاد می‌شود ابتدا روی حساب دمو تست کنید.',
        ),
        actions: [
          FilledButton(
            onPressed: () {
              widget.e.accept();
              Navigator.pop(ctx);
            },
            child: const Text('متوجه شدم و می‌پذیرم'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    return ListenableBuilder(
      listenable: e,
      builder: (_, __) {
        final pages = [Dashboard(e), SettingsPage(e), LogPage(e)];
        return Scaffold(
          appBar: AppBar(
            title: const Text('SEN Ai Trader', style: TextStyle(fontWeight: FontWeight.bold)),
            actions: [
              IconButton(
                tooltip: 'تم تاریک/روشن',
                icon: Icon(e.dark ? Icons.light_mode : Icons.dark_mode),
                onPressed: () => e.setDark(!e.dark),
              ),
            ],
          ),
          body: pages[tab],
          floatingActionButton: tab == 0
              ? FloatingActionButton.extended(
                  backgroundColor: e.running ? Colors.red : Colors.teal,
                  foregroundColor: Colors.white,
                  onPressed: () => e.running ? e.stop() : e.start(),
                  icon: Icon(e.running ? Icons.stop : Icons.play_arrow),
                  label: Text(e.running ? 'توقف' : 'شروع'),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (i) => setState(() => tab = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.dashboard), label: 'داشبورد'),
              NavigationDestination(icon: Icon(Icons.settings), label: 'تنظیمات'),
              NavigationDestination(icon: Icon(Icons.list_alt), label: 'گزارش‌ها'),
            ],
          ),
        );
      },
    );
  }
}

class Dashboard extends StatefulWidget {
  final Engine e;
  const Dashboard(this.e, {super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int period = 0;

  Widget _tile(String t, String v, {Color? c}) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Text(t, style: const TextStyle(fontSize: 12)),
              const SizedBox(height: 6),
              Text(v, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: c)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final e = widget.e;
    final st = e.stats(period);
    final profit = (st['profit'] as num).toDouble();
    final upcoming = e.news
        .where((n) => n.impact == 'High' && n.time.isAfter(DateTime.now()))
        .take(5)
        .toList();

    return ListView(padding: const EdgeInsets.all(12), children: [
      Card(
        child: ListTile(
          leading: Icon(Icons.circle, color: e.running ? Colors.green : Colors.grey, size: 14),
          title: Text('وضعیت: ${e.status}'),
          subtitle: Text('${e.s.symbol} | ${e.s.tf} | TF بالاتر: ${higherTf(e.s.tf)}'),
        ),
      ),
      Row(children: [
        _tile('بالانس', '\$${e.balance.toStringAsFixed(2)}'),
        _tile('اکوییتی', '\$${e.equity.toStringAsFixed(2)}'),
      ]),
      const SizedBox(height: 8),
      Center(
        child: SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('روزانه')),
            ButtonSegment(value: 1, label: Text('هفتگی')),
            ButtonSegment(value: 2, label: Text('ماهانه')),
          ],
          selected: {period},
          onSelectionChanged: (s) => setState(() => period = s.first),
        ),
      ),
      Row(children: [
        _tile('سود/زیان', '\$${profit.toStringAsFixed(2)}',
            c: profit >= 0 ? Colors.green : Colors.red),
        _tile('تعداد', '${st['count']}'),
      ]),
      Row(children: [
        _tile('سودده', '${st['wins']}', c: Colors.green),
        _tile('زیان‌ده', '${st['losses']}', c: Colors.red),
        _tile('وین‌ریت', '${(st['winrate'] as num).toStringAsFixed(0)}%'),
      ]),
      const Padding(
        padding: EdgeInsets.only(top: 12, bottom: 4),
        child: Text('پوزیشن‌های باز', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      if (e.positions.isEmpty) const Card(child: ListTile(title: Text('پوزیشن بازی نیست'))),
      ...e.positions.map((p) {
        final pr = ((p['profit'] ?? 0) as num).toDouble();
        return Card(
          child: ListTile(
            title: Text('${p['symbol']}  ${p['type'].toString().contains('BUY') ? 'خرید' : 'فروش'}  ${p['volume']} لات'),
            subtitle: Text('ورود ${p['openPrice']} | SL ${p['stopLoss']} | TP ${p['takeProfit']}'),
            trailing: Text('\$${pr.toStringAsFixed(2)}',
                style: TextStyle(color: pr >= 0 ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
          ),
        );
      }),
      const Padding(
        padding: EdgeInsets.only(top: 12, bottom: 4),
        child: Text('اخبار مهم پیش‌رو (High Impact)', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      if (upcoming.isEmpty) const Card(child: ListTile(title: Text('خبر مهمی ثبت نشده'))),
      ...upcoming.map((n) => Card(
            child: ListTile(
              leading: const Icon(Icons.newspaper, color: Colors.orange),
              title: Text('${n.country} - ${n.title}'),
              subtitle: Text(n.time.toString().substring(0, 16)),
            ),
          )),
      const Padding(
        padding: EdgeInsets.only(top: 12, bottom: 4),
        child: Text('آخرین معاملات بسته‌شده', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      ...e.deals.take(15).map((d) => Card(
            child: ListTile(
              dense: true,
              title: Text(d.symbol),
              subtitle: Text(d.time.toString().substring(0, 16)),
              trailing: Text('\$${d.profit.toStringAsFixed(2)}',
                  style: TextStyle(color: d.profit >= 0 ? Colors.green : Colors.red)),
            ),
          )),
      const SizedBox(height: 80),
    ]);
  }
}

class SettingsPage extends StatefulWidget {
  final Engine e;
  const SettingsPage(this.e, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final token = TextEditingController(text: widget.e.s.token);
  late final acc = TextEditingController(text: widget.e.s.accountId);
  late final sym = TextEditingController(text: widget.e.s.symbol);
  late final risk = TextEditingController(text: widget.e.s.riskPct.toString());
  late final rr = TextEditingController(text: widget.e.s.rr.toString());
  late final maxT = TextEditingController(text: widget.e.s.maxDailyTrades.toString());
  late final maxL = TextEditingController(text: widget.e.s.maxDailyLossPct.toString());

  Widget _f(String l, TextEditingController c, {bool obscure = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: c,
          obscureText: obscure,
          decoration: InputDecoration(labelText: l, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.e.s;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const Text(
        'اتصال به حساب: در سایت metaapi.cloud حساب متاتریدر (یوزرنیم/پسورد/سرور بروکر) را اضافه کن و '
        'Token و Account ID را اینجا بزن.',
        style: TextStyle(fontSize: 12),
      ),
      const SizedBox(height: 10),
      _f('MetaApi Token', token, obscure: true),
      _f('Account ID', acc),
      DropdownButtonFormField<String>(
        value: s.region,
        decoration: const InputDecoration(labelText: 'Region', border: OutlineInputBorder()),
        items: const ['new-york', 'london', 'singapore']
            .map((r) => DropdownMenuItem(value: r, child: Text(r)))
            .toList(),
        onChanged: (v) => s.region = v!,
      ),
      const SizedBox(height: 10),
      _f('نماد (مثلاً EURUSD یا XAUUSD؛ طبق نام در بروکر)', sym),
      DropdownButtonFormField<String>(
        value: s.tf,
        decoration: const InputDecoration(labelText: 'تایم‌فریم ترید', border: OutlineInputBorder()),
        items: tfMinutes.keys.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
        onChanged: (v) => s.tf = v!,
      ),
      const SizedBox(height: 10),
      _f('ریسک هر معامله (٪ از بالانس)', risk),
      _f('ریسک به ریوارد (مثلاً 3)', rr),
      _f('حداکثر معامله در روز', maxT),
      _f('حداکثر ضرر روزانه (٪)', maxL),
      SwitchListTile(
        title: const Text('فیلتر اخبار مهم'),
        value: s.newsFilter,
        onChanged: (v) => setState(() => s.newsFilter = v),
      ),
      FilledButton.icon(
        icon: const Icon(Icons.save),
        label: const Text('ذخیره'),
        onPressed: () {
          s.token = token.text.trim();
          s.accountId = acc.text.trim();
          s.symbol = sym.text.trim();
          s.riskPct = double.tryParse(risk.text) ?? 1;
          s.rr = double.tryParse(rr.text) ?? 3;
          s.maxDailyTrades = int.tryParse(maxT.text) ?? 3;
          s.maxDailyLossPct = double.tryParse(maxL.text) ?? 3;
          widget.e.saveSettings();
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('ذخیره شد ✅')));
        },
      ),
    ]);
  }
}

class LogPage extends StatelessWidget {
  final Engine e;
  const LogPage(this.e, {super.key});
  @override
  Widget build(BuildContext context) {
    if (e.logs.isEmpty) return const Center(child: Text('هنوز گزارشی نیست'));
    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: e.logs.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(e.logs[i], style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}
