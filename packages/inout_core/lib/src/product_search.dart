import 'dart:math';

import 'models/product.dart';

/// Texto listo para comparar: minúsculas, sin tildes ni signos, y con los
/// números separados de las letras ("250ML" y "250 ml" quedan iguales).
String normalizeText(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    b.write(_plain[ch] ?? ch);
  }
  return b
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAllMapped(
        RegExp(r'([a-z])(?=[0-9])|([0-9])(?=[a-z])'),
        (m) => '${m[0]} ',
      )
      .trim();
}

const _plain = {
  'á': 'a',
  'à': 'a',
  'ä': 'a',
  'â': 'a',
  'é': 'e',
  'è': 'e',
  'ë': 'e',
  'ê': 'e',
  'í': 'i',
  'ì': 'i',
  'ï': 'i',
  'î': 'i',
  'ó': 'o',
  'ò': 'o',
  'ö': 'o',
  'ô': 'o',
  'ú': 'u',
  'ù': 'u',
  'ü': 'u',
  'û': 'u',
  'ñ': 'n',
};

/// Cómo suena una palabra en español, para que "champu" encuentre "SHAMPOO" y
/// "valsamo", "BALSAMO".
String _sound(String w) => w
    .replaceAll(RegExp('ch|sh'), 'x')
    .replaceAll('oo', 'u')
    .replaceAll('ph', 'f')
    .replaceAll('ll', 'y')
    .replaceAll('h', '')
    .replaceAll('v', 'b')
    .replaceAllMapped(RegExp('[cz](?=[ei])'), (_) => 's')
    .replaceAll('z', 's')
    .replaceAll(RegExp('qu|c|q'), 'k')
    .replaceAllMapped(RegExp(r'([a-z])\1+'), (m) => m[1]!);

/// Búsqueda aproximada de productos por código o nombre: no hace falta
/// escribir la palabra completa, en orden ni sin errores ("champu manzanila"
/// encuentra "SHAMPOO MANZANILLA").
///
/// Se arma una vez con la lista y se consulta en cada letra: es solo memoria
/// y cuentas cortas, sin internet.
class ProductSearch {
  ProductSearch(Iterable<Product> products)
    : _entries = [for (final p in products) _Entry(p)];

  final List<_Entry> _entries;

  /// Los [limit] productos más parecidos a [text], el mejor primero.
  List<Product> find(String text, {int limit = 20}) {
    final query = normalizeText(text);
    if (query.isEmpty) return const [];
    final words = query.split(' ');
    final joined = query.replaceAll(' ', '');
    final found = <(double, _Entry)>[];
    for (final e in _entries) {
      final score = max(e.codeScore(joined), e.nameScore(words, joined));
      if (score >= _minScore) found.add((score, e));
    }
    found.sort((a, b) {
      final byScore = b.$1.compareTo(a.$1);
      if (byScore != 0) return byScore;
      final byLength = a.$2.name.length.compareTo(b.$2.name.length);
      if (byLength != 0) return byLength;
      final byName = a.$2.name.compareTo(b.$2.name);
      if (byName != 0) return byName;
      final byCode = a.$2.code.length.compareTo(b.$2.code.length);
      return byCode != 0 ? byCode : a.$2.code.compareTo(b.$2.code);
    });
    return [for (final (_, e) in found.take(limit)) e.product];
  }

  static const _minScore = 0.6;
}

class _Entry {
  _Entry(this.product)
    : code = normalizeText(product.code).replaceAll(' ', ''),
      name = normalizeText(product.name).replaceAll(' ', ''),
      words = {
        ...normalizeText(product.name).split(' '),
        ...normalizeText(product.code).split(' '),
      }.where((w) => w.isNotEmpty).toList();

  final Product product;
  final String code;
  final String name;
  final List<String> words;

  double codeScore(String q) {
    if (code == q) return 2;
    if (code.startsWith(q)) return 1.5 - (code.length - q.length) * 0.01;
    return q.length >= 3 && code.contains(q) ? 0.7 : 0;
  }

  /// Promedio de lo bien que aparece cada palabra buscada; las palabras
  /// largas pesan más.
  double nameScore(List<String> query, String joined) {
    var sum = 0.0;
    var weight = 0;
    for (final q in query) {
      var best = 0.0;
      for (final w in words) {
        best = max(best, _similarity(q, w));
        if (best == 1) break;
      }
      sum += best * q.length;
      weight += q.length;
    }
    final byWords = sum / weight;
    // "tipack" o "flow pack" contra "FLOWPACK": sin espacios.
    return joined.length >= 5 && name.contains(joined)
        ? max(byWords, 0.9)
        : byWords;
  }

  static final _number = RegExp(r'^[0-9]+$');

  static double _similarity(String q, String w) {
    final written = _alike(q, w);
    if (written >= 0.9 || q.length < 4 || _number.hasMatch(q)) return written;
    return max(written, 0.95 * _alike(_sound(q), _sound(w)));
  }

  static double _alike(String q, String w) {
    if (q == w) return 1;
    if (w.startsWith(q)) return 0.92;
    // En un número, otra cifra es otra presentación: no se adivina.
    if (_number.hasMatch(q) || _number.hasMatch(w)) return 0;
    if (q.length >= 3 && w.contains(q)) return 0.8;
    final allowed = q.length < 4
        ? 0
        : q.length < 6
        ? 1
        : q.length < 10
        ? 2
        : 3;
    if (allowed == 0) return 0;
    var d = w.length - q.length > allowed ? allowed + 1 : editDistance(q, w);
    // A medio escribir: se compara con el comienzo de la palabra.
    if (d > allowed && w.length > q.length) {
      d = editDistance(q, w.substring(0, q.length));
    }
    return d > allowed ? 0 : 0.9 * (1 - d / (q.length + 1));
  }
}

/// Letras que hay que cambiar, agregar, quitar o intercambiar para pasar de
/// [a] a [b].
int editDistance(String a, String b) {
  var older = List<int>.filled(b.length + 1, 0);
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final same = a[i - 1] == b[j - 1];
      row[j] = min(min(row[j - 1], prev[j]) + 1, prev[j - 1] + (same ? 0 : 1));
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
        row[j] = min(row[j], older[j - 2] + 1);
      }
    }
    older = prev;
    prev = row;
  }
  return prev[b.length];
}
