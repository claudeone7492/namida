import 'package:flutter/material.dart';

import '../../../class/cast/cast_discovery.dart';
import '../../../class/features/boss_features.dart';

/// Opens the device picker and connects; returns the chosen device.
Future<CastDevice?> showCastPicker(BuildContext context) {
  return showModalBottomSheet<CastDevice>(
    context: context,
    showDragHandle: true,
    builder: (_) => const _CastPickerSheet(),
  );
}

class _CastPickerSheet extends StatefulWidget {
  const _CastPickerSheet();

  @override
  State<_CastPickerSheet> createState() => _CastPickerSheetState();
}

class _CastPickerSheetState extends State<_CastPickerSheet> {
  late Future<List<CastDevice>> _devices;
  String? _connecting;
  String? _error;

  @override
  void initState() {
    super.initState();
    _devices = BossFeatures.cast.devices();
  }

  void _refresh() => setState(() => _devices = BossFeatures.cast.devices());

  Future<void> _connect(CastDevice device) async {
    setState(() {
      _connecting = device.host;
      _error = null;
    });
    final ok = await BossFeatures.cast.connect(device);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(device);
    } else {
      setState(() {
        _connecting = null;
        _error = 'Could not reach ${device.name}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(child: Text('Cast to device', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
                IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh), tooltip: 'Search again'),
              ],
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
            FutureBuilder<List<CastDevice>>(
              future: _devices,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                }
                final devices = snapshot.data ?? const <CastDevice>[];
                if (devices.isEmpty) {
                  return const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Text('No Chromecast devices found on this network.'));
                }
                return Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: devices.length,
                    itemBuilder: (context, index) {
                      final device = devices[index];
                      final busy = _connecting == device.host;
                      return ListTile(
                        leading: const Icon(Icons.cast),
                        title: Text(device.name),
                        subtitle: Text(device.model.isEmpty ? device.host : '${device.model} · ${device.host}'),
                        trailing: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
                        onTap: busy ? null : () => _connect(device),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
