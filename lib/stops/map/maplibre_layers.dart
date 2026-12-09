import 'package:maplibre/maplibre.dart' as ml;
import 'package:material_ui/material_ui.dart';

/// Layers whose equality includes both source data and style configuration.
///
/// MapLibre uses layer equality to decide whether to update the GeoJSON source.
/// The layer cache retains these instances while their inputs are unchanged.
final class StablePolylineLayer extends ml.Layer<ml.Feature<ml.LineString>> {
  final String colorProperty;
  final int width;

  const new({
    required List<ml.Feature<ml.LineString>> polylines,
    required this.colorProperty,
    required this.width,
  }) : super(list: polylines);

  @override
  ml.StyleLayer createStyleLayer({
    required String id,
    required String sourceId,
  }) => ml.LineStyleLayer(
    id: id,
    sourceId: sourceId,
    minZoom: minZoom,
    maxZoom: maxZoom,
    color: ml.Expression.get(colorProperty).cast<Color>(),
    opacity: const .literal(1),
    width: .literal(width),
    gapWidth: const .literal(0),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StablePolylineLayer &&
          super == other &&
          colorProperty == other.colorProperty &&
          width == other.width;

  @override
  int get hashCode => Object.hash(super.hashCode, colorProperty, width);
}

final class StableCircleLayer extends ml.Layer<ml.Feature<ml.Point>> {
  final int radius;
  final Color? color;
  final String? colorProperty;

  const new({
    required List<ml.Feature<ml.Point>> points,
    required this.radius,
    this.color,
    this.colorProperty,
    super.minZoom,
    super.maxZoom,
  }) : assert(
         (color == null) != (colorProperty == null),
         'Provide either color or colorProperty',
       ),
       super(list: points);

  @override
  ml.StyleLayer createStyleLayer({
    required String id,
    required String sourceId,
  }) => ml.CircleStyleLayer(
    id: id,
    sourceId: sourceId,
    minZoom: minZoom,
    maxZoom: maxZoom,
    radius: .literal(radius),
    // A literal color keeps its alpha, so the opacity stays at 1.
    color: colorProperty == null
        ? .literal(color!)
        : ml.Expression.get(colorProperty!).cast<Color>(),
    opacity: const .literal(1),
    blur: const .literal(0),
    strokeWidth: const .literal(0),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StableCircleLayer &&
          super == other &&
          radius == other.radius &&
          color == other.color &&
          colorProperty == other.colorProperty;

  @override
  int get hashCode => Object.hash(super.hashCode, radius, color, colorProperty);
}

final class StableMarkerLayer extends ml.Layer<ml.Feature<ml.Point>> {
  final String iconImage;
  final double iconSize;
  final String? bearingProperty;
  final double? visibleFromZoom;

  const new({
    required List<ml.Feature<ml.Point>> points,
    required this.iconImage,
    required this.iconSize,
    this.bearingProperty,
    this.visibleFromZoom,
  }) : super(list: points);

  ml.Expression<num> get iconOpacity => visibleFromZoom == null
      ? const .literal(1.0)
      : ml.Expression.step(.zoom(), const .literal(0.0), {
          visibleFromZoom!: const .literal(1.0),
        });

  @override
  ml.StyleLayer createStyleLayer({
    required String id,
    required String sourceId,
  }) => ml.SymbolStyleLayer(
    id: id,
    sourceId: sourceId,
    minZoom: minZoom,
    maxZoom: maxZoom,
    iconImage: .literal(iconImage),
    iconSize: .literal(iconSize),
    iconRotate: switch (bearingProperty) {
      final property? => ml.Expression.get(property).cast<num>(),
      null => null,
    },
    iconRotationAlignment: bearingProperty == null
        ? null
        : const .literal(ml.IconRotationAlignment.map),
    iconAllowOverlap: const .literal(true),
    iconIgnorePlacement: const .literal(true),
    iconOpacity: iconOpacity,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StableMarkerLayer &&
          super == other &&
          iconImage == other.iconImage &&
          iconSize == other.iconSize &&
          bearingProperty == other.bearingProperty &&
          visibleFromZoom == other.visibleFromZoom;

  @override
  int get hashCode => Object.hash(
    super.hashCode,
    iconImage,
    iconSize,
    bearingProperty,
    visibleFromZoom,
  );
}
