import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

String mjpegBoundary(String? header) {
  if (header == null) throw const FormatException('Content-Type MJPEG absent');
  final type = ContentType.parse(header);
  final boundary = type.parameters['boundary'];
  if (type.mimeType != 'multipart/x-mixed-replace' ||
      boundary == null ||
      !RegExp(r'^[-A-Za-z0-9_+.]{1,70}$').hasMatch(boundary)) {
    throw const FormatException('Frontière multipart MJPEG invalide');
  }
  return boundary;
}

enum _Part { boundary, headers, body, ended }

class MjpegParser {
  MjpegParser(String boundary, {this.maxImage = 4 * 1024 * 1024})
    : _boundaries = {'--$boundary', if (boundary.startsWith('--')) boundary};

  final int maxImage;
  final Set<String> _boundaries;
  final _line = <int>[];
  _Part _part = _Part.boundary;
  Uint8List _body = Uint8List(0);
  int _length = 0;
  int _headerBytes = 0;
  int _bodyLineStart = 0;
  int? _expected;

  void add(List<int> bytes, void Function(Uint8List) frame) {
    for (final byte in bytes) {
      switch (_part) {
        case _Part.ended:
          return;
        case _Part.body:
          _payload(byte, frame);
        case _Part.boundary:
        case _Part.headers:
          if (++_headerBytes > 8192) {
            throw const FormatException(
              'En-tête ou séparateur MJPEG trop grand',
            );
          }
          if (byte == 10) {
            _readLine();
            _line.clear();
          } else {
            _line.add(byte);
          }
      }
    }
  }

  bool _delimiter(String line) =>
      _boundaries.contains(line) ||
      _boundaries.any((boundary) => '$boundary--' == line);

  void _readLine() {
    final line = latin1.decode(_line).trim();
    if (_part == _Part.boundary) {
      if (line.isEmpty) return;
      if (!_delimiter(line)) {
        throw const FormatException('Séparateur multipart inattendu');
      }
      _newPart(line);
      return;
    }
    if (line.isEmpty) {
      _part = _Part.body;
      _length = 0;
      _bodyLineStart = 0;
      return;
    }
    final colon = line.indexOf(':');
    if (colon < 1) {
      throw const FormatException('En-tête de partie MJPEG invalide');
    }
    if (line.substring(0, colon).toLowerCase() == 'content-length') {
      final length = int.tryParse(line.substring(colon + 1).trim());
      if (_expected != null ||
          length == null ||
          length < 4 ||
          length > maxImage) {
        throw const FormatException('Content-Length JPEG invalide');
      }
      _expected = length;
    }
  }

  void _newPart(String line) {
    _part = _boundaries.contains(line) ? _Part.headers : _Part.ended;
    _headerBytes = 0;
    _expected = null;
  }

  void _payload(int byte, void Function(Uint8List) frame) {
    final cap = _expected ?? maxImage + 76;
    if (_length >= cap) throw const FormatException('Image MJPEG trop grande');
    if (_body.length <= _length) {
      final grown = Uint8List(min(cap, max(4096, _body.length * 2)));
      grown.setRange(0, _length, _body);
      _body = grown;
    }
    _body[_length++] = byte;
    if (_expected == _length) {
      _emit(_length, frame);
      _part = _Part.boundary;
      _headerBytes = 0;
      return;
    }
    if (_expected != null || byte != 10) return;
    final lineLength = _length - _bodyLineStart;
    if (lineLength <= 76 && _bodyLineStart > 0 && _body[_bodyLineStart] == 45) {
      final line = latin1
          .decode(Uint8List.sublistView(_body, _bodyLineStart, _length))
          .trim();
      if (_delimiter(line)) {
        var end = _bodyLineStart - 1;
        if (end > 0 && _body[end - 1] == 13) end--;
        _emit(end, frame);
        _newPart(line);
        return;
      }
    }
    _bodyLineStart = _length;
  }

  void _emit(int length, void Function(Uint8List) frame) {
    if (length > maxImage) {
      throw const FormatException('Image MJPEG trop grande');
    }
    frame(Uint8List.fromList(Uint8List.sublistView(_body, 0, length)));
    _length = 0;
  }

  void finish() {
    if (_part == _Part.body || _part == _Part.headers || _line.isNotEmpty) {
      throw const FormatException('Fin de flux au milieu d’une partie MJPEG');
    }
  }
}
