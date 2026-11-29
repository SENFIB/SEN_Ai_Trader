import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const tfMinutes = {
  '1m': 1, '2m': 2, '3m': 3, '5m': 5, '10m': 10, '15m': 15,
  '20m': 20, '30m': 30, '1h': 60, '2h': 120, '4h': 240, '1d': 1440,
};

String higherTf(String tf) {
  final target = (tfMinutes[tf] ?? 15) * 8;
  for (final e in tfMinutes.entries) {
    if (e.value >= target) return e.key;
  }
  return '1d';
}

class Candle {
  final DateTime t;
  final double o, h, l, c;
  Candle(this.t, this.o, this.h, this.l, this.c);
}

class Deal {
  final DateTime time;
  final double profit;
  final String symbol;
  Deal(this.time, this.profit, this.symbol);
}

class NewsEvent {
  final String title, country, impact;
  final DateTime time;
  NewsEvent(this.title, this.country, this.impact, this.time);
}

class Settings {
  String token = '', accountId = '', region = 'new-york';
  String symbol = 'EURUSD', tf = '15m';
  double riskPct = 1.0, rr = 3.0, maxDailyLossPct = 3.0;
  int maxDailyTrades = 3;
  bool newsFilter = true;

  Map<String, dynamic> toJson() => {
        'token': token, 'accountId': accountId, 'region': region,
        'symbol': symbol, 'tf': tf, 'riskPct': riskPct, 'rr': rr,
        'maxDailyLossPct': maxDailyLossPct, 'maxDailyTrades': maxDailyTrades,
        'newsFilter': newsFilter,
      };

  void load(Map<String, dynamic> j) {
    token = j['token'] ?? token;
    accountId = j['accountId'] ?? accountId;
    region = j['region'] ?? region;
    symbol = j['symbol'] ?? symbol;
    tf = j['tf'] ?? tf;
    riskPct = (j['riskPct'] ?? riskPct).toDouble();
    rr = (j['rr'] ?? rr).toDouble();
    maxDailyLossPct = (j['maxDailyLossPct'] ?? maxDailyLossPct).toDouble();
    maxDailyTrades = j['maxDailyTrades'] ?? maxDailyTrades;
    newsFilter = j['newsFilter'] ?? newsFilter;
  }
}

// ---------------- اندیکاتورها ----------------
List<double> ema(List<double> v, int n) {
  final k = 2 / (n + 1);
  final out = <double>[];
  double e = v.first;
  for (final x in v) {
    e = out.isEmpty ? x : x * k + e * (1 - k);
    out.add(e);
  }
  return out;
}

double rsi(List<double> c, [int n = 14]) {
  double g = 0, l = 0;
  for (var i = c.length - n; i < c.length; i++) {
    final d = c[i] - c[i - 1];
    if (d > 0) {
      g += d;
    } else {
      l -= d;
    }
  }
  if (l == 0) return 100;
  return 100 - 100 / (1 + g / l);
}

double atr(List<Candle> k, [int n = 14]) {
  double s = 0;
  for (var i = k.length - n; i < k.length; i++) {
    final tr = max(k[i].h - k[i].l,
        max((k[i].h - k[i - 1].c).abs(), (k[i].l - k[i - 1].c).abs()));
    s += tr;
  }
  return s / n;
}

class Signal {
  final bool buy;
  final double dist;
  final String reason;
  Signal(this.buy, this.dist, this.reason);
}

/// تحلیل چندتایم‌فریمی: روند تایم‌فریم بالاتر + پولبک به EMA20 + RSI + ATR
Signal? analyze(List<Candle> l0, List<Candle> h0) {
  if (l0.length < 62 || h0.length < 212) return null;
  final l = l0.sublist(0, l0.length - 1); // کندل در حال تشکیل حذف می‌شود
  final h = h0.sublist(0, h0.length - 1);
  final hc = h.map((e) => e.c).toList();
  final h50 = ema(hc, 50).last, h200 = ema(hc, 200).last;
  final up = h50 > h200 && hc.last > h50;
  final dn = h50 < h200 && hc.last < h50;
  if (!up && !dn) return null;

  final lc = l.map((e) => e.c).toList();
  final e20 = ema(lc, 20), e50 = ema(lc, 50);
  final a = atr(l), r = rsi(lc);
  final c = l.last, p = l[l.length - 2];
  final n = e20.length;

  if (up && e20[n - 1] > e50[n - 1] && p.l <= e20[n - 2] &&
      c.c > e20[n - 1] && c.c > c.o && r > 40 && r < 65) {
    return Signal(true, a * 1.5, 'روند صعودی TF بالا + پولبک EMA20 + RSI=${r.toStringAsFixed(0)}');
  }
  if (dn && e20[n - 1] < e50[n - 1] && p.h >= e20[n - 2] &&
      c.c < e20[n - 1] && c.c < c.o && r > 35 && r < 60) {
    return Signal(false, a * 1.5, 'روند نزولی TF بالا + پولبک EMA20 + RSI=${r.toStringAsFixed(0)}');
  }
  return null;
}

// ---------------- MetaApi ----------------
class MetaApi {
  final Settings s;
  MetaApi(this.s);

  String get _client => 'https://mt-client-api-v1.${s.region}.agiliumtrade.ai';
  String get _market => 'https://mt-market-data-client-api-v1.${s.region}.agiliumtrade.ai';
  String get _base => '/users/current/accounts/${s.accountId}';
  Map<String, String> get _h => {'auth-token': s.token, 'Content-Type': 'application/json'};

  Future<dynamic> _get(String url) async {
    final r = await http.get(Uri.parse(url), headers: _h).timeout(const Duration(seconds: 25));
    if (r.statusCode >= 300) throw Exception('${r.statusCode}: ${r.body}');
    return jsonDecode(r.body);
  }

  Future<dynamic> _post(String url, Map body) async {
    final r = await http
        .post(Uri.parse(url), headers: _h, body: jsonEncode(body))
        .timeout(const Duration(seconds: 25));
    if (r.statusCode >= 300) throw Exception('${r.statusCode}: ${r.body}');
    return r.body.isEmpty ? {} : jsonDecode(r.body);
  }

  Future<Map<String, dynamic>> accountInfo() async =>
      Map<String, dynamic>.from(await _get('$_client$_base/account-information'));

  Future<List<Map<String, dynamic>>> positions() async =>
      List<Map<String, dynamic>>.from(await _get('$_client$_base/positions'));

  Future<Map<String, dynamic>> spec(String sym) async =>
      Map<String, dynamic>.from(await _get('$_client$_base/symbols/$sym/specification'));

  Future<Map<String, dynamic>> price(String sym) async =>
      Map<String, dynamic>.from(await _get('$_client$_base/symbols/$sym/current-price'));

  Future<List<Candle>> candles(String sym, String tf, {int limit = 300}) async {
    final st = Uri.encodeComponent(DateTime.now().toUtc().toIso8601String());
    final d = await _get(
        '$_market$_base/historical-market-data/symbols/$sym/timeframes/$tf/candles?startTime=$st&limit=$limit');
    final list = (d as List)
        .map((e) => Candle(DateTime.parse(e['time']), (e['open'] as num).toDouble(),
            (e['high'] as num).toDouble(), (e['low'] as num).toDouble(), (e['close'] as num).toDouble()))
        .toList();
    list.sort((a, b) => a.t.compareTo(b.t));
    return list;
  }

  Future<List<Map<String, dynamic>>> deals(DateTime a, DateTime b) async {
    final d = await _get(
        '$_client$_base/history-deals/time/${a.toUtc().toIso8601String()}/${b.toUtc().toIso8601String()}');
    final l = d is Map ? (d['deals'] ?? []) : d;
    return List<Map<String, dynamic>>.from(l);
  }

  Future<void> trade(Map body) => _post('$_client$_base/trade', body);
}

// ---------------- موتور ترید ----------------
class Engine extends ChangeNotifier {
  final SharedPreferences prefs;
  Settings s = Settings();
  bool dark = true, accepted = false, running = false;
  String status = 'متوقف';
  final List<String> logs = [];
  double balance = 0, equity = 0, dayStartBalance = 0;
  List<Map<String, dynamic>> positions = [];
  List<Deal> deals = [];
  List<NewsEvent> news = [];

  Timer? _timer;
  bool _busy = false;
  DateTime _lastNews = DateTime(2000), _lastDeals = DateTime(2000);
  DateTime? _lastCandle;
  String _day = '';
  int todayTrades = 0;
  bool _lossLogged = false;
  final Map<String, double> _risk = {};

  Engine(this.prefs) {
    final j = prefs.getString('settings');
    if (j != null) s.load(jsonDecode(j));
    dark = prefs.getBool('dark') ?? true;
    accepted = prefs.getBool('accepted') ?? false;
  }

  void saveSettings() {
    prefs.setString('settings', jsonEncode(s.toJson()));
    notifyListeners();
  }

  void setDark(bool v) {
    dark = v;
    prefs.setBool('dark', v);
    notifyListeners();
  }

  void accept() {
    accepted = true;
    prefs.setBool('accepted', true);
    notifyListeners();
  }

  void log(String m) {
    final t = DateTime.now().toString().substring(11, 19);
    logs.insert(0, '[$t] $m');
    if (logs.length > 200) logs.removeLast();
    notifyListeners();
  }

  void start() {
    if (s.token.isEmpty || s.accountId.isEmpty) {
      log('❌ اول توکن و Account ID را در تنظیمات وارد کن.');
      return;
    }
    running = true;
    status = 'در حال اتصال...';
    log('▶️ ربات شروع شد (${s.symbol} - ${s.tf} - TF بالاتر: ${higherTf(s.tf)})');
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _tick());
    _tick();
  }

  void stop() {
    running = false;
    _timer?.cancel();
    status = 'متوقف';
    log('⏹ ربات متوقف شد (پوزیشن‌های باز دست‌نخورده می‌مانند).');
  }

  Future<void> _tick() async {
    if (_busy || !running) return;
    _busy = true;
    try {
      final api = MetaApi(s);
      final info = await api.accountInfo();
      balance = (info['balance'] as num).toDouble();
      equity = (info['equity'] as num).toDouble();
      final today = DateTime.now().toIso8601String().substring(0, 10);
      if (_day != today) {
        _day = today;
        dayStartBalance = balance;
        todayTrades = 0;
        _lossLogged = false;
      }
      positions = await api.positions();
      if (DateTime.now().difference(_lastNews).inMinutes >= 30) await _loadNews();
      if (DateTime.now().difference(_lastDeals).inMinutes >= 2) await _loadDeals(api);

      for (final p in positions) {
        await _manage(api, p);
      }
      await _entry(api);
    } catch (e) {
      status = 'خطا';
      log('⚠️ $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  // ---- اخبار ----
  Future<void> _loadNews() async {
    try {
      final r = await http
          .get(Uri.parse('https://nfs.faireconomy.media/ff_calendar_thisweek.json'))
          .timeout(const Duration(seconds: 20));
      final l = jsonDecode(r.body) as List;
      news = l
          .map((e) => NewsEvent(e['title'] ?? '', e['country'] ?? '', e['impact'] ?? '',
              DateTime.parse(e['date']).toLocal()))
          .toList();
      _lastNews = DateTime.now();
    } catch (e) {
      log('⚠️ دریافت اخبار ناموفق: $e');
      _lastNews = DateTime.now().subtract(const Duration(minutes: 25));
    }
  }

  Set<String> _currencies(String sym) {
    final c = sym.replaceAll(RegExp(r'[^A-Za-z]'), '').toUpperCase();
    if (c.length < 6) return {'USD'};
    final a = c.substring(0, 3), b = c.substring(3, 6);
    if (a == 'XAU' || a == 'XAG' || a == 'BTC' || a == 'ETH') return {'USD', b};
    return {a, b};
  }

  NewsEvent? _newsNear(String sym, int beforeMin, int afterMin) {
    final cur = _currencies(sym);
    final now = DateTime.now();
    for (final n in news) {
      if (n.impact != 'High' || !cur.contains(n.country)) continue;
      if (n.time.isAfter(now.subtract(Duration(minutes: afterMin))) &&
          n.time.isBefore(now.add(Duration(minutes: beforeMin)))) return n;
    }
    return null;
  }

  // ---- گزارش ----
  Future<void> _loadDeals(MetaApi api) async {
    final now = DateTime.now().toUtc();
    final r = await api.deals(now.subtract(const Duration(days: 31)), now);
    deals = r
        .where((d) => d['entryType'] == 'DEAL_ENTRY_OUT')
        .map((d) => Deal(
            DateTime.parse(d['time']).toLocal(),
            ((d['profit'] ?? 0) as num).toDouble() +
                ((d['commission'] ?? 0) as num).toDouble() +
                ((d['swap'] ?? 0) as num).toDouble(),
            d['symbol'] ?? ''))
        .toList()
      ..sort((a, b) => b.time.compareTo(a.time));
    _lastDeals = DateTime.now();
  }

  /// period: 0=امروز 1=هفته 2=ماه
  Map<String, num> stats(int period) {
    final now = DateTime.now();
    final from = period == 0
        ? DateTime(now.year, now.month, now.day)
        : now.subtract(Duration(days: period == 1 ? 7 : 30));
    final l = deals.where((d) => d.time.isAfter(from)).toList();
    final wins = l.where((d) => d.profit > 0).length;
    final total = l.fold<double>(0, (a, b) => a + b.profit);
    return {
      'count': l.length, 'wins': wins, 'losses': l.length - wins,
      'profit': total, 'winrate': l.isEmpty ? 0 : wins * 100 / l.length,
    };
  }

  // ---- مدیریت پوزیشن باز ----
  Future<void> _manage(MetaApi api, Map<String, dynamic> p) async {
    final id = p['id'].toString();
    final sym = p['symbol'] as String;
    final buy = p['type'] == 'POSITION_TYPE_BUY';
    final open = (p['openPrice'] as num).toDouble();
    final cur = (p['currentPrice'] as num).toDouble();
    final sl = (p['stopLoss'] as num?)?.toDouble();
    final tp = (p['takeProfit'] as num?)?.toDouble();
    if (sl == null) return;
    final dir = buy ? 1 : -1;
    final r0 = _risk.putIfAbsent(id, () => (open - sl).abs());
    if (r0 <= 0) return;

    final protectedPos = (sl - open) * dir >= 0;
    if (s.newsFilter && !protectedPos) {
      final n = _newsNear(sym, 10, 0);
      if (n != null) {
        await api.trade({'actionType': 'POSITION_CLOSE_ID', 'positionId': id});
        log('📰 بستن $sym قبل از خبر مهم (${n.country} ${n.title}) چون هنوز ریسک‌فری نبود.');
        return;
      }
    }

    final prog = (cur - open) * dir / r0;
    double? lock;
    if (prog >= 2) {
      lock = (prog.floor() - 1).toDouble();
    } else if (prog >= 1) {
      lock = 0.05;
    }
    if (lock == null) return;
    final newSl = open + dir * r0 * lock;
    if ((newSl - sl) * dir <= r0 * 0.02) return;

    final spec = await api.spec(sym);
    final digits = (spec['digits'] ?? 5) as int;
    double rd(double v) => double.parse(v.toStringAsFixed(digits));
    final body = <String, dynamic>{
      'actionType': 'POSITION_MODIFY', 'positionId': id, 'stopLoss': rd(newSl),
    };
    var tpNote = '';
    if (tp != null) {
      body['takeProfit'] = tp;
      if (lock >= 1 && await _trendOk(api, sym, buy)) {
        body['takeProfit'] = rd(tp + dir * r0);
        tpNote = ' | روند هنوز قوی است، حد سود بالاتر رفت';
      }
    }
    await api.trade(body);
    log('🔒 $sym حد ضرر → ${rd(newSl)} (قفل ${lock}R)$tpNote');
  }

  Future<bool> _trendOk(MetaApi api, String sym, bool buy) async {
    try {
      final h = await api.candles(sym, higherTf(s.tf));
      final c = h.map((e) => e.c).toList();
      final e50 = ema(c, 50).last, e200 = ema(c, 200).last;
      return buy ? (e50 > e200 && c.last > e50) : (e50 < e200 && c.last < e50);
    } catch (_) {
      return false;
    }
  }

  // ---- ورود ----
  Future<void> _entry(MetaApi api) async {
    final sym = s.symbol;
    status = 'در حال تحلیل ${s.symbol}';
    if (positions.any((p) => p['symbol'] == sym)) {
      status = 'پوزیشن باز دارد؛ در حال مدیریت';
      return;
    }
    if (todayTrades >= s.maxDailyTrades) {
      status = 'سقف معاملات امروز پر شد';
      return;
    }
    if (dayStartBalance > 0 &&
        (dayStartBalance - equity) / dayStartBalance * 100 >= s.maxDailyLossPct) {
      status = 'حد ضرر روزانه فعال شد؛ تا فردا توقف';
      if (!_lossLogged) {
        log('🛑 حد ضرر روزانه رسید. ترید تا فردا متوقف است.');
        _lossLogged = true;
      }
      return;
    }
    if (s.newsFilter) {
      final n = _newsNear(sym, 30, 30);
      if (n != null) {
        status = 'زمان خبر مهم (${n.country} ${n.title})؛ ورود ممنوع';
        return;
      }
    }

    final ltf = await api.candles(sym, s.tf);
    if (ltf.length < 62) return;
    final lastClosed = ltf[ltf.length - 2].t;
    if (_lastCandle == lastClosed) {
      status = 'منتظر کندل جدید';
      return;
    }
    _lastCandle = lastClosed;
    final htf = await api.candles(sym, higherTf(s.tf));
    final sig = analyze(ltf, htf);
    if (sig == null) {
      status = 'سیگنال مناسب نیست؛ منتظر فرصت';
      return;
    }

    final spec = await api.spec(sym);
    final px = await api.price(sym);
    final bid = (px['bid'] as num).toDouble(), ask = (px['ask'] as num).toDouble();
    final digits = (spec['digits'] ?? 5) as int;
    double rd(double v) => double.parse(v.toStringAsFixed(digits));
    final entry = sig.buy ? ask : bid;
    if ((ask - bid) > sig.dist * 0.25) {
      log('⏭ اسپرد بالاست؛ ورود رد شد.');
      return;
    }
    final sl = sig.buy ? entry - sig.dist : entry + sig.dist;
    final tp = sig.buy ? entry + sig.dist * s.rr : entry - sig.dist * s.rr;

    final contract = ((spec['contractSize'] ?? 100000) as num).toDouble();
    final minV = ((spec['minVolume'] ?? 0.01) as num).toDouble();
    final maxV = ((spec['maxVolume'] ?? 100) as num).toDouble();
    final step = ((spec['volumeStep'] ?? 0.01) as num).toDouble();
    final riskMoney = balance * s.riskPct / 100;
    var lots = (riskMoney / (sig.dist * contract) / step).floor() * step;
    if (lots < minV) {
      final minRisk = minV * sig.dist * contract;
      if (minRisk > riskMoney * 2) {
        log('⏭ با این بالانس، حداقل لات ریسک ${minRisk.toStringAsFixed(2)}\$ دارد (بیش از حد مجاز). رد شد.');
        return;
      }
      lots = minV;
    }
    lots = min(lots, maxV);
    lots = double.parse(lots.toStringAsFixed(2));

    await api.trade({
      'actionType': sig.buy ? 'ORDER_TYPE_BUY' : 'ORDER_TYPE_SELL',
      'symbol': sym, 'volume': lots,
      'stopLoss': rd(sl), 'takeProfit': rd(tp), 'comment': 'SEN',
    });
    todayTrades++;
    log('✅ ${sig.buy ? "خرید" : "فروش"} $sym | لات $lots | ورود ${rd(entry)} | SL ${rd(sl)} | TP ${rd(tp)}\nدلیل: ${sig.reason}');
  }
}
