import '../collections.dart';
import '../geo.dart';

/// Datos de una foto de visita (colección `photos`). La imagen va aparte
/// (en el celular, un archivo; en Firestore, el campo `jpg` en base64).
///
/// Se guardan tres horas para validar a "los sabidos":
/// - [capturedAt]: hora del celular cuando la cámara entregó la foto.
/// - [exifAt]: hora que la cámara grabó dentro de la foto (si la trae).
/// - `sentAt` / `receivedAt`: hora del celular al enviar y hora del
///   servidor al recibir (las pone el módulo `sync`). Si difieren mucho,
///   el celular tiene la hora cambiada.
class VisitPhoto {
  const VisitPhoto({
    required this.id,
    required this.visitId,
    required this.sellerId,
    required this.placeId,
    required this.kind,
    required this.capturedAt,
    this.exifAt,
    this.fix,
    this.width,
    this.height,
    this.bytes,
  });

  final String id;
  final String visitId;
  final String sellerId;
  final String placeId;
  final PhotoKind kind;
  final DateTime capturedAt;
  final DateTime? exifAt;

  /// Ubicación al tomar la foto (null si el GPS no respondió a tiempo).
  final GeoFix? fix;
  final int? width;
  final int? height;

  /// Tamaño del JPG comprimido.
  final int? bytes;

  /// Id del documento: `<visita>_<before|after>_<n>` (n desde 1).
  static String idFor(String visitId, PhotoKind kind, int n) =>
      '${visitId}_${kind.name}_$n';

  VisitPhoto withId(String newId) => VisitPhoto(
    id: newId,
    visitId: visitId,
    sellerId: sellerId,
    placeId: placeId,
    kind: kind,
    capturedAt: capturedAt,
    exifAt: exifAt,
    fix: fix,
    width: width,
    height: height,
    bytes: bytes,
  );

  Map<String, Object?> toMap() => {
    'sellerId': sellerId,
    'visitId': visitId,
    'placeId': placeId,
    'kind': kind.name,
    'capturedAt': capturedAt.toUtc().toIso8601String(),
    if (exifAt != null) 'exifAt': exifAt!.toUtc().toIso8601String(),
    if (fix != null) ...fix!.toMap(),
    if (width != null) 'w': width,
    if (height != null) 'h': height,
    if (bytes != null) 'bytes': bytes,
  };

  factory VisitPhoto.fromMap(String id, Map<String, Object?> m) {
    final captured = DateTime.parse(m['capturedAt'] as String);
    return VisitPhoto(
      id: id,
      visitId: m['visitId'] as String,
      sellerId: m['sellerId'] as String,
      placeId: m['placeId'] as String,
      kind: PhotoKind.values.byName(m['kind'] as String),
      capturedAt: captured,
      exifAt: m['exifAt'] == null
          ? null
          : DateTime.parse(m['exifAt'] as String),
      fix: GeoFix.fromMap(m, captured),
      width: (m['w'] as num?)?.toInt(),
      height: (m['h'] as num?)?.toInt(),
      bytes: (m['bytes'] as num?)?.toInt(),
    );
  }
}
