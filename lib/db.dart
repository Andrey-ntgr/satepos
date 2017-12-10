import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

typedef Rec = Map<String, Object?>;
late Database db;
String dbPath = '';
Rec? me; // pengguna yang sedang login
final tick = ValueNotifier<int>(0); // naik setiap data berubah
final loggedIn = ValueNotifier<bool>(false);
final cart = <int, int>{};
final cartNote = <int, String>{};

String hash(String s) => sha256.convert(utf8.encode('satepos:$s')).toString();
String z2(int x) => x.toString().padLeft(2, '0');
String ymd(DateTime d) => '${d.year}-${z2(d.month)}-${z2(d.day)}';
int nowMs() => DateTime.now().millisecondsSinceEpoch;
String trx(int id) => 'TRX-${id.toString().padLeft(4, '0')}';
double dn(Object? x) => x is num ? x.toDouble() : double.tryParse('$x'.replaceAll(',', '.')) ?? 0;
String rp(num n) {
  final s = n.round().abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}Rp$b';
}

String tgl(int t) {
  final d = DateTime.fromMillisecondsSinceEpoch(t);
  return '${z2(d.day)}/${z2(d.month)}/${d.year} ${z2(d.hour)}:${z2(d.minute)} WIB';
}

Future<void> openDb() async {
  dbPath = p.join(await getDatabasesPath(), 'satepos.db');
  db = await openDatabase(dbPath, version: 1, onCreate: (d, v) async {
    for (final s in [
      'CREATE TABLE users(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,username TEXT UNIQUE,pass TEXT,role TEXT)',
      'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT)',
      'CREATE TABLE products(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,cat TEXT,price INTEGER,unit TEXT,descr TEXT,photo TEXT,avail INTEGER,recipe TEXT)',
      'CREATE TABLE ingredients(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,cat TEXT,stock REAL,unit TEXT,min REAL,cost REAL,upd INTEGER)',
      'CREATE TABLE stock_log(id INTEGER PRIMARY KEY AUTOINCREMENT,t INTEGER,ing TEXT,q REAL,unit TEXT,note TEXT,usr TEXT)',
      'CREATE TABLE customers(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,phone TEXT,addr TEXT)',
      'CREATE TABLE promos(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,type TEXT,val REAL,prod TEXT,min_total REAL,from_d TEXT,to_d TEXT,active INTEGER)',
      'CREATE TABLE expenses(id INTEGER PRIMARY KEY AUTOINCREMENT,name TEXT,cat TEXT,amt REAL,t INTEGER,kas INTEGER,shift_id INTEGER,note TEXT)',
      'CREATE TABLE shifts(id INTEGER PRIMARY KEY AUTOINCREMENT,uid INTEGER,uname TEXT,open_t INTEGER,modal REAL,close_t INTEGER,actual REAL,cash REAL,non REAL,expected REAL)',
      'CREATE TABLE orders(id INTEGER PRIMARY KEY AUTOINCREMENT,t INTEGER,uid INTEGER,cashier TEXT,shift_id INTEGER,cname TEXT,cphone TEXT,type TEXT,tbl TEXT,sub INTEGER,disc INTEGER,tax INTEGER,total INTEGER,method TEXT,ref TEXT,paid INTEGER,status TEXT,promo TEXT,cogs REAL,void_reason TEXT,void_by TEXT,void_t INTEGER)',
      'CREATE TABLE items(id INTEGER PRIMARY KEY AUTOINCREMENT,oid INTEGER,pid INTEGER,name TEXT,price INTEGER,qty INTEGER,note TEXT,cogs REAL)',
      'CREATE TABLE settings(k TEXT PRIMARY KEY,v TEXT)',
    ]) {
      await d.execute(s);
    }
    final b = d.batch();
    for (final u in [['Pemilik', 'owner', 'owner123', 'owner'], ['Admin', 'admin', 'admin123', 'admin'], ['Kasir 1', 'kasir', 'kasir123', 'kasir']]) {
      b.insert('users', {'name': u[0], 'username': u[1], 'pass': hash(u[2]), 'role': u[3]});
    }
    for (final c in ['Sate Ayam', 'Sate Kambing', 'Sate Sapi', 'Sate Taichan', 'Sate Kulit', 'Nasi dan Lontong', 'Minuman', 'Makanan Tambahan']) {
      b.insert('categories', {'name': c});
    }
    for (final x in [
      ['Sate Ayam 10 Tusuk', 'Sate Ayam', 25000, 'Daging ayam=0.25, Bumbu kacang=0.05, Arang=0.1'],
      ['Sate Kambing 10 Tusuk', 'Sate Kambing', 35000, 'Daging kambing=0.25, Kecap manis=0.03, Arang=0.1'],
      ['Sate Sapi 10 Tusuk', 'Sate Sapi', 35000, 'Daging sapi=0.25, Bumbu kacang=0.05, Arang=0.1'],
      ['Sate Taichan 10 Tusuk', 'Sate Taichan', 25000, 'Daging ayam=0.25, Cabai=0.03, Arang=0.1'],
      ['Sate Kulit 10 Tusuk', 'Sate Kulit', 20000, 'Kulit ayam=0.25, Bumbu kacang=0.05, Arang=0.1'],
      ['Nasi Putih', 'Nasi dan Lontong', 5000, 'Beras=0.1'],
      ['Lontong', 'Nasi dan Lontong', 5000, 'Lontong=1'],
      ['Es Teh Manis', 'Minuman', 5000, 'Teh=0.01, Gula=0.02'],
      ['Es Jeruk', 'Minuman', 7000, 'Jeruk=2, Gula=0.02'],
      ['Air Mineral', 'Minuman', 4000, ''],
    ]) {
      b.insert('products', {'name': x[0], 'cat': x[1], 'price': x[2], 'unit': 'porsi', 'descr': '', 'avail': 1, 'recipe': x[3]});
    }
    for (final x in [
      ['Daging ayam', 'Daging', 20.0, 'kg', 5.0, 38000.0], ['Daging kambing', 'Daging', 10.0, 'kg', 3.0, 120000.0],
      ['Daging sapi', 'Daging', 10.0, 'kg', 3.0, 130000.0], ['Kulit ayam', 'Daging', 5.0, 'kg', 2.0, 25000.0],
      ['Bumbu kacang', 'Bumbu', 5.0, 'kg', 1.0, 30000.0], ['Kecap manis', 'Bumbu', 3.0, 'liter', 1.0, 25000.0],
      ['Cabai', 'Bumbu', 3.0, 'kg', 1.0, 60000.0], ['Bawang merah', 'Bumbu', 3.0, 'kg', 1.0, 40000.0],
      ['Bawang putih', 'Bumbu', 3.0, 'kg', 1.0, 35000.0], ['Beras', 'Pokok', 25.0, 'kg', 5.0, 14000.0],
      ['Lontong', 'Pokok', 40.0, 'pcs', 10.0, 2000.0], ['Arang', 'Operasional', 20.0, 'kg', 5.0, 8000.0],
      ['Gas LPG', 'Operasional', 3.0, 'tabung', 1.0, 22000.0], ['Teh', 'Minuman', 2.0, 'kg', 0.5, 60000.0],
      ['Gula', 'Minuman', 5.0, 'kg', 1.0, 16000.0], ['Jeruk', 'Minuman', 60.0, 'pcs', 15.0, 1500.0],
    ]) {
      b.insert('ingredients', {'name': x[0], 'cat': x[1], 'stock': x[2], 'unit': x[3], 'min': x[4], 'cost': x[5], 'upd': nowMs()});
    }
    for (final s in [['name', 'Warung Sate'], ['addr', 'Alamat warung'], ['phone', '08xx-xxxx-xxxx'], ['tax', '0']]) {
      b.insert('settings', {'k': s[0], 'v': s[1]});
    }
    await b.commit(noResult: true);
  });
}

Future<String> getSet(String k, [String d = '']) async {
  final r = await db.query('settings', where: 'k=?', whereArgs: [k]);
  return r.isEmpty ? d : r.first['v'] as String;
}

Future<void> putSet(String k, String v) => db.insert('settings', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);

Future<Rec?> activeShift() async {
  if (me == null) return null;
  final r = await db.query('shifts', where: 'uid=? AND close_t IS NULL', whereArgs: [me!['id']]);
  return r.isEmpty ? null : r.first;
}

Future<Map<String, double>> shiftStats(Rec s) async {
  Future<double> sum(String sql) async => dn((await db.rawQuery(sql, [s['id']])).first.values.first);
  final cash = await sum("SELECT COALESCE(SUM(total),0) FROM orders WHERE shift_id=? AND method='Tunai' AND status!='Dibatalkan'");
  final non = await sum("SELECT COALESCE(SUM(total),0) FROM orders WHERE shift_id=? AND method!='Tunai' AND status!='Dibatalkan'");
  final exp = await sum('SELECT COALESCE(SUM(amt),0) FROM expenses WHERE shift_id=? AND kas=1');
  return {'cash': cash, 'non': non, 'exp': exp, 'expected': dn(s['modal']) + cash - exp};
}

// sign = -1 untuk penjualan (stok berkurang), +1 untuk pembatalan (stok kembali)
Future<double> useStock(Transaction tx, String recipe, int qty, int sign, String note) async {
  double cogs = 0;
  for (final part in recipe.split(',')) {
    final kv = part.split('=');
    if (kv.length != 2) continue;
    final g = await tx.query('ingredients', where: 'LOWER(name)=?', whereArgs: [kv[0].trim().toLowerCase()]);
    if (g.isEmpty) continue;
    final use = dn(kv[1]) * qty, cur = dn(g.first['stock']);
    final nw = sign < 0 ? (cur - use < 0 ? 0.0 : cur - use) : cur + use;
    await tx.update('ingredients', {'stock': nw, 'upd': nowMs()}, where: 'id=?', whereArgs: [g.first['id']]);
    await tx.insert('stock_log', {'t': nowMs(), 'ing': g.first['name'], 'q': sign * use, 'unit': g.first['unit'], 'note': note, 'usr': me?['name'] ?? ''});
    cogs += use * dn(g.first['cost']);
  }
  return cogs;
}

int subOf(List<Rec> ls) => ls.fold<int>(0, (a, l) => a + (l['price'] as int) * (l['qty'] as int));

Future<List<Rec>> eligiblePromos(List<Rec> lines) async {
  final today = ymd(DateTime.now()), sub = subOf(lines);
  final all = await db.query('promos', where: 'active=1');
  return all.where((p) {
    final f = (p['from_d'] as String?) ?? '', t = (p['to_d'] as String?) ?? '';
    if (f.isNotEmpty && f.compareTo(today) > 0) return false;
    if (t.isNotEmpty && t.compareTo(today) < 0) return false;
    if (sub < dn(p['min_total'])) return false;
    final pr = (p['prod'] as String?) ?? '';
    return pr.isEmpty || lines.any((l) => l['name'] == pr);
  }).toList();
}

int discOf(Rec? p, List<Rec> ls) {
  if (p == null) return 0;
  final pr = (p['prod'] as String?) ?? '';
  final base = pr.isEmpty ? subOf(ls) : subOf(ls.where((l) => l['name'] == pr).toList());
  final v = dn(p['val']);
  final d = p['type'] == 'Persen' ? base * v / 100 : v;
  return (d > base ? base : d).round();
}

// Seluruh proses dalam SATU transaksi database: pesanan, item, stok, pelanggan
Future<int> checkout({required List<Rec> lines, required String method, required String ref, required int paid, required String type, required String tbl, required String cname, required String cphone, required String promo, required int disc, required int tax}) async {
  final sh = await activeShift();
  if (sh == null) throw 'Buka shift terlebih dahulu';
  return db.transaction((tx) async {
    final sub = subOf(lines);
    final oid = await tx.insert('orders', {'t': nowMs(), 'uid': me!['id'], 'cashier': me!['name'], 'shift_id': sh['id'], 'cname': cname, 'cphone': cphone, 'type': type, 'tbl': tbl, 'sub': sub, 'disc': disc, 'tax': tax, 'total': sub - disc + tax, 'method': method, 'ref': ref, 'paid': paid, 'status': 'Menunggu', 'promo': promo, 'cogs': 0});
    double all = 0;
    for (final l in lines) {
      final c = await useStock(tx, (l['recipe'] as String?) ?? '', l['qty'] as int, -1, 'Penjualan ${trx(oid)}');
      all += c;
      await tx.insert('items', {'oid': oid, 'pid': l['id'], 'name': l['name'], 'price': l['price'], 'qty': l['qty'], 'note': l['note'] ?? '', 'cogs': c});
    }
    await tx.update('orders', {'cogs': all}, where: 'id=?', whereArgs: [oid]);
    if (cname.isNotEmpty) {
      final ex = await tx.query('customers', where: 'name=? OR (phone!=\'\' AND phone=?)', whereArgs: [cname, cphone]);
      if (ex.isEmpty) await tx.insert('customers', {'name': cname, 'phone': cphone, 'addr': ''});
    }
    return oid;
  });
}

Future<void> voidOrder(int oid, String reason) => db.transaction((tx) async {
      final o = (await tx.query('orders', where: 'id=?', whereArgs: [oid])).first;
      if (o['status'] == 'Dibatalkan') return;
      for (final it in await tx.query('items', where: 'oid=?', whereArgs: [oid])) {
        final pr = await tx.query('products', where: 'id=?', whereArgs: [it['pid']]);
        if (pr.isNotEmpty) await useStock(tx, (pr.first['recipe'] as String?) ?? '', it['qty'] as int, 1, 'Pembatalan ${trx(oid)}');
      }
      await tx.update('orders', {'status': 'Dibatalkan', 'void_reason': reason, 'void_by': me?['name'], 'void_t': nowMs()}, where: 'id=?', whereArgs: [oid]);
    });
