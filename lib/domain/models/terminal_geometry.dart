/// Size of a terminal, in cells and (optionally) pixels.
///
/// Value equality is load-bearing, not cosmetic: the resize debounce in
/// [DefaultTerminalSession] drops duplicate geometries, and without `==` every
/// layout pass produces a distinct object so the dedupe would never fire.
final class TerminalGeometry {
  const TerminalGeometry({
    required this.columns,
    required this.rows,
    this.pixelWidth = 0,
    this.pixelHeight = 0,
  });

  final int columns;
  final int rows;
  final int pixelWidth;
  final int pixelHeight;

  @override
  bool operator ==(Object other) =>
      other is TerminalGeometry &&
      other.columns == columns &&
      other.rows == rows &&
      other.pixelWidth == pixelWidth &&
      other.pixelHeight == pixelHeight;

  @override
  int get hashCode => Object.hash(columns, rows, pixelWidth, pixelHeight);

  @override
  String toString() => 'TerminalGeometry(${columns}x$rows)';
}
