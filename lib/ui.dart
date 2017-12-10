import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'db.dart';

const orange = Color(0xFFE8431F);
const orange2 = Color(0xFFFF7A1A);
const tint = Color(0xFFFFF3EE);
const lineC = Color(0xFFF3DCD3);

void snack(BuildContext c, String m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m)));

Widget live<T>(Future<T> Function() f, Widget Function(BuildContext, T) b) => ValueListenableBuilder<int>(
      valueListenable: tick,
      builder: (_, __, ___) => FutureBuilder<T>(
        future: f(),
        builder: (c, s) {
          if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(16), child: Text('${s.error}')));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return b(c, s.data as T);
        },
      ),
    );

Widget photoBox(String? path, {double? size}) {
  final ok = path != null && path.isNotEmpty && File(path).existsSync();
  return ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: ok
        ? Image.file(File(path), width: size ?? double.infinity, height: size, fit: BoxFit.cover)
        : Container(width: size ?? double.infinity, height: size, color: tint, child: const Icon(Icons.restaurant, color: orange)),
  );
}

Widget statCard(String t, String v) => Expanded(
      child: Container(
        margin: const EdgeInsets.all(3),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(t, style: const TextStyle(fontSize: 12)), Text(v, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: orange))]),
      ),
    );

Widget head(String t) => Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 4), child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)));
Widget none() => const Padding(padding: EdgeInsets.all(14), child: Text('Belum ada data.', style: TextStyle(color: Colors.grey)));

Future<bool> confirm(BuildContext c, String msg) async {
  final r = await showDialog<bool>(
    context: c,
    builder: (x) => AlertDialog(content: Text(msg), actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Ya'))]),
  );
  return r ?? false;
}

// ---- periode laporan ----
class Per {
  int k = 0;
  DateTimeRange? r;
  List<int> get range {
    final n = DateTime.now(), d = DateTime(n.year, n.month, n.day);
    const D = Duration(days: 1);
    int ms(DateTime x) => x.millisecondsSinceEpoch;
    switch (k) {
      case 0: return [ms(d), ms(d.add(D))];
      case 1: return [ms(d.subtract(D)), ms(d)];
      case 2: return [ms(d.subtract(Duration(days: (d.weekday + 6) % 7))), ms(d.add(D))];
      case 3: return [ms(DateTime(n.year, n.month, 1)), ms(d.add(D))];
      default:
        final x = r;
        return x == null ? [0, ms(d.add(D))] : [ms(x.start), ms(x.end.add(D))];
    }
  }
}

Widget perBar(BuildContext c, Per p, VoidCallback re) => Wrap(spacing: 6, children: [
      for (final e in ['Hari ini', 'Kemarin', 'Minggu ini', 'Bulan ini', 'Khusus'].asMap().entries)
        ChoiceChip(
          label: Text(e.value),
          selected: p.k == e.key,
          onSelected: (_) async {
            if (e.key == 4) {
              final r = await showDateRangePicker(context: c, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (r == null) return;
              p.r = r;
            }
            p.k = e.key;
            re();
          },
        ),
    ]);

// ---- form generik (dipakai semua halaman CRUD) ----
class F {
  final String k, l, t; // t: text, num, pass, date, pick, switch, photo
  final List<String> o;
  const F(this.k, this.l, {this.t = 'text', this.o = const []});
}

Future<void> form(BuildContext ctx, String title, List<F> fs, Rec? init, Future<String?> Function(Map<String, Object?> v) save) async {
  final v = <String, Object?>{};
  final ct = <String, TextEditingController>{};
  for (final f in fs) {
    final iv = init?[f.k];
    if (f.t == 'switch') {
      v[f.k] = (iv ?? 1) == 1;
    } else if (f.t == 'pick') {
      v[f.k] = (iv != null && f.o.contains('$iv')) ? '$iv' : (f.o.isNotEmpty ? f.o.first : '');
    } else if (f.t == 'photo') {
      v[f.k] = iv;
    } else {
      ct[f.k] = TextEditingController(text: (iv == null || f.t == 'pass') ? '' : '$iv');
    }
  }
  String err = '';
  await showDialog(
    context: ctx,
    builder: (c) => StatefulBuilder(builder: (c, set) {
      Widget field(F f) {
        if (f.t == 'switch') return SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(f.l), value: v[f.k] as bool, onChanged: (x) => set(() => v[f.k] = x));
        if (f.t == 'pick') {
          return DropdownButtonFormField<String>(
            initialValue: v[f.k] as String,
            isExpanded: true,
            decoration: InputDecoration(labelText: f.l, border: const OutlineInputBorder()),
            items: [for (final o in f.o) DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis))],
            onChanged: (x) => set(() => v[f.k] = x),
          );
        }
        if (f.t == 'photo') {
          return GestureDetector(
            onTap: () async {
              final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 800, imageQuality: 80);
              if (x == null) return;
              final dir = await getApplicationDocumentsDirectory();
              final dest = p.join(dir.path, 'p_${nowMs()}${p.extension(x.path)}');
              await File(x.path).copy(dest);
              set(() => v[f.k] = dest);
            },
            child: SizedBox(
              height: 120,
              width: double.infinity,
              child: Stack(fit: StackFit.expand, children: [
                photoBox(v[f.k] as String?),
                const Align(alignment: Alignment.bottomRight, child: Padding(padding: EdgeInsets.all(6), child: CircleAvatar(radius: 16, backgroundColor: orange, child: Icon(Icons.photo_camera, size: 16, color: Colors.white)))),
              ]),
            ),
          );
        }
        return TextField(
          controller: ct[f.k],
          obscureText: f.t == 'pass',
          readOnly: f.t == 'date',
          keyboardType: f.t == 'num' ? const TextInputType.numberWithOptions(decimal: true) : null,
          decoration: InputDecoration(labelText: f.l, border: const OutlineInputBorder()),
          onTap: f.t == 'date'
              ? () async {
                  final d = await showDatePicker(context: c, initialDate: DateTime.now(), firstDate: DateTime(2020), lastDate: DateTime(2100));
                  if (d != null) ct[f.k]!.text = ymd(d);
                }
              : null,
        );
      }

      return AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final f in fs) Padding(padding: const EdgeInsets.only(top: 8), child: field(f)),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(err, style: const TextStyle(color: Colors.red))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Batal')),
          FilledButton(
            onPressed: () async {
              for (final k in ct.keys) {
                v[k] = ct[k]!.text.trim();
              }
              final e = await save(v);
              if (e != null) {
                set(() => err = e);
                return;
              }
              tick.value++;
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Simpan'),
          ),
        ],
      );
    }),
  );
}

// ---- struk ----
Future<String> receiptText(int oid) async {
  final o = (await db.query('orders', where: 'id=?', whereArgs: [oid])).first;
  final its = await db.query('items', where: 'oid=?', whereArgs: [oid]);
  final tbl = o['tbl'] as String? ?? '';
  const ln = '--------------------------------';
  final b = StringBuffer('${(await getSet('name')).toUpperCase()}\n${await getSet('addr')}\n${await getSet('phone')}\n$ln\nNo. Transaksi: ${trx(oid)}\nTanggal: ${tgl(o['t'] as int)}\nKasir: ${o['cashier']}\n${o['type']}${tbl.isEmpty ? '' : ' - Meja $tbl'}\n$ln\n');
  for (final i in its) {
    final n = (i['note'] as String?) ?? '';
    b.writeln('${i['name']} x${i['qty']}\n    ${rp((i['price'] as int) * (i['qty'] as int))}${n.isEmpty ? '' : '  ($n)'}');
  }
  b.writeln(ln);
  b.writeln('Subtotal: ${rp(o['sub'] as int)}');
  b.writeln('Diskon: ${rp(o['disc'] as int)}${(o['promo'] as String? ?? '').isEmpty ? '' : ' (${o['promo']})'}');
  if ((o['tax'] as int) > 0) b.writeln('Pajak: ${rp(o['tax'] as int)}');
  b.writeln('TOTAL: ${rp(o['total'] as int)}');
  b.writeln('${o['method']}: ${rp(o['paid'] as int)}');
  b.writeln('Kembalian: ${rp((o['paid'] as int) - (o['total'] as int))}');
  if (o['status'] == 'Dibatalkan') b.writeln('*** DIBATALKAN: ${o['void_reason']} ***');
  b.write('$ln\nTerima kasih telah berkunjung!\nSelamat menikmati hidangan.');
  return b.toString();
}

Future<void> showReceipt(BuildContext c, int oid) async {
  final txt = await receiptText(oid);
  if (!c.mounted) return;
  showDialog(
    context: c,
    builder: (x) => AlertDialog(
      title: Text('Struk ${trx(oid)}'),
      content: SingleChildScrollView(child: SelectableText(txt, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5))),
      actions: [
        TextButton(onPressed: () => Share.share(txt, subject: 'Struk ${trx(oid)}'), child: const Text('Bagikan / Cetak')),
        TextButton(onPressed: () => Navigator.pop(x), child: const Text('Tutup')),
      ],
    ),
  );
}

Future<void> shareFile(String name, String content) async {
  final dir = await getTemporaryDirectory();
  final f = File(p.join(dir.path, name));
  await f.writeAsString('\uFEFF$content');
  await Share.shareXFiles([XFile(f.path)]);
}
