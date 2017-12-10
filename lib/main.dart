import 'package:material_ui/material_ui.dart';
import 'db.dart';
import 'ui.dart';
import 'pages.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await openDb();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SatePOS',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: orange, brightness: Brightness.light).copyWith(primary: orange),
          scaffoldBackgroundColor: Colors.white,
          appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Color(0xFF2B1A14), elevation: 0, scrolledUnderElevation: 0),
        ),
        home: ValueListenableBuilder<bool>(valueListenable: loggedIn, builder: (_, ok, __) => ok ? const Home() : const Login()),
      );
}

/* ---------- LOGIN ---------- */
class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final u = TextEditingController(), pw = TextEditingController();
  bool show = false;
  String err = '';
  Future<void> go() async {
    if (u.text.trim().isEmpty || pw.text.isEmpty) return setState(() => err = 'Username dan password wajib diisi.');
    final r = await db.query('users', where: 'username=? AND pass=?', whereArgs: [u.text.trim(), hash(pw.text)]);
    if (r.isEmpty) return setState(() => err = 'Username atau password salah.');
    me = r.first;
    cart.clear();
    loggedIn.value = true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(children: [
                const Icon(Icons.local_fire_department, size: 56, color: orange),
                const Text('SatePOS', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: orange)),
                const SizedBox(height: 24),
                TextField(controller: u, decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder())),
                const SizedBox(height: 12),
                TextField(controller: pw, obscureText: !show, onSubmitted: (_) => go(), decoration: InputDecoration(labelText: 'Password', border: const OutlineInputBorder(), suffixIcon: IconButton(icon: Icon(show ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => show = !show)))),
                if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(err, style: const TextStyle(color: Colors.red))),
                const SizedBox(height: 16),
                SizedBox(width: double.infinity, child: FilledButton(style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)), onPressed: go, child: const Text('Masuk'))),
                const SizedBox(height: 14),
                const Text('Akun awal: owner/owner123, admin/admin123, kasir/kasir123 — segera ganti password.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            ),
          ),
        ),
      );
}

/* ---------- HOME + MENU ---------- */
class Menu {
  final String t;
  final IconData i;
  final List<String> r;
  final Widget Function() b;
  Menu(this.t, this.i, this.r, this.b);
}

final menus = <Menu>[
  Menu('Dashboard', Icons.dashboard, ['owner', 'admin'], () => const DashboardPage()),
  Menu('Kasir', Icons.point_of_sale, ['owner', 'admin', 'kasir'], () => const KasirPage()),
  Menu('Pesanan', Icons.receipt_long, ['owner', 'admin', 'kasir'], () => const PesananPage()),
  Menu('Produk', Icons.restaurant_menu, ['owner', 'admin'], () => const ProdukPage()),
  Menu('Stok Bahan Baku', Icons.inventory_2, ['owner', 'admin'], () => const StokPage()),
  Menu('Pelanggan', Icons.people, ['owner', 'admin'], () => const PelangganPage()),
  Menu('Promo', Icons.local_offer, ['owner', 'admin'], () => const PromoPage()),
  Menu('Transaksi', Icons.history, ['owner', 'admin', 'kasir'], () => const TransaksiPage()),
  Menu('Laporan', Icons.bar_chart, ['owner', 'admin'], () => const LaporanPage()),
  Menu('Pengeluaran', Icons.payments, ['owner', 'admin'], () => const PengeluaranPage()),
  Menu('Shift Kasir', Icons.access_time, ['owner', 'admin', 'kasir'], () => const ShiftPage()),
  Menu('Pengguna', Icons.manage_accounts, ['owner'], () => const PenggunaPage()),
  Menu('Pengaturan', Icons.settings, ['owner'], () => const PengaturanPage()),
];

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int i = 0;
  @override
  Widget build(BuildContext context) {
    final ms = menus.where((m) => m.r.contains(me!['role'])).toList();
    if (i >= ms.length) i = 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(ms[i].t, style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'out') {
                me = null;
                cart.clear();
                loggedIn.value = false;
              } else {
                form(context, 'Ganti Password', const [F('old', 'Password lama', t: 'pass'), F('nw', 'Password baru (min. 6 karakter)', t: 'pass')], null, (x) async {
                  if (hash(x['old'] as String) != me!['pass']) return 'Password lama salah.';
                  if ((x['nw'] as String).length < 6) return 'Password baru minimal 6 karakter.';
                  await db.update('users', {'pass': hash(x['nw'] as String)}, where: 'id=?', whereArgs: [me!['id']]);
                  me = (await db.query('users', where: 'id=?', whereArgs: [me!['id']])).first;
                  return null;
                });
              }
            },
            itemBuilder: (_) => [PopupMenuItem(enabled: false, child: Text('${me!['name']} (${me!['role']})')), const PopupMenuItem(value: 'pw', child: Text('Ganti password')), const PopupMenuItem(value: 'out', child: Text('Keluar'))],
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(children: [
            const ListTile(title: Text('SatePOS', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: orange))),
            for (final e in ms.asMap().entries)
              ListTile(
                leading: Icon(e.value.i, color: e.key == i ? orange : null),
                title: Text(e.value.t),
                selected: e.key == i,
                selectedTileColor: tint,
                onTap: () {
                  setState(() => i = e.key);
                  Navigator.pop(context);
                },
              ),
          ]),
        ),
      ),
      body: ms[i].b(),
    );
  }
}

/* ---------- KASIR ---------- */
class KasirPage extends StatefulWidget {
  const KasirPage({super.key});
  @override
  State<KasirPage> createState() => _KasirState();
}

class _KasirState extends State<KasirPage> {
  String q = '', cat = 'Semua';
  List<Rec> prods = [];

  List<Rec> get lines => [
        for (final e in cart.entries)
          if (prods.any((x) => x['id'] == e.key)) {...prods.firstWhere((x) => x['id'] == e.key), 'qty': e.value, 'note': cartNote[e.key] ?? ''}
      ];
  int get count => cart.values.fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) => live(
        () async => [await db.query('products', orderBy: 'name'), await db.query('categories', orderBy: 'id')],
        (c, d) {
          prods = d[0];
          final shown = prods.where((x) => (cat == 'Semua' || x['cat'] == cat) && (x['name'] as String).toLowerCase().contains(q.toLowerCase())).toList();
          return Scaffold(
            body: Column(children: [
              Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 4), child: TextField(onChanged: (v) => setState(() => q = v), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari produk...', border: OutlineInputBorder(), isDense: true))),
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
                  for (final n in ['Semua', ...d[1].map((x) => x['name'] as String)]) Padding(padding: const EdgeInsets.all(4), child: ChoiceChip(label: Text(n), selected: cat == n, onSelected: (_) => setState(() => cat = n))),
                ]),
              ),
              Expanded(
                child: shown.isEmpty
                    ? const Center(child: Text('Produk tidak ditemukan.'))
                    : GridView.builder(
                        padding: const EdgeInsets.all(12),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: .85),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final p = shown[i];
                          final on = p['avail'] == 1, id = p['id'] as int, n = cart[id] ?? 0;
                          return InkWell(
                            onTap: on ? () => setState(() => cart[id] = n + 1) : null,
                            child: Opacity(
                              opacity: on ? 1 : .4,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(border: Border.all(color: n > 0 ? orange : lineC, width: n > 0 ? 2 : 1), borderRadius: BorderRadius.circular(12)),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Expanded(child: Stack(fit: StackFit.expand, children: [photoBox(p['photo'] as String?), if (n > 0) Align(alignment: Alignment.topRight, child: CircleAvatar(radius: 12, backgroundColor: orange, child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: 12))))])),
                                  const SizedBox(height: 6),
                                  Text(p['name'] as String, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  Text(on ? rp(p['price'] as int) : 'Habis', style: const TextStyle(color: orange)),
                                ]),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ]),
            bottomNavigationBar: count == 0
                ? null
                : SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.all(14)), onPressed: openCart, icon: const Icon(Icons.shopping_cart), label: Text('$count item • ${rp(subOf(lines))}')))),
          );
        },
      );

  void openCart() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final ls = lines;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Keranjang', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final l in ls)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l['name'] as String),
                      subtitle: Text('${rp(l['price'] as int)}${(l['note'] as String).isEmpty ? '' : '\nCatatan: ${l['note']}'}'),
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        IconButton(icon: const Icon(Icons.edit_note), onPressed: () => form(context, 'Catatan', const [F('n', 'Catatan khusus')], {'n': cartNote[l['id'] as int] ?? ''}, (v) async {
                              cartNote[l['id'] as int] = v['n'] as String;
                              set(() {});
                              return null;
                            })),
                        IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: () {
                          final id = l['id'] as int;
                          setState(() => cart[id]! > 1 ? cart[id] = cart[id]! - 1 : cart.remove(id));
                          set(() {});
                          if (cart.isEmpty) Navigator.pop(c);
                        }),
                        Text('${l['qty']}'),
                        IconButton(icon: const Icon(Icons.add_circle_outline), onPressed: () {
                          setState(() => cart[l['id'] as int] = cart[l['id'] as int]! + 1);
                          set(() {});
                        }),
                      ]),
                    ),
                ]),
              ),
              const Divider(),
              Text('Subtotal ${rp(subOf(ls))}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: orange)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () { setState(() { cart.clear(); cartNote.clear(); }); Navigator.pop(c); }, child: const Text('Kosongkan'))),
                const SizedBox(width: 10),
                Expanded(child: FilledButton(onPressed: () { Navigator.pop(c); pay(); }, child: const Text('Lanjut bayar'))),
              ]),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> pay() async {
    if (await activeShift() == null) {
      if (mounted) snack(context, 'Buka shift terlebih dahulu di menu Shift Kasir');
      return;
    }
    final ls = lines, promos = await eligiblePromos(ls), taxPct = dn(await getSet('tax', '0'));
    Rec? promo;
    String method = 'Tunai', type = 'Dine In';
    final tbl = TextEditingController(), cn = TextEditingController(), cp = TextEditingController(), ref = TextEditingController(), cash = TextEditingController();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        final sub = subOf(ls), disc = discOf(promo, ls), tax = ((sub - disc) * taxPct / 100).round(), t = sub - disc + tax, paid = int.tryParse(cash.text) ?? 0;
        Widget gap(Widget w) => Padding(padding: const EdgeInsets.only(top: 8), child: w);
        return AlertDialog(
          title: Text('Total ${rp(t)}'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Subtotal ${rp(sub)} • Diskon ${rp(disc)} • Pajak ${rp(tax)}', style: const TextStyle(fontSize: 12)),
              if (promos.isNotEmpty)
                gap(DropdownButtonFormField<int?>(
                  initialValue: promo == null ? null : promo!['id'] as int,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Promo'),
                  items: [const DropdownMenuItem<int?>(value: null, child: Text('Tanpa promo')), for (final p in promos) DropdownMenuItem<int?>(value: p['id'] as int, child: Text(p['name'] as String))],
                  onChanged: (v) => set(() => promo = v == null ? null : promos.firstWhere((p) => p['id'] == v)),
                )),
              gap(DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'Jenis pesanan'), items: [for (final x in ['Dine In', 'Take Away', 'Delivery']) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => set(() => type = v!))),
              if (type == 'Dine In') gap(TextField(controller: tbl, decoration: const InputDecoration(labelText: 'No. meja'))),
              gap(TextField(controller: cn, decoration: const InputDecoration(labelText: 'Nama pelanggan (opsional)'))),
              gap(TextField(controller: cp, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telepon (opsional)'))),
              gap(DropdownButtonFormField<String>(initialValue: method, decoration: const InputDecoration(labelText: 'Metode pembayaran'), items: [for (final x in ['Tunai', 'QRIS', 'Transfer bank', 'Debit']) DropdownMenuItem(value: x, child: Text(x))], onChanged: (v) => set(() => method = v!))),
              if (method == 'Tunai') gap(TextField(controller: cash, keyboardType: TextInputType.number, onChanged: (_) => set(() {}), decoration: const InputDecoration(labelText: 'Uang diterima (Rp)'))),
              if (method == 'Tunai') gap(Text(paid < t ? 'Kurang ${rp(t - paid)}' : 'Kembalian ${rp(paid - t)}', style: TextStyle(fontWeight: FontWeight.bold, color: paid < t ? Colors.red : null))),
              if (method != 'Tunai') gap(TextField(controller: ref, decoration: const InputDecoration(labelText: 'Referensi pembayaran (opsional)'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
            FilledButton(
              onPressed: () async {
                if (type == 'Dine In' && tbl.text.trim().isEmpty) return snack(context, 'Isi nomor meja');
                if (method == 'Tunai' && paid < t) return snack(context, 'Uang yang dibayarkan kurang');
                try {
                  final oid = await checkout(lines: ls, method: method, ref: ref.text.trim(), paid: method == 'Tunai' ? paid : t, type: type, tbl: type == 'Dine In' ? tbl.text.trim() : '', cname: cn.text.trim(), cphone: cp.text.trim(), promo: promo == null ? '' : promo!['name'] as String, disc: disc, tax: tax);
                  cart.clear();
                  cartNote.clear();
                  tick.value++;
                  if (c.mounted) Navigator.pop(c);
                  if (mounted) showReceipt(context, oid);
                } catch (e) {
                  if (mounted) snack(context, '$e');
                }
              },
              child: const Text('Konfirmasi'),
            ),
          ],
        );
      }),
    );
  }
}
