import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

class RokuDevice {
  RokuDevice({required this.ip, required this.location, required this.headers});

  final String ip;
  final Uri? location;
  final Map<String, String> headers;

  /// Roku ECP base URL (usually http://IP:8060)
  Uri get ecpBase {
    // If LOCATION is present, Roku gives something like http://IP:8060/
    final loc = location;
    if (loc != null && loc.host.isNotEmpty) {
      return Uri(
        scheme: loc.scheme,
        host: loc.host,
        port: loc.port == 0 ? 8060 : loc.port,
      );
    }
    return Uri(scheme: 'http', host: ip, port: 8060);
  }

  @override
  String toString() {
    final usn = headers['usn'] ?? '';
    final server = headers['server'] ?? '';
    return 'Roku($ip) ${server.isNotEmpty ? server : usn}';
  }
}

class RokuSsdpDiscovery {
  static final InternetAddress _mcast = InternetAddress('239.255.255.250');
  static const int _port = 1900;

  Stream<RokuDevice> discover({
    Duration timeout = const Duration(seconds: 3),
    int repeats = 2,
    Duration repeatInterval = const Duration(milliseconds: 250),
  }) async* {
    RawDatagramSocket? socket;
    final seen = <String>{};

    final controller = StreamController<RokuDevice>();

    Future<void> close() async {
      if (!controller.isClosed) await controller.close();
      socket?.close();
      socket = null;
    }

    try {
      final boundSocket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        0,
        reuseAddress: true,
      );
      socket = boundSocket;
      boundSocket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = boundSocket.receive();
        if (dg == null) return;

        final msg = utf8.decode(dg.data, allowMalformed: true);
        final headers = _parseHeaders(msg);

        // Roku discovery target is "roku:ecp". Responses should include that ST.
        final st = (headers['st'] ?? '').toLowerCase();
        final locationStr = headers['location'];
        final location = locationStr != null ? Uri.tryParse(locationStr) : null;

        // Basic filter: we accept if ST contains roku:ecp OR server mentions roku OR location port looks like 8060.
        final server = (headers['server'] ?? '').toLowerCase();
        final isRoku =
            st.contains('roku:ecp') ||
            server.contains('roku') ||
            (location != null &&
                (location.port == 8060 ||
                    location.toString().contains(':8060')));

        if (!isRoku) return;

        final ip = dg.address.address;
        final dedupeKey = headers['usn']?.isNotEmpty == true
            ? headers['usn']!
            : '$ip|${headers['location'] ?? ''}';
        if (!seen.add(dedupeKey)) return;

        controller.add(
          RokuDevice(ip: ip, location: location, headers: headers),
        );
      });

      final request = _buildMSearch(st: 'roku:ecp', mxSeconds: 2);

      for (int i = 0; i < repeats; i++) {
        boundSocket.send(utf8.encode(request), _mcast, _port);
        await Future.delayed(repeatInterval);
      }

      Timer(timeout, () => close());
      yield* controller.stream;
    } finally {
      // ignore: unawaited_futures
      close();
    }
  }

  static String _buildMSearch({required String st, required int mxSeconds}) {
    return [
      'M-SEARCH * HTTP/1.1',
      'HOST: 239.255.255.250:1900',
      'MAN: "ssdp:discover"',
      'MX: $mxSeconds',
      'ST: $st',
      '',
      '',
    ].join('\r\n');
  }

  static Map<String, String> _parseHeaders(String message) {
    final lines = const LineSplitter().convert(message);
    final headers = <String, String>{};

    for (int i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) break;

      final idx = line.indexOf(':');
      if (idx <= 0) continue;

      final key = line.substring(0, idx).trim().toLowerCase();
      final value = line.substring(idx + 1).trim();
      headers[key] = value;
    }
    return headers;
  }
}

class RokuDeviceInfo {
  RokuDeviceInfo({
    required this.friendlyName,
    required this.modelName,
    required this.serialNumber,
    required this.softwareVersion,
  });

  final String friendlyName;
  final String modelName;
  final String serialNumber;
  final String softwareVersion;

  @override
  String toString() {
    final name = friendlyName.isNotEmpty ? friendlyName : 'Roku';
    final model = modelName.isNotEmpty ? modelName : 'Unknown model';
    final sw = softwareVersion.isNotEmpty ? softwareVersion : 'Unknown';
    return '$name • $model • SW $sw';
  }
}

extension _FirstOrNullExt<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

class RokuEcpClient {
  RokuEcpClient(this.httpl);
  final http.Client httpl;

  Future<void> keypress(Uri ecpBase, String key) async {
    final url = ecpBase.replace(path: '/keypress/$key');
    final res = await httpl.post(url);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Roku keypress failed (${res.statusCode}) for $url');
    }
  }

  Future<RokuDeviceInfo> getDeviceInfo(Uri ecpBase) async {
    final url = ecpBase.replace(path: '/query/device-info');
    final res = await httpl.get(url);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Device-info query failed (${res.statusCode}) for $url');
    }

    final doc = XmlDocument.parse(res.body);

    String text(String tag) =>
        doc.findAllElements(tag).firstOrNull?.innerText.trim() ?? '';

    // These are common in Roku device-info responses
    return RokuDeviceInfo(
      friendlyName: text('friendly-device-name'),
      modelName: text('model-name'),
      serialNumber: text('serial-number'),
      softwareVersion: text('software-version'),
    );
  }
}
