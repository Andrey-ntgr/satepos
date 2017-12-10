import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'db.dart';
import 'ui.dart';

String get role => me!['role'] as String;
Widget fab(VoidCallback f) => FloatingActionButton(onPressed: f, child: const Icon(Icons.add));
Widget del(BuildContext c, String table, Object? id, {String msg = 'Hapus data ini?', Future<String?> Function()? check}) => IconButton(
      icon: const Icon(Icons.delete_outline),
      onPressed: () async {
        final e = check == null ? null : await check();
        if (e != null) {
          if (c.mounted) snack(c, e);
          return;
        }
        if (c.mounted && await confirm(c, msg)) {
          await db.delete(table, where: 'id=?', whereArgs: [id]);
          tick.value++;
        }
      },
    );

/* ---------- statistik bersama (Dashboard & Laporan) ---------- */
Future<Map<String, dynamic>> stats(List<int> r) async {
  final a = r[0], b = r[1];
  const ok = "o.t>=? AND o.t<? AND o.status!='Dibatalkan'";
  Future<List<Rec>> q(String s) => db.rawQuery(s, [a, b]);
  final s = (await q("SELECT COALESCE(SUM(total),0) rev,COUNT(*) cnt,COALESCE(SUM(cogs),0) cogs FROM orders o WHERE $ok")).first;
  final qty = (await q("SELECT COALESCE(SUM(i.qty),0) v FROM items i JOIN orders o ON o.id=i.oid WHERE $ok")).first['v'];
  final exp = (await q('SELECT COALESCE(SUM(amt),0) v FROM expenses o WHERE o.t>=? AND o.t<?')).first['v'];
  return {
    'rev': dn(s['rev']), 'cnt': s['cnt'], 'cogs': dn(s['cogs']), 'qty': dn(qty), 'exp': dn(exp),
    'top': await q("SELECT i.name n,SUM(i.qty) v FROM items i JOIN orders o ON o.id=i.oid WHERE $ok GROUP BY i.name ORDER BY v DESC"),
    'cat': await q("SELECT COALESCE(p.cat,'-') n,SUM(i.price*i.qty) v FROM items i JOIN orders o ON o.id=i.oid LEFT JOIN products p ON p.id=i.pid WHERE $ok GROUP BY n ORDER BY v DESC"),
    'met': await q("SELECT o.method n,SUM(o.total) v FROM orders o WHERE $ok GROUP BY o.method ORDER BY v DESC"),
    'cas': await q("SELECT o.cashier n,SUM(o.total) v FROM orders o WHERE $ok GROUP BY o.cashier ORDER BY v DESC"),
    'void': await q("SELECT * FROM orders o WHERE o.t>=? AND o.t<? AND o.status='Dibatalkan' ORDER BY o.t DESC"),
  };
}

Widget rows(List<Rec> l, String Function(Object?) f, {int? max}) => l.isEmpty ? none() : Column(children: [for (final x in (max == null ? l : l.take(max))) ListTile(dense: true, title: Text('${x['n']}'), trailing: Text(f(x['v'])))]);
String pcs(Object? v) => '${dn(v).round()} pcs';
String money(Object? v) => rp(dn(v));

/* ---------- DASHBOARD ---------- */
class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});
  @override
  State<DashboardPage> createState() => _DashState();
}

class _DashState extends State<DashboardPage> {
  final per = Per();
  Future<Map<String, dynamic>> load() async {
    final s = await stats(per.range);
    final n = DateTime.now();
    final days = <List<Object>>[];
    for (var i = 6; i >= 0; i--) {
      final d = DateTime(n.year, n.month, n.day).subtract(Duration(days: i));
      final r = await db.rawQuery("SELECT COALESCE(SUM(total),0) s FROM orders WHERE t>=? AND t<? AND status!='Dibatalkan'", [d.millisecondsSinceEpoch, d.add(const Duration(days: 1)).millisecondsSinceEpoch]);
      days.add(['${z2(d.day)}/${z2(d.month)}', dn(r.first['s'])]);
    }
    s['days'] = days;
    s['act'] = (await db.rawQuery("SELECT COUNT(*) c FROM orders WHERE status IN ('Menunggu','Diproses','Siap disajikan')")).first['c'];
    s['low'] = (await db.rawQuery('SELECT COUNT(*) c FROM ingredients WHERE stock<=min')).first['c'];
    return s;
  }

  @override
  Widget build(BuildContext context) => live(load, (c, d) {
        final days = d['days'] as List<List<Object>>;
        final mx = days.fold<double>(1, (a, x) => (x[1] as double) > a ? x[1] as double : a);
        return ListView(padding: const EdgeInsets.all(12), children: [
          perBar(context, per, () => setState(() {})),
          const SizedBox(height: 8),
          Row(children: [statCard('Penjualan', rp(d['rev'])), statCard('Transaksi', '${d['cnt']}')]),
          Row(children: [statCard('Produk terjual', '${dn(d['qty']).round()}'), statCard('Est. keuntungan', rp(d['rev'] - d['cogs']))]),
          Row(children: [statCard('Pesanan diproses', '${d['act']}'), statCard('Stok menipis', '${d['low']}')]),
          head('Penjualan 7 hari terakhir'),
          SizedBox(
            height: 140,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final x in days)
                Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [Container(margin: const EdgeInsets.symmetric(horizontal: 4), height: 100 * (x[1] as double) / mx + 2, decoration: BoxDecoration(color: orange, borderRadius: BorderRadius.circular(4))), Text(x[0] as String, style: const TextStyle(fontSize: 10))])),
            ]),
          ),
          head('Produk terlaris'),
          rows(d['top'], pcs, max: 5),
          head('Metode pembayaran'),
          rows(d['met'], money),
        ]);
      });
}

/* ---------- PESANAN ---------- */
class PesananPage extends StatelessWidget {
  const PesananPage({super.key});
  static const st = ['Menunggu', 'Diproses', 'Siap disajikan', 'Selesai'];
  @override
  Widget build(BuildContext context) => live(() async {
        final os = await db.query('orders', where: "status NOT IN ('Selesai','Dibatalkan')", orderBy: 't DESC');
        return [for (final o in os) {...o, 'its': await db.query('items', where: 'oid=?', whereArgs: [o['id']])}];
      }, (c, List<Rec> os) {
        if (os.isEmpty) return const Center(child: Text('Belum ada pesanan aktif.'));
        return ListView(padding: const EdgeInsets.all(12), children: [
          for (final o in os)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(side: const BorderSide(color: lineC), borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Text(trx(o['id'] as int), style: const TextStyle(fontWeight: FontWeight.bold)), const Spacer(), Chip(label: Text(o['status'] as String), backgroundColor: tint)]),
                  Text('${tgl(o['t'] as int)} • ${o['type']}${(o['tbl'] as String? ?? '').isEmpty ? '' : ' • Meja ${o['tbl']}'}${(o['cname'] as String? ?? '').isEmpty ? '' : ' • ${o['cname']}'}', style: const TextStyle(fontSize: 12)),
                  const SizedBox(height: 6),
                  for (final i in o['its'] as List<Rec>) Text('• ${i['name']} x${i['qty']}${(i['note'] as String? ?? '').isEmpty ? '' : ' (${i['note']})'}'),
                  const SizedBox(height: 6),
                  Row(children: [Text(rp(o['total'] as int), style: const TextStyle(fontWeight: FontWeight.bold, color: orange)), const Spacer(), TextButton(onPressed: () => showReceipt(c, o['id'] as int), child: const Text('Struk')), FilledButton(onPressed: () async { await db.update('orders', {'status': st[st.indexOf(o['status'] as String) + 1]}, where: 'id=?', whereArgs: [o['id']]); tick.value++; }, child: Text('→ ${st[st.indexOf(o['status'] as String) + 1]}'))]),
                ]),
              ),
            ),
        ]);
      });
}

/* ---------- PRODUK ---------- */
class ProdukPage extends StatelessWidget {
  const ProdukPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => edit(context, null)),
        body: live(() async => [await db.query('products', orderBy: 'cat, name'), await db.query('categories', orderBy: 'id')], (c, d) => ListView(padding: const EdgeInsets.only(bottom: 80), children: [
              Padding(padding: const EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => cats(c), icon: const Icon(Icons.category), label: const Text('Kelola kategori')))),
              if (d[0].isEmpty) none(),
              for (final p in d[0])
                ListTile(
                  leading: photoBox(p['photo'] as String?, size: 52),
                  title: Text(p['name'] as String),
                  subtitle: Text('${p['cat']} • ${rp(p['price'] as int)}${p['avail'] == 1 ? '' : ' • HABIS'}'),
                  onTap: () => edit(c, p),
                  trailing: del(c, 'products', p['id'], msg: 'Hapus produk ini?'),
                ),
            ])),
      );

  Future<void> edit(BuildContext c, Rec? r) async {
    final cs = (await db.query('categories', orderBy: 'id')).map((x) => x['name'] as String).toList();
    if (!c.mounted) return;
    form(c, r == null ? 'Tambah Produk' : 'Edit Produk', [
      const F('photo', 'Foto', t: 'photo'),
      const F('name', 'Nama produk'),
      F('cat', 'Kategori', t: 'pick', o: cs.isEmpty ? ['Umum'] : cs),
      const F('price', 'Harga jual (Rp)', t: 'num'),
      const F('unit', 'Satuan'),
      const F('descr', 'Deskripsi'),
      const F('recipe', 'Resep: bahan=jumlah, dipisah koma (Beras=0.1, Gula=0.02)'),
      const F('avail', 'Tersedia', t: 'switch'),
    ], r, (v) async {
      final pr = dn(v['price']);
      if ((v['name'] as String).isEmpty || pr <= 0) return 'Nama dan harga wajib diisi dengan benar.';
      final m = {'name': v['name'], 'cat': v['cat'], 'price': pr.round(), 'unit': v['unit'], 'descr': v['descr'], 'recipe': v['recipe'], 'photo': v['photo'], 'avail': (v['avail'] as bool) ? 1 : 0};
      if (r == null) {
        await db.insert('products', m);
      } else {
        await db.update('products', m, where: 'id=?', whereArgs: [r['id']]);
      }
      return null;
    });
  }

  void cats(BuildContext c) => showDialog(
        context: c,
        builder: (x) => AlertDialog(
          title: const Text('Kategori'),
          content: SizedBox(width: double.maxFinite, child: live(() => db.query('categories', orderBy: 'id'), (c2, List<Rec> l) => ListView(shrinkWrap: true, children: [
                for (final k in l)
                  ListTile(title: Text(k['name'] as String), trailing: del(c2, 'categories', k['id'], msg: 'Hapus kategori?', check: () async => (await db.query('products', where: 'cat=?', whereArgs: [k['name']])).isNotEmpty ? 'Kategori masih dipakai produk.' : null)),
              ]))),
          actions: [
            TextButton(onPressed: () => form(x, 'Kategori Baru', const [F('name', 'Nama kategori')], null, (v) async {
                  if ((v['name'] as String).isEmpty) return 'Nama wajib diisi.';
                  await db.insert('categories', {'name': v['name']});
                  return null;
                }), child: const Text('+ Tambah')),
            TextButton(onPressed: () => Navigator.pop(x), child: const Text('Tutup')),
          ],
        ),
      );
}

/* ---------- STOK ---------- */
class StokPage extends StatelessWidget {
  const StokPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => edit(context, null)),
        body: live(() => db.query('ingredients', orderBy: 'name'), (c, List<Rec> l) => ListView(padding: const EdgeInsets.only(bottom: 80), children: [
              Padding(padding: const EdgeInsets.all(8), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(onPressed: () => history(c), icon: const Icon(Icons.history), label: const Text('Riwayat stok')))),
              for (final g in l)
                ListTile(
                  onTap: () => edit(c, g),
                  leading: Icon(Icons.circle, size: 12, color: dn(g['stock']) <= 0 ? Colors.red : dn(g['stock']) <= dn(g['min']) ? Colors.orange : Colors.green),
                  title: Text(g['name'] as String),
                  subtitle: Text('${dn(g['stock']).toStringAsFixed(2)} ${g['unit']} • min ${dn(g['min'])} • ${rp(dn(g['cost']))} • ${tgl(g['upd'] as int)}${dn(g['stock']) <= 0 ? '\nSTOK HABIS' : dn(g['stock']) <= dn(g['min']) ? '\nStok menipis' : ''}'),
                  isThreeLine: dn(g['stock']) <= dn(g['min']),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () => adj(c, g, -1)),
                    IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () => adj(c, g, 1)),
                    del(c, 'ingredients', g['id'], msg: 'Hapus bahan baku ini?'),
                  ]),
                ),
            ])),
      );

  void edit(BuildContext c, Rec? r) => form(c, r == null ? 'Tambah Bahan Baku' : 'Edit Bahan Baku', const [F('name', 'Nama bahan'), F('cat', 'Kategori'), F('stock', 'Stok', t: 'num'), F('unit', 'Satuan (kg, liter, pcs...)'), F('min', 'Stok minimum', t: 'num'), F('cost', 'Harga beli per satuan (Rp)', t: 'num')], r, (v) async {
        if ((v['name'] as String).isEmpty) return 'Nama wajib diisi.';
        final m = {'name': v['name'], 'cat': v['cat'], 'stock': dn(v['stock']), 'unit': v['unit'], 'min': dn(v['min']), 'cost': dn(v['cost']), 'upd': nowMs()};
        if (r == null) {
          await db.insert('ingredients', m);
        } else {
          await db.update('ingredients', m, where: 'id=?', whereArgs: [r['id']]);
        }
        return null;
      });

  void adj(BuildContext c, Rec g, int s) => form(c, '${s > 0 ? 'Tambah' : 'Kurangi'} stok ${g['name']}', [F('q', 'Jumlah (${g['unit']})', t: 'num'), const F('note', 'Catatan')], null, (v) async {
        final q = dn(v['q']);
        if (q <= 0) return 'Jumlah harus lebih dari 0.';
        if (s < 0 && q > dn(g['stock'])) return 'Melebihi stok tersedia.';
        await db.rawUpdate('UPDATE ingredients SET stock=stock+?, upd=? WHERE id=?', [s * q, nowMs(), g['id']]);
        await db.insert('stock_log', {'t': nowMs(), 'ing': g['name'], 'q': s * q, 'unit': g['unit'], 'note': (v['note'] as String).isEmpty ? (s > 0 ? 'Tambah stok' : 'Kurangi stok') : v['note'], 'usr': me!['name']});
        return null;
      });

  void history(BuildContext c) => showModalBottomSheet(
        context: c,
        isScrollControlled: true,
        builder: (x) => SizedBox(height: 480, child: live(() => db.query('stock_log', orderBy: 'id DESC', limit: 150), (c2, List<Rec> l) => l.isEmpty ? none() : ListView(children: [for (final e in l) ListTile(dense: true, title: Text('${e['ing']}  ${dn(e['q']) > 0 ? '+' : ''}${dn(e['q']).toStringAsFixed(2)} ${e['unit']}'), subtitle: Text('${tgl(e['t'] as int)} • ${e['note']} • ${e['usr']}'))]))),
      );
}

/* ---------- PELANGGAN ---------- */
class PelangganPage extends StatelessWidget {
  const PelangganPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => edit(context, null)),
        body: live(() => db.rawQuery("SELECT c.*,(SELECT COUNT(*) FROM orders o WHERE o.status!='Dibatalkan' AND ((o.cphone!='' AND o.cphone=c.phone) OR o.cname=c.name)) cnt,(SELECT COALESCE(SUM(total),0) FROM orders o WHERE o.status!='Dibatalkan' AND ((o.cphone!='' AND o.cphone=c.phone) OR o.cname=c.name)) tot FROM customers c ORDER BY c.name"), (c, List<Rec> l) => l.isEmpty
            ? none()
            : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                for (final x in l)
                  ListTile(
                    onTap: () => edit(c, x),
                    title: Text(x['name'] as String),
                    subtitle: Text('${x['phone'] ?? ''} ${x['addr'] ?? ''}\n${x['cnt']} transaksi • ${rp(dn(x['tot']))}'),
                    isThreeLine: true,
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [IconButton(icon: const Icon(Icons.history), onPressed: () => hist(c, x)), del(c, 'customers', x['id'])]),
                  ),
              ])),
      );
  void edit(BuildContext c, Rec? r) => form(c, r == null ? 'Tambah Pelanggan' : 'Edit Pelanggan', const [F('name', 'Nama'), F('phone', 'Telepon'), F('addr', 'Alamat')], r, (v) async {
        if ((v['name'] as String).isEmpty) return 'Nama wajib diisi.';
        final m = {'name': v['name'], 'phone': v['phone'], 'addr': v['addr']};
        if (r == null) {
          await db.insert('customers', m);
        } else {
          await db.update('customers', m, where: 'id=?', whereArgs: [r['id']]);
        }
        return null;
      });
  void hist(BuildContext c, Rec x) async {
    final os = await db.query('orders', where: "(cphone!='' AND cphone=?) OR cname=?", whereArgs: [x['phone'], x['name']], orderBy: 't DESC');
    if (!c.mounted) return;
    showModalBottomSheet(context: c, builder: (_) => os.isEmpty ? none() : ListView(children: [for (final o in os) ListTile(title: Text('${trx(o['id'] as int)} • ${rp(o['total'] as int)}'), subtitle: Text('${tgl(o['t'] as int)} • ${o['status']}'), onTap: () => showReceipt(c, o['id'] as int))]));
  }
}

/* ---------- PROMO ---------- */
class PromoPage extends StatelessWidget {
  const PromoPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => edit(context, null)),
        body: live(() => db.query('promos', orderBy: 'id DESC'), (c, List<Rec> l) => l.isEmpty
            ? none()
            : ListView(padding: const EdgeInsets.only(bottom: 80), children: [
                for (final p in l)
                  ListTile(
                    onTap: () => edit(c, p),
                    title: Text(p['name'] as String),
                    subtitle: Text('${p['type'] == 'Persen' ? '${dn(p['val'])}%' : rp(dn(p['val']))}${(p['prod'] as String? ?? '').isEmpty ? '' : ' • ${p['prod']}'} • min ${rp(dn(p['min_total']))}\n${p['from_d'] ?? '-'} s/d ${p['to_d'] ?? '-'} • ${p['active'] == 1 ? 'Aktif' : 'Nonaktif'}'),
                    isThreeLine: true,
                    trailing: del(c, 'promos', p['id']),
                  ),
              ])),
      );
  Future<void> edit(BuildContext c, Rec? r) async {
    final ps = (await db.query('products', orderBy: 'name')).map((x) => x['name'] as String).toList();
    if (!c.mounted) return;
    const all = '(semua produk)';
    form(c, r == null ? 'Tambah Promo' : 'Edit Promo', [
      const F('name', 'Nama promo'),
      const F('type', 'Jenis diskon', t: 'pick', o: ['Persen', 'Nominal']),
      const F('val', 'Nilai (% atau Rp)', t: 'num'),
      F('prod', 'Berlaku untuk', t: 'pick', o: [all, ...ps]),
      const F('min_total', 'Minimal belanja (Rp)', t: 'num'),
      const F('from_d', 'Mulai (kosong = langsung)', t: 'date'),
      const F('to_d', 'Sampai (kosong = tanpa batas)', t: 'date'),
      const F('active', 'Aktif', t: 'switch'),
    ], r == null ? null : {...r, 'prod': (r['prod'] as String? ?? '').isEmpty ? all : r['prod']}, (v) async {
      final val = dn(v['val']);
      if ((v['name'] as String).isEmpty || val <= 0) return 'Nama dan nilai diskon wajib diisi.';
      if (v['type'] == 'Persen' && val > 100) return 'Persen maksimal 100.';
      final m = {'name': v['name'], 'type': v['type'], 'val': val, 'prod': v['prod'] == all ? '' : v['prod'], 'min_total': dn(v['min_total']), 'from_d': v['from_d'], 'to_d': v['to_d'], 'active': (v['active'] as bool) ? 1 : 0};
      if (r == null) {
        await db.insert('promos', m);
      } else {
        await db.update('promos', m, where: 'id=?', whereArgs: [r['id']]);
      }
      return null;
    });
  }
}

/* ---------- TRANSAKSI ---------- */
class TransaksiPage extends StatefulWidget {
  const TransaksiPage({super.key});
  @override
  State<TransaksiPage> createState() => _TrxState();
}

class _TrxState extends State<TransaksiPage> {
  String q = '', method = 'Semua';
  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: Row(children: [
          Expanded(child: TextField(onChanged: (v) => setState(() => q = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari no/pelanggan/kasir', isDense: true, border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          DropdownButton<String>(value: method, items: [for (final m in ['Semua', 'Tunai', 'QRIS', 'Transfer bank', 'Debit']) DropdownMenuItem(value: m, child: Text(m))], onChanged: (v) => setState(() => method = v!)),
        ])),
        Expanded(
          child: live(() => db.query('orders', where: role == 'kasir' ? 'uid=?' : null, whereArgs: role == 'kasir' ? [me!['id']] : null, orderBy: 't DESC', limit: 300), (c, List<Rec> l) {
            final s = l.where((o) => (method == 'Semua' || o['method'] == method) && ('${trx(o['id'] as int)} ${o['cname']} ${o['cashier']}').toLowerCase().contains(q.toLowerCase())).toList();
            if (s.isEmpty) return none();
            return ListView(children: [
              for (final o in s)
                ListTile(
                  onTap: () => showReceipt(c, o['id'] as int),
                  title: Text('${trx(o['id'] as int)} • ${rp(o['total'] as int)}', style: TextStyle(decoration: o['status'] == 'Dibatalkan' ? TextDecoration.lineThrough : null)),
                  subtitle: Text('${tgl(o['t'] as int)}\n${o['cashier']} • ${o['method']} • ${o['status'] == 'Dibatalkan' ? 'DIBATALKAN' : 'Berhasil'}'),
                  isThreeLine: true,
                  trailing: role != 'kasir' && o['status'] != 'Dibatalkan' ? TextButton(onPressed: () => voidIt(c, o), child: const Text('Batalkan', style: TextStyle(color: Colors.red))) : null,
                ),
            ]);
          }),
        ),
      ]);

  void voidIt(BuildContext c, Rec o) => form(c, 'Batalkan & refund ${trx(o['id'] as int)}', const [F('reason', 'Alasan (wajib)'), F('pw', 'Password Anda (otorisasi)', t: 'pass')], null, (v) async {
        if ((v['reason'] as String).isEmpty) return 'Alasan wajib diisi.';
        if (hash(v['pw'] as String) != me!['pass']) return 'Password salah.';
        await voidOrder(o['id'] as int, v['reason'] as String);
        return null;
      });
}

/* ---------- LAPORAN ---------- */
class LaporanPage extends StatefulWidget {
  const LaporanPage({super.key});
  @override
  State<LaporanPage> createState() => _LapState();
}

class _LapState extends State<LaporanPage> {
  final per = Per();
  @override
  Widget build(BuildContext context) => live(() => stats(per.range), (c, d) => ListView(padding: const EdgeInsets.all(12), children: [
        perBar(context, per, () => setState(() {})),
        Row(children: [Expanded(child: OutlinedButton.icon(onPressed: export, icon: const Icon(Icons.ios_share), label: const Text('Ekspor CSV (Excel)')))]),
        Row(children: [statCard('Pendapatan', rp(d['rev'])), statCard('Transaksi', '${d['cnt']}')]),
        Row(children: [statCard('Produk terjual', '${dn(d['qty']).round()}'), statCard('HPP bahan', rp(d['cogs']))]),
        Row(children: [statCard('Laba kotor', rp(d['rev'] - d['cogs'])), statCard('Pengeluaran', rp(d['exp']))]),
        Row(children: [statCard('Laba bersih', rp(d['rev'] - d['cogs'] - d['exp']))]),
        head('Produk terlaris'), rows(d['top'], pcs, max: 5),
        head('Produk paling sedikit terjual'), rows((d['top'] as List<Rec>).reversed.toList(), pcs, max: 5),
        head('Per kategori'), rows(d['cat'], money),
        head('Per metode pembayaran'), rows(d['met'], money),
        head('Per kasir'), rows(d['cas'], money),
        head('Riwayat pembatalan'),
        (d['void'] as List<Rec>).isEmpty ? none() : Column(children: [for (final o in d['void'] as List<Rec>) ListTile(dense: true, title: Text('${trx(o['id'] as int)} • ${rp(o['total'] as int)}'), subtitle: Text('${o['void_reason']} • oleh ${o['void_by']}'))]),
      ]));

  Future<void> export() async {
    final r = per.range;
    final os = await db.query('orders', where: 't>=? AND t<?', whereArgs: [r[0], r[1]], orderBy: 't');
    String q(Object? v) => '"${'$v'.replaceAll('"', '""')}"';
    final b = StringBuffer('No,Waktu,Kasir,Pelanggan,Jenis,Metode,Status,Subtotal,Diskon,Pajak,Total\n');
    for (final o in os) {
      b.writeln([trx(o['id'] as int), tgl(o['t'] as int), o['cashier'], o['cname'], o['type'], o['method'], o['status'], o['sub'], o['disc'], o['tax'], o['total']].map(q).join(','));
    }
    await shareFile('laporan-penjualan.csv', b.toString());
  }
}

/* ---------- PENGELUARAN ---------- */
class PengeluaranPage extends StatefulWidget {
  const PengeluaranPage({super.key});
  @override
  State<PengeluaranPage> createState() => _ExpState();
}

class _ExpState extends State<PengeluaranPage> {
  final per = Per();
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => form(context, 'Catat Pengeluaran', [
              const F('name', 'Nama pengeluaran'),
              const F('cat', 'Kategori', t: 'pick', o: ['Pembelian daging', 'Pembelian bumbu', 'Arang', 'Gas', 'Minuman', 'Listrik', 'Air', 'Lainnya']),
              const F('amt', 'Nominal (Rp)', t: 'num'),
              const F('date', 'Tanggal (kosong = hari ini)', t: 'date'),
              const F('kas', 'Dibayar dari kas shift', t: 'switch'),
              const F('note', 'Keterangan / nomor bukti'),
            ], {'kas': 0}, (v) async {
              final a = dn(v['amt']);
              if ((v['name'] as String).isEmpty || a <= 0) return 'Nama dan nominal wajib diisi.';
              final kas = v['kas'] as bool;
              final sh = kas ? await activeShift() : null;
              if (kas && sh == null) return 'Buka shift dahulu untuk pengeluaran dari kas.';
              final ds = (v['date'] as String).isEmpty ? ymd(DateTime.now()) : v['date'] as String;
              await db.insert('expenses', {'name': v['name'], 'cat': v['cat'], 'amt': a, 't': DateTime.parse(ds).add(const Duration(hours: 12)).millisecondsSinceEpoch, 'kas': kas ? 1 : 0, 'shift_id': sh?['id'], 'note': v['note']});
              return null;
            })),
        body: live(() async => db.query('expenses', where: 't>=? AND t<?', whereArgs: per.range, orderBy: 't DESC'), (c, List<Rec> l) => ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 80), children: [
              perBar(context, per, () => setState(() {})),
              Row(children: [statCard('Total pengeluaran', rp(l.fold<double>(0, (a, e) => a + dn(e['amt']))))]),
              if (l.isEmpty) none(),
              for (final e in l) ListTile(title: Text('${e['name']} • ${rp(dn(e['amt']))}'), subtitle: Text('${e['cat']} • ${tgl(e['t'] as int).substring(0, 10)}${e['kas'] == 1 ? ' • kas' : ''}${(e['note'] as String? ?? '').isEmpty ? '' : '\n${e['note']}'}'), trailing: del(c, 'expenses', e['id'])),
            ])),
      );
}

/* ---------- SHIFT ---------- */
class ShiftPage extends StatelessWidget {
  const ShiftPage({super.key});
  @override
  Widget build(BuildContext context) => live(() async {
        final s = await activeShift();
        return {
          's': s,
          'st': s == null ? null : await shiftStats(s),
          'h': await db.query('shifts', where: role == 'kasir' ? 'close_t IS NOT NULL AND uid=?' : 'close_t IS NOT NULL', whereArgs: role == 'kasir' ? [me!['id']] : null, orderBy: 'id DESC', limit: 50),
        };
      }, (c, d) {
        final s = d['s'] as Rec?;
        final st = d['st'] as Map<String, double>?;
        return ListView(padding: const EdgeInsets.all(12), children: [
          if (s == null)
            Card(elevation: 0, shape: RoundedRectangleBorder(side: const BorderSide(color: lineC), borderRadius: BorderRadius.circular(12)), child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              const Text('Belum ada shift aktif.'),
              const SizedBox(height: 10),
              FilledButton(onPressed: () => form(c, 'Buka Shift', const [F('modal', 'Modal awal (Rp)', t: 'num')], null, (v) async {
                    if (await activeShift() != null) return 'Sudah ada shift aktif.';
                    final m = dn(v['modal']);
                    if (m < 0) return 'Modal tidak valid.';
                    await db.insert('shifts', {'uid': me!['id'], 'uname': me!['name'], 'open_t': nowMs(), 'modal': m});
                    return null;
                  }), child: const Text('Buka Shift')),
            ])))
          else
            Card(elevation: 0, shape: RoundedRectangleBorder(side: const BorderSide(color: orange), borderRadius: BorderRadius.circular(12)), child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Shift aktif sejak ${tgl(s['open_t'] as int)}', style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Modal awal: ${rp(dn(s['modal']))}\nPenjualan tunai: ${rp(st!['cash']!)}\nPenjualan non-tunai: ${rp(st['non']!)}\nPengeluaran kas: ${rp(st['exp']!)}'),
              Text('Kas seharusnya: ${rp(st['expected']!)}', style: const TextStyle(fontWeight: FontWeight.bold, color: orange, fontSize: 16)),
              const SizedBox(height: 10),
              FilledButton(onPressed: () => form(c, 'Tutup Shift', const [F('actual', 'Uang kas aktual (Rp)', t: 'num')], null, (v) async {
                    if ((v['actual'] as String).isEmpty) return 'Isi uang kas aktual.';
                    await db.update('shifts', {'close_t': nowMs(), 'actual': dn(v['actual']), 'cash': st['cash'], 'non': st['non'], 'expected': st['expected']}, where: 'id=?', whereArgs: [s['id']]);
                    return null;
                  }), child: const Text('Tutup Shift')),
            ]))),
          head('Laporan shift'),
          if ((d['h'] as List).isEmpty) none(),
          for (final h in d['h'] as List<Rec>)
            ListTile(
              title: Text('${h['uname']} • ${tgl(h['open_t'] as int)}'),
              subtitle: Text('Tutup ${tgl(h['close_t'] as int)}\nModal ${rp(dn(h['modal']))} • Tunai ${rp(dn(h['cash']))} • Non-tunai ${rp(dn(h['non']))}\nSeharusnya ${rp(dn(h['expected']))} • Aktual ${rp(dn(h['actual']))}'),
              isThreeLine: true,
              trailing: Text('Selisih\n${rp(dn(h['actual']) - dn(h['expected']))}', textAlign: TextAlign.right, style: TextStyle(color: (dn(h['actual']) - dn(h['expected'])).abs() < 1 ? Colors.green : Colors.red, fontWeight: FontWeight.bold)),
            ),
        ]);
      });
}

/* ---------- PENGGUNA ---------- */
class PenggunaPage extends StatelessWidget {
  const PenggunaPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: fab(() => edit(context, null)),
        body: live(() => db.query('users', orderBy: 'name'), (c, List<Rec> l) => ListView(children: [
              for (final u in l)
                ListTile(
                  leading: const Icon(Icons.person, color: orange),
                  title: Text(u['name'] as String),
                  subtitle: Text('${u['username']} • ${u['role']}'),
                  onTap: () => edit(c, u),
                  trailing: del(c, 'users', u['id'], msg: 'Hapus pengguna ini?', check: () async {
                    if (u['id'] == me!['id']) return 'Tidak bisa menghapus akun sendiri.';
                    if (u['role'] == 'owner' && l.where((x) => x['role'] == 'owner').length < 2) return 'Minimal harus ada satu owner.';
                    return null;
                  }),
                ),
            ])),
      );
  void edit(BuildContext c, Rec? r) => form(c, r == null ? 'Tambah Pengguna' : 'Edit Pengguna', [
        const F('name', 'Nama'),
        const F('username', 'Username'),
        F('pass', r == null ? 'Password (min. 6 karakter)' : 'Password baru (kosong = tidak diubah)', t: 'pass'),
        const F('role', 'Role', t: 'pick', o: ['owner', 'admin', 'kasir']),
      ], r, (v) async {
        final pw = v['pass'] as String;
        if ((v['name'] as String).isEmpty || (v['username'] as String).isEmpty) return 'Nama dan username wajib diisi.';
        if (r == null && pw.length < 6) return 'Password minimal 6 karakter.';
        if (pw.isNotEmpty && pw.length < 6) return 'Password minimal 6 karakter.';
        final m = <String, Object?>{'name': v['name'], 'username': v['username'], 'role': v['role']};
        if (pw.isNotEmpty) m['pass'] = hash(pw);
        try {
          if (r == null) {
            await db.insert('users', m);
          } else {
            await db.update('users', m, where: 'id=?', whereArgs: [r['id']]);
          }
        } catch (_) {
          return 'Username sudah dipakai.';
        }
        return null;
      });
}

/* ---------- PENGATURAN ---------- */
class PengaturanPage extends StatelessWidget {
  const PengaturanPage({super.key});
  @override
  Widget build(BuildContext context) => live(() async => {'name': await getSet('name'), 'addr': await getSet('addr'), 'phone': await getSet('phone'), 'tax': await getSet('tax', '0')}, (c, d) => ListView(padding: const EdgeInsets.all(12), children: [
        ListTile(title: Text(d['name']!), subtitle: Text('${d['addr']}\n${d['phone']}\nPajak: ${d['tax']}%'), isThreeLine: true, trailing: const Icon(Icons.edit), onTap: () => form(c, 'Data Warung', const [F('name', 'Nama warung'), F('addr', 'Alamat'), F('phone', 'Telepon'), F('tax', 'Pajak (%) — 0 untuk nonaktif', t: 'num')], d, (v) async {
              final t = dn(v['tax']);
              if ((v['name'] as String).isEmpty || t < 0 || t > 100) return 'Data tidak valid.';
              await putSet('name', v['name'] as String);
              await putSet('addr', v['addr'] as String);
              await putSet('phone', v['phone'] as String);
              await putSet('tax', '$t');
              return null;
            })),
        const Divider(),
        ListTile(leading: const Icon(Icons.backup), title: const Text('Backup database'), subtitle: const Text('Kirim file database ke Google Drive/WhatsApp/dll.'), onTap: () => Share.shareXFiles([XFile(dbPath)])),
        ListTile(
          leading: const Icon(Icons.delete_forever, color: Colors.red),
          title: const Text('Hapus data transaksi'),
          subtitle: const Text('Pesanan, shift, pengeluaran, dan riwayat stok. Produk, bahan, dan pengguna tetap.'),
          onTap: () => form(c, 'Hapus data transaksi?', const [F('pw', 'Password owner', t: 'pass')], null, (v) async {
            if (hash(v['pw'] as String) != me!['pass']) return 'Password salah.';
            await db.transaction((tx) async {
              for (final t in ['items', 'orders', 'shifts', 'expenses', 'stock_log']) {
                await tx.delete(t);
              }
            });
            return null;
          }),
        ),
      ]));
}
