import 'dart:async';

bool isPhotoName(String name) =>
    RegExp(r'^P[0-9]{7}\.DNG$').hasMatch(name) && name.length == 12;

class Shot {
  Shot(this.changed);
  final void Function(String event) changed;
  Timer? _timer;
  Duration? sentAt;
  bool att = false;
  bool ack = false;
  bool wait = false;
  String? name;
  DateTime? receivedAt;
  Duration? delay;
  String state = 'Aucun déclenchement';
  bool get waiting => _timer != null;

  bool begin(Duration now, Duration timeout) {
    if (waiting) return false;
    sentAt = now;
    att = ack = wait = false;
    name = null;
    receivedAt = null;
    delay = null;
    state = 'Attente de la notification BCE6';
    _timer = Timer(
      timeout,
      () => stop('Délai photo expiré', 'capture_timeout'),
    );
    changed('capture_wait');
    return true;
  }

  bool receive(String filename, DateTime wall, Duration now) {
    if (!waiting || !isPhotoName(filename)) return false;
    name = filename;
    receivedAt = wall;
    delay = now - sentAt!;
    stop('Nom reçu · corrélation temporelle', 'capture_photo_matched');
    return true;
  }

  void stop(String message, String event) {
    if (!waiting) return;
    _timer!.cancel();
    _timer = null;
    state = message;
    changed(event);
  }
}
