import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'package:roku_remote_app/services/roku_services.dart';

class RokuRemoteHome extends StatefulWidget {
  const RokuRemoteHome({super.key});

  @override
  State<RokuRemoteHome> createState() => _RokuRemoteHomeState();
}

class _RokuRemoteHomeState extends State<RokuRemoteHome> {
  final _discovery = RokuSsdpDiscovery();
  final _client = RokuEcpClient(http.Client());

  RokuDeviceInfo? _deviceInfo;
  bool _testing = false;

  final List<RokuDevice> _devices = [];
  RokuDevice? _selected;
  bool _scanning = false;
  String? _error;
  String? _status;

  @override
  void dispose() {
    _client.httpl.close();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() {
      _devices.clear();
      _selected = null;
      _scanning = true;
      _error = null;
      _status = 'Scanning on local network...';
    });

    try {
      await for (final d in _discovery.discover(
        timeout: const Duration(seconds: 4),
      )) {
        if (!mounted) return;
        setState(() {
          _devices.add(d);
          _status = 'Found ${_devices.length} device(s)';
        });
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _scanning = false;
          _status = _devices.isEmpty
              ? 'No Roku devices found.'
              : 'Select a Roku and test navigation.';
        });
      }
    }
  }

  Future<void> _testConnection() async {
    final d = _selected;
    if (d == null) {
      setState(() => _status = 'Select a Roku first.');
      return;
    }

    setState(() {
      _error = null;
      _deviceInfo = null;
      _testing = true;
      _status = 'Testing connection to ${d.ip}...';
    });

    try {
      final info = await _client.getDeviceInfo(d.ecpBase);
      if (!mounted) return;
      setState(() {
        _deviceInfo = info;
        _status = 'Connected: ${info.toString()}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _sendKey(String key) async {
    final d = _selected;
    if (d == null) {
      setState(() => _status = 'Select a Roku first.');
      return;
    }

    setState(() {
      _error = null;
      _status = 'Sending $key...';
    });

    try {
      await _client.keypress(d.ecpBase, key);
      setState(() => _status = 'Sent $key to ${d.ip}');
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final canControl = _selected != null && !_scanning;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;

    Widget sectionCard({required Widget child}) {
      return Container(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        padding: const EdgeInsets.all(16),
        child: child,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Roku Remote'),
        actions: [
          IconButton.filledTonal(
            onPressed: _scanning ? null : _scan,
            icon: const Icon(Icons.search),
            tooltip: 'Scan',
          ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [colorScheme.surface, colorScheme.surfaceContainerLowest],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                sectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          FilledButton.icon(
                            onPressed: _scanning ? null : _scan,
                            icon: const Icon(Icons.search),
                            label: Text(
                              _scanning ? 'Scanning...' : 'Scan for Roku',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              _status ?? 'Ready to scan your network.',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_scanning) ...[
                        const SizedBox(height: 12),
                        const LinearProgressIndicator(),
                      ],
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: colorScheme.errorContainer,
                      border: Border.all(color: colorScheme.errorContainer),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline,
                          color: colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _error!,
                            style: textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Expanded(
                  child: sectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Devices',
                              style: textTheme.titleMedium?.copyWith(
                                letterSpacing: 0.2,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_devices.length}',
                                style: textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _devices.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.wifi_find,
                                        size: 40,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'No devices yet. Make sure your phone and Roku are on the same Wi-Fi.',
                                        textAlign: TextAlign.center,
                                        style: textTheme.bodyMedium?.copyWith(
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.separated(
                                  itemCount: _devices.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (context, i) {
                                    final d = _devices[i];
                                    final selected = _selected?.ip == d.ip;
                                    return Material(
                                      color: selected
                                          ? colorScheme.primaryContainer
                                          : colorScheme.surfaceContainerLowest,
                                      borderRadius: BorderRadius.circular(14),
                                      child: ListTile(
                                        title: Text(
                                          d.ip,
                                          style: textTheme.titleSmall?.copyWith(
                                            color: selected
                                                ? colorScheme.onPrimaryContainer
                                                : colorScheme.onSurface,
                                          ),
                                        ),
                                        subtitle: Text(
                                          d.headers['server'] ??
                                              d.headers['usn'] ??
                                              d.headers['location'] ??
                                              '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.bodySmall?.copyWith(
                                            color: selected
                                                ? colorScheme.onPrimaryContainer
                                                : colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                        trailing: selected
                                            ? Icon(
                                                Icons.check_circle,
                                                color: colorScheme
                                                    .onPrimaryContainer,
                                              )
                                            : null,
                                        onTap: () => setState(() {
                                          _selected = d;
                                          _deviceInfo = null;
                                        }),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                sectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Controls',
                            style: textTheme.titleMedium?.copyWith(
                              letterSpacing: 0.2,
                            ),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: canControl
                                  ? colorScheme.primaryContainer
                                  : colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              canControl ? 'Active' : 'Disabled',
                              style: textTheme.labelMedium?.copyWith(
                                color: canControl
                                    ? colorScheme.onPrimaryContainer
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          FilledButton.tonalIcon(
                            onPressed: (canControl && !_testing)
                                ? _testConnection
                                : null,
                            icon: _testing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.link),
                            label: const Text('Test connection'),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 5,
                            child: Text(
                              _deviceInfo?.toString() ??
                                  'Tip: Test connection to confirm it’s a Roku.',
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // const SizedBox(height: 12),
                      _NavPad(
                        enabled: canControl,
                        onUp: () => _sendKey('Up'),
                        onDown: () => _sendKey('Down'),
                        onLeft: () => _sendKey('Left'),
                        onRight: () => _sendKey('Right'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavPad extends StatelessWidget {
  const _NavPad({
    required this.enabled,
    required this.onUp,
    required this.onDown,
    required this.onLeft,
    required this.onRight,
  });

  final bool enabled;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final VoidCallback onLeft;
  final VoidCallback onRight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final buttonStyle = IconButton.styleFrom(
      minimumSize: const Size(56, 56),
      padding: const EdgeInsets.all(12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );

    Widget btn(IconData icon, VoidCallback onPressed, {String? tooltip}) {
      return IconButton.filledTonal(
        style: buttonStyle,
        onPressed: enabled ? onPressed : null,
        icon: Icon(icon),
        tooltip: tooltip,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        btn(Icons.keyboard_arrow_up, onUp, tooltip: 'Up'),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            btn(Icons.keyboard_arrow_left, onLeft, tooltip: 'Left'),
            const SizedBox(width: 18),
            btn(Icons.keyboard_arrow_right, onRight, tooltip: 'Right'),
          ],
        ),
        btn(Icons.keyboard_arrow_down, onDown, tooltip: 'Down'),
        const SizedBox(height: 8),
        Text(
          enabled
              ? 'Use arrows to navigate on Roku.'
              : 'Select a Roku device to enable controls.',
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
