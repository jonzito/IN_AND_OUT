import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Lectura y escritura de archivos de Excel (.xlsx). Un .xlsx es un zip con
/// XML adentro: solo se maneja lo que usa el panel (texto, números y fechas),
/// sin fórmulas ni formatos.

/// Filas de la primera hoja, como texto. Lanza [FormatException] si el
/// archivo no es un .xlsx.
List<List<String>> readXlsx(Uint8List bytes) {
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw const FormatException('No es un archivo de Excel (.xlsx)');
  }
  XmlDocument? part(String path) {
    final content = zip.findFile(path)?.readBytes();
    return content == null ? null : XmlDocument.parse(utf8.decode(content));
  }

  final sheet = part(_firstSheetPath(part) ?? 'xl/worksheets/sheet1.xml');
  if (sheet == null) {
    throw const FormatException('No es un archivo de Excel (.xlsx)');
  }
  final shared = [
    for (final si
        in part('xl/sharedStrings.xml')
                ?.findAllElements('si', namespaceUri: '*') ??
            const <XmlElement>[])
      _text(si),
  ];

  final rows = <List<String>>[];
  for (final row in sheet.findAllElements('row', namespaceUri: '*')) {
    final cells = <String>[];
    for (final c in row.findElements('c', namespaceUri: '*')) {
      // Las celdas vacías no vienen: la columna sale de la referencia ("C7").
      final ref = c.getAttribute('r');
      final column = ref == null ? cells.length : _columnIndex(ref);
      while (cells.length < column) {
        cells.add('');
      }
      final v = c.getElement('v', namespaceUri: '*')?.innerText ?? '';
      cells.add(switch (c.getAttribute('t')) {
        's' => shared.elementAtOrNull(int.tryParse(v) ?? -1) ?? '',
        'inlineStr' => _text(c),
        'str' || 'e' || 'b' => v,
        _ => _number(v),
      });
    }
    rows.add(cells);
  }
  return rows;
}

/// Texto de una celda, sin la guía fonética que agrega Excel a veces.
String _text(XmlElement e) => [
  for (final t in e.findAllElements('t', namespaceUri: '*'))
    if (t.parentElement?.name.local != 'rPh') t.innerText,
].join();

/// Un código guardado como número (2241.0) se lee como se ve en Excel.
String _number(String v) {
  final n = double.tryParse(v);
  return n != null && n == n.truncateToDouble() && n.abs() < 1e15
      ? n.toStringAsFixed(0)
      : v;
}

int _columnIndex(String ref) {
  var n = 0;
  for (final u in ref.codeUnits) {
    if (u < 65 || u > 90) break;
    n = n * 26 + u - 64;
  }
  return n == 0 ? 0 : n - 1;
}

String? _firstSheetPath(XmlDocument? Function(String) part) {
  final sheet = part('xl/workbook.xml')
      ?.findAllElements('sheet', namespaceUri: '*')
      .firstOrNull;
  final id = sheet?.attributes
      .where((a) => a.name.local == 'id' && a.name.prefix != null)
      .firstOrNull
      ?.value;
  final target = part('xl/_rels/workbook.xml.rels')
      ?.findAllElements('Relationship', namespaceUri: '*')
      .where((r) => r.getAttribute('Id') == id)
      .firstOrNull
      ?.getAttribute('Target');
  if (target == null) return null;
  return target.startsWith('/') ? target.substring(1) : 'xl/$target';
}

/// Una hoja para [writeXlsx]. La primera fila son los títulos. Cada celda
/// puede ser texto, número, fecha ([DateTime], solo el día) o null.
class XlsxSheet {
  const XlsxSheet(this.name, this.rows);

  final String name;
  final List<List<Object?>> rows;
}

Uint8List writeXlsx(List<XlsxSheet> sheets) {
  final names = _uniqueNames([for (final s in sheets) s.name]);
  final zip = Archive();
  void add(String path, String xml) => zip.addFile(
    ArchiveFile.bytes(
      path,
      utf8.encode(
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$xml',
      ),
    ),
  );
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const rel =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const pkg = 'http://schemas.openxmlformats.org/package/2006';
  const type = 'application/vnd.openxmlformats-officedocument.spreadsheetml';

  add(
    '[Content_Types].xml',
    '<Types xmlns="$pkg/content-types">'
        '<Default Extension="rels" '
        'ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" '
        'ContentType="$type.sheet.main+xml"/>'
        '<Override PartName="/xl/styles.xml" ContentType="$type.styles+xml"/>'
        '${[for (var i = 1; i <= sheets.length; i++) '<Override PartName="/xl/worksheets/sheet$i.xml" '
              'ContentType="$type.worksheet+xml"/>'].join()}'
        '</Types>',
  );
  add(
    '_rels/.rels',
    '<Relationships xmlns="$pkg/relationships">'
        '<Relationship Id="rId1" Type="$rel/officeDocument" '
        'Target="xl/workbook.xml"/></Relationships>',
  );
  add(
    'xl/workbook.xml',
    '<workbook xmlns="$main" xmlns:r="$rel"><sheets>'
        '${[for (final (i, n) in names.indexed) '<sheet name="${_escape(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets></workbook>',
  );
  add(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$pkg/relationships">'
        '${[for (var i = 1; i <= sheets.length; i++) '<Relationship Id="rId$i" Type="$rel/worksheet" '
              'Target="worksheets/sheet$i.xml"/>'].join()}'
        '<Relationship Id="rId${sheets.length + 1}" Type="$rel/styles" '
        'Target="styles.xml"/></Relationships>',
  );
  // Estilos: 0 normal, 1 título (negrita), 2 fecha.
  add(
    'xl/styles.xml',
    '<styleSheet xmlns="$main">'
        '<numFmts count="1">'
        '<numFmt numFmtId="164" formatCode="dd/mm/yyyy"/></numFmts>'
        '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font>'
        '<font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
        '<fills count="2"><fill><patternFill patternType="none"/></fill>'
        '<fill><patternFill patternType="gray125"/></fill></fills>'
        '<borders count="1"><border/></borders>'
        '<cellStyleXfs count="1"><xf/></cellStyleXfs>'
        '<cellXfs count="3"><xf/><xf fontId="1" applyFont="1"/>'
        '<xf numFmtId="164" applyNumberFormat="1"/></cellXfs>'
        '<cellStyles count="1">'
        '<cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
        '</styleSheet>',
  );
  for (final (i, s) in sheets.indexed) {
    add('xl/worksheets/sheet${i + 1}.xml', _sheetXml(s, main));
  }
  return ZipEncoder().encodeBytes(zip);
}

String _sheetXml(XlsxSheet sheet, String namespace) {
  final columns = sheet.rows.isEmpty ? 0 : sheet.rows.first.length;
  final b = StringBuffer('<worksheet xmlns="$namespace">')
    // Los títulos quedan fijos al bajar.
    ..write('<sheetViews><sheetView workbookViewId="0">')
    ..write('<pane ySplit="1" topLeftCell="A2" state="frozen"/>')
    ..write('</sheetView></sheetViews>');
  if (columns > 0) {
    b.write('<cols>');
    for (var c = 0; c < columns; c++) {
      var width = 8;
      for (final row in sheet.rows.take(200)) {
        final v = c < row.length ? row[c] : null;
        final n = v is DateTime ? 11 : '${v ?? ''}'.length + 2;
        if (n > width) width = n;
      }
      b.write(
        '<col min="${c + 1}" max="${c + 1}" '
        'width="${width > 50 ? 50 : width}" customWidth="1"/>',
      );
    }
    b.write('</cols>');
  }
  b.write('<sheetData>');
  for (final (r, row) in sheet.rows.indexed) {
    b.write('<row r="${r + 1}">');
    for (final (c, value) in row.indexed) {
      final ref = '${_columnName(c)}${r + 1}';
      switch (value) {
        case null || '':
          break;
        case final num n:
          b.write('<c r="$ref"><v>$n</v></c>');
        case final DateTime d:
          final days = DateTime.utc(
            d.year,
            d.month,
            d.day,
          ).difference(DateTime.utc(1899, 12, 30)).inDays;
          b.write('<c r="$ref" s="2"><v>$days</v></c>');
        default:
          b.write(
            '<c r="$ref" t="inlineStr"${r == 0 ? ' s="1"' : ''}>'
            '<is><t xml:space="preserve">${_escape('$value')}</t></is></c>',
          );
      }
    }
    b.write('</row>');
  }
  b.write('</sheetData>');
  if (columns > 0 && sheet.rows.length > 1) {
    b.write(
      '<autoFilter ref="A1:${_columnName(columns - 1)}${sheet.rows.length}"/>',
    );
  }
  b.write('</worksheet>');
  return b.toString();
}

String _columnName(int i) =>
    '${i >= 26 ? _columnName(i ~/ 26 - 1) : ''}'
    '${String.fromCharCode(65 + i % 26)}';

String _escape(String s) => s
    // Caracteres que un XML no admite (Excel no abriría el archivo).
    .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// Nombres de hoja que Excel acepta: sin ciertos signos, máximo 31 letras y
/// sin repetir.
List<String> _uniqueNames(List<String> names) {
  final used = <String>{};
  return [
    for (final raw in names)
      () {
        var base = raw.replaceAll(RegExp(r"[\[\]:*?/\\']"), ' ').trim();
        if (base.isEmpty) base = 'Hoja';
        var name = base.length > 31 ? base.substring(0, 31).trim() : base;
        for (var n = 2; !used.add(name.toLowerCase()); n++) {
          final end = ' ($n)';
          final max = 31 - end.length;
          name = '${base.length > max ? base.substring(0, max) : base}$end';
        }
        return name;
      }(),
  ];
}
