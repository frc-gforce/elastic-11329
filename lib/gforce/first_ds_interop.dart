import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:elastic_dashboard/services/log.dart';

/// Connects to the 2027 FIRST Driver Station (Systemcore robots), which
/// replaces the NI Driver Station that `DSInteropClient` talks to.
///
/// Protocol taken from Elastic v2027: JSON text messages on
/// `ws://127.0.0.1:6768/ipws` with `robotIp` and `dockedHeight`.
class FirstDSInteropClient {
  final Uri uri;
  final Duration retryDelay;
  final void Function()? onConnect;
  final void Function()? onDisconnect;
  final void Function(String ip)? onNewIPAnnounced;

  /// Height of the docked Driver Station in pixels, or null when undocked.
  final void Function(int? height)? onDockedHeightChanged;

  bool _connected = false;
  bool _disposed = false;
  WebSocketChannel? _socket;
  Timer? _retryTimer;

  FirstDSInteropClient({
    Uri? uri,
    this.retryDelay = const Duration(seconds: 2),
    this.onConnect,
    this.onDisconnect,
    this.onNewIPAnnounced,
    this.onDockedHeightChanged,
  }) : uri = uri ?? Uri.parse('ws://127.0.0.1:6768/ipws') {
    _connect();
  }

  Future<void> _connect() async {
    final WebSocketChannel socket;
    try {
      socket = WebSocketChannel.connect(uri);
      await socket.ready;
    } catch (_) {
      _retry();
      return;
    }
    if (_disposed) {
      socket.sink.close().ignore();
      return;
    }

    _socket = socket;
    _connected = true;
    logger.info('FIRST Driver Station connected');
    onConnect?.call();
    socket.stream.listen(
      _onMessage,
      onDone: _onClose,
      onError: (Object error) =>
          logger.error('FIRST Driver Station interop error', error),
    );
  }

  void _onMessage(dynamic data) {
    final Object? message;
    try {
      message = data is String ? jsonDecode(data) : null;
    } on FormatException {
      logger.warning('Ignoring FIRST Driver Station message: not JSON');
      return;
    }
    if (message is! Map) return;

    final Object? ip = message['robotIp'];
    if (ip is String && ip.isNotEmpty && ip != '0.0.0.0') {
      logger.info('Received robot IP from the FIRST Driver Station: $ip');
      onNewIPAnnounced?.call(ip);
    }
    final Object? height = message['dockedHeight'];
    if (height is int) {
      onDockedHeightChanged?.call(height > 0 ? height : null);
    }
  }

  void _onClose() {
    if (!_connected) return;
    _connected = false;
    _socket = null;
    if (_disposed) return;
    logger.info('FIRST Driver Station disconnected');
    onDockedHeightChanged?.call(null);
    onDisconnect?.call();
    _retry();
  }

  void _retry() {
    if (_disposed) return;
    _retryTimer = Timer(retryDelay, _connect);
  }

  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _socket?.sink.close().ignore();
  }
}
