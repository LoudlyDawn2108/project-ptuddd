import 'dart:ui' show Offset, Path, Size;

/// Make Me a Hanzi design grid dimension (1024 x 1024, Y-up with baseline 900).
const double kHanziDesignSize = 1024.0;

/// Baseline Y offset specified by Make Me a Hanzi (`Offset(x, 900 - y)`).
const double kHanziBaselineY = 900.0;

final RegExp _svgTokenPattern = RegExp(
  r'[MmLlQqCcZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
);

/// Converts a raw Make Me a Hanzi coordinate `(x, y)` (Y-up) into screen
/// coordinates scaled to [targetSize].
Offset hanziToScreenOffset(
  Offset raw, {
  Size targetSize = const Size(kHanziDesignSize, kHanziDesignSize),
}) {
  final sx = targetSize.width / kHanziDesignSize;
  final sy = targetSize.height / kHanziDesignSize;
  return Offset(raw.dx * sx, (kHanziBaselineY - raw.dy) * sy);
}

/// Scales a normalized 1024x1024 screen-space [Offset] to [targetSize].
Offset scaleHanziScreenOffset(Offset normalized, Size targetSize) {
  return Offset(
    normalized.dx * (targetSize.width / kHanziDesignSize),
    normalized.dy * (targetSize.height / kHanziDesignSize),
  );
}

/// Converts a local canvas pointer [Offset] into normalized 1024x1024 screen space.
Offset toNormalizedHanziOffset(Offset local, Size canvasSize) {
  if (canvasSize.width <= 0 || canvasSize.height <= 0) return Offset.zero;
  return Offset(
    (local.dx / canvasSize.width * kHanziDesignSize).clamp(0.0, kHanziDesignSize),
    (local.dy / canvasSize.height * kHanziDesignSize).clamp(0.0, kHanziDesignSize),
  );
}

/// Parses a Make Me a Hanzi SVG path string (`M`, `L`, `Q`, `C`, `Z` and
/// their relative lowercase counterparts) into a Flutter [Path], applying
/// `Offset(x, 900 - y)` and scaling to [targetSize].
Path parseHanziSvgPath(
  String svgPath, {
  Size targetSize = const Size(kHanziDesignSize, kHanziDesignSize),
}) {
  final path = Path();
  if (svgPath.trim().isEmpty) return path;

  final tokens = [
    for (final match in _svgTokenPattern.allMatches(svgPath)) match.group(0)!,
  ];

  Offset toCanvas(Offset raw) =>
      hanziToScreenOffset(raw, targetSize: targetSize);

  var currentRaw = Offset.zero;
  var subpathStartRaw = Offset.zero;
  String? currentCmd;
  var index = 0;

  bool hasNextNumber() {
    if (index >= tokens.length) return false;
    final token = tokens[index];
    return !_isCommand(token);
  }

  double nextNumber() {
    if (index >= tokens.length || _isCommand(tokens[index])) {
      throw FormatException('Expected coordinate number at token $index in "$svgPath"');
    }
    return double.parse(tokens[index++]);
  }

  while (index < tokens.length) {
    final token = tokens[index];
    if (_isCommand(token)) {
      currentCmd = token;
      index++;
      if (currentCmd == 'Z' || currentCmd == 'z') {
        path.close();
        currentRaw = subpathStartRaw;
        continue;
      }
    } else if (currentCmd == null) {
      throw FormatException('SVG path must start with a command: "$svgPath"');
    }

    switch (currentCmd) {
      case 'M':
      case 'm':
        final relative = currentCmd == 'm';
        final x = nextNumber();
        final y = nextNumber();
        currentRaw = relative ? currentRaw + Offset(x, y) : Offset(x, y);
        subpathStartRaw = currentRaw;
        final p = toCanvas(currentRaw);
        path.moveTo(p.dx, p.dy);
        // Subsequent coordinate pairs after M/m are treated as implicit L/l.
        currentCmd = relative ? 'l' : 'L';
        while (hasNextNumber()) {
          final lx = nextNumber();
          final ly = nextNumber();
          currentRaw = relative ? currentRaw + Offset(lx, ly) : Offset(lx, ly);
          final lp = toCanvas(currentRaw);
          path.lineTo(lp.dx, lp.dy);
        }
      case 'L':
      case 'l':
        final relative = currentCmd == 'l';
        do {
          final x = nextNumber();
          final y = nextNumber();
          currentRaw = relative ? currentRaw + Offset(x, y) : Offset(x, y);
          final p = toCanvas(currentRaw);
          path.lineTo(p.dx, p.dy);
        } while (hasNextNumber());
      case 'Q':
      case 'q':
        final relative = currentCmd == 'q';
        do {
          final cx = nextNumber();
          final cy = nextNumber();
          final x = nextNumber();
          final y = nextNumber();
          final ctrlRaw = relative ? currentRaw + Offset(cx, cy) : Offset(cx, cy);
          currentRaw = relative ? currentRaw + Offset(x, y) : Offset(x, y);
          final ctrl = toCanvas(ctrlRaw);
          final end = toCanvas(currentRaw);
          path.quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
        } while (hasNextNumber());
      case 'C':
      case 'c':
        final relative = currentCmd == 'c';
        do {
          final c1x = nextNumber();
          final c1y = nextNumber();
          final c2x = nextNumber();
          final c2y = nextNumber();
          final x = nextNumber();
          final y = nextNumber();
          final c1Raw = relative ? currentRaw + Offset(c1x, c1y) : Offset(c1x, c1y);
          final c2Raw = relative ? currentRaw + Offset(c2x, c2y) : Offset(c2x, c2y);
          currentRaw = relative ? currentRaw + Offset(x, y) : Offset(x, y);
          final c1 = toCanvas(c1Raw);
          final c2 = toCanvas(c2Raw);
          final end = toCanvas(currentRaw);
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
        } while (hasNextNumber());
      case 'Z':
      case 'z':
        path.close();
        currentRaw = subpathStartRaw;
      default:
        throw FormatException('Unsupported SVG path command "$currentCmd"');
    }
  }

  return path;
}

bool _isCommand(String token) =>
    token.length == 1 && 'MmLlQqCcZz'.contains(token);
