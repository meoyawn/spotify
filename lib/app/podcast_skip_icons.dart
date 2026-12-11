import 'package:flutter/widgets.dart';

/// Original 16px podcast seek glyphs from the 1.3.9.2055 xpui.spa bundle
/// (4723.js modules 41313 "skip back 15" and 58389 "skip forward 15", used by
/// the now-playing bar's control-button-seek-back-15/seek-forward-15).
const podcastSkipBack15 = <String>[
    r'M2.464 4.5h1.473a.75.75 0 0 1 0 1.5H0V2.063a.75.75 0 0 1 1.5 0v1.27a8.25 8.25 0 1 1 10.539 12.554.75.75 0 0 1-.828-1.25A6.75 6.75 0 1 0 2.464 4.5',
    r'M0 10.347V9.291q1.045-.077 1.507-.385.473-.308.583-.913h1.32v7.81H1.903v-5.456zm7.322 5.643q-.814 0-1.463-.297a2.46 2.46 0 0 1-1.023-.869q-.375-.583-.396-1.386h1.518q.01.363.176.638.165.274.45.43.287.153.66.153.385 0 .672-.176.297-.176.45-.495.165-.319.166-.726 0-.407-.165-.715a1.14 1.14 0 0 0-.451-.495 1.25 1.25 0 0 0-.671-.176q-.43 0-.748.21a1.23 1.23 0 0 0-.462.516H4.56L5 7.993h4.642V9.39H6.207l-.211 2.134q.086-.162.237-.319a1.8 1.8 0 0 1 .616-.407q.373-.154.814-.154.681 0 1.22.308.55.309.859.88.308.572.308 1.331 0 .792-.33 1.441-.33.639-.957 1.012-.616.375-1.441.374',
];
const podcastSkipForward15 = <String>[
    r'M13.536 4.488h-1.473a.75.75 0 1 0 0 1.5H16V2.051a.75.75 0 0 0-1.5 0v1.27A8.25 8.25 0 1 0 3.962 15.876a.75.75 0 0 0 .826-1.252 6.75 6.75 0 1 1 8.747-10.136Z',
    r'M11.81 15.681q.65.297 1.464.297.825 0 1.44-.374.628-.374.958-1.012.33-.649.33-1.44 0-.76-.308-1.332a2.16 2.16 0 0 0-.858-.88 2.4 2.4 0 0 0-1.221-.308q-.44 0-.814.154a1.8 1.8 0 0 0-.616.407q-.15.157-.237.319l.211-2.134h3.436V7.981h-4.642l-.44 4.61h1.474a1.24 1.24 0 0 1 .462-.518q.318-.21.748-.209.384 0 .67.176.298.177.452.495.165.309.165.715 0 .408-.165.726a1.14 1.14 0 0 1-.451.495 1.25 1.25 0 0 1-.671.176q-.375 0-.66-.154a1.16 1.16 0 0 1-.451-.429 1.3 1.3 0 0 1-.176-.638h-1.518q.021.804.396 1.386a2.46 2.46 0 0 0 1.023.87Zm-5.858-5.346V9.28q1.045-.077 1.507-.385.473-.308.583-.913h1.32v7.81H7.855v-5.456z',
];

/// Renders 16x16 SVG path data (M L H V Q C A Z, absolute and relative).
class SvgPathIcon extends StatelessWidget {
  const SvgPathIcon(this.paths, {super.key, this.size = 16, this.color});
  final List<String> paths;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(
    painter: _SvgPathPainter(paths, color ?? IconTheme.of(context).color ?? const Color(0xffffffff))));
}

class _SvgPathPainter extends CustomPainter {
  _SvgPathPainter(this.paths, this.color);
  final List<String> paths;
  final Color color;
  static final _cache = <String, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 16, size.height / 16);
    final paint = Paint()..color = color;
    for (final data in paths) { canvas.drawPath(_cache.putIfAbsent(data, () => parseSvgPath(data)), paint); }
  }

  @override
  bool shouldRepaint(_SvgPathPainter old) => old.color != color || !identical(old.paths, paths);
}

Path parseSvgPath(String data) {
  final tokens = RegExp(r'[MmLlHhVvQqCcAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?').allMatches(data)
    .map((m) => m[0]!).toList();
  final path = Path();
  var index = 0;
  var command = 'M';
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  bool isCommand(String token) => RegExp(r'^[A-Za-z]$').hasMatch(token);
  double number() => double.parse(tokens[index++]);
  bool flag() {
    // Arc flags may be packed without separators ("011"); split one digit.
    final token = tokens[index];
    if (token.length > 1 && (token[0] == '0' || token[0] == '1') && token[1] != '.') {
      tokens[index] = token.substring(1);
      return token[0] == '1';
    }
    index++;
    return token == '1';
  }
  while (index < tokens.length) {
    if (isCommand(tokens[index])) command = tokens[index++];
    final relative = command == command.toLowerCase();
    final dx = relative ? x : 0.0, dy = relative ? y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        x = dx + number(); y = dy + number(); startX = x; startY = y;
        path.moveTo(x, y);
        command = relative ? 'l' : 'L';
      case 'L':
        x = dx + number(); y = dy + number(); path.lineTo(x, y);
      case 'H':
        x = dx + number(); path.lineTo(x, y);
      case 'V':
        y = dy + number(); path.lineTo(x, y);
      case 'Q':
        final x1 = dx + number(), y1 = dy + number();
        x = dx + number(); y = dy + number();
        path.quadraticBezierTo(x1, y1, x, y);
      case 'C':
        final x1 = dx + number(), y1 = dy + number(), x2 = dx + number(), y2 = dy + number();
        x = dx + number(); y = dy + number();
        path.cubicTo(x1, y1, x2, y2, x, y);
      case 'A':
        final rx = number(), ry = number(), rotation = number();
        final large = flag(), sweep = flag();
        x = dx + number(); y = dy + number();
        path.arcToPoint(Offset(x, y), radius: Radius.elliptical(rx, ry), rotation: rotation,
          largeArc: large, clockwise: sweep);
      case 'Z':
        path.close(); x = startX; y = startY;
        if (index < tokens.length && !isCommand(tokens[index])) command = relative ? 'l' : 'L';
      default:
        throw FormatException('Unsupported SVG path command', command);
    }
  }
  return path;
}
