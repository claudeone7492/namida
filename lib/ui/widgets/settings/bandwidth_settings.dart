import 'package:flutter/material.dart';

import 'package:namida/controller/bandwidth_share_controller.dart';
import 'package:namida/core/branding.dart';
import 'package:namida/core/icon_fonts/broken_icons.dart';
import 'package:namida/ui/widgets/custom_widgets.dart';

/// Settings row for the opt-in bandwidth-sharing session.
///
/// Hidden entirely when the platform or build cannot run the peer SDK, so a
/// user never sees a switch that can never come up.
class BandwidthShareTile extends StatelessWidget {
  const BandwidthShareTile({super.key, this.bgColor});

  final Color? bgColor;

  @override
  Widget build(BuildContext context) {
    final share = BandwidthShareController.inst;
    if (!share.supported) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: share,
      builder: (context, _) {
        if (!share.available) return const SizedBox.shrink();
        final status = switch (share.status) {
          BandwidthShareStatus.connected => Branding.bandwidthStatusConnected,
          BandwidthShareStatus.connecting => Branding.bandwidthStatusConnecting,
          BandwidthShareStatus.error => Branding.bandwidthStatusError,
          BandwidthShareStatus.stopped => Branding.bandwidthStatusStopped,
        };
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomSwitchListTile(
              bgColor: bgColor,
              icon: Broken.wifi,
              title: Branding.bandwidthSettingTitle,
              subtitle: '${Branding.bandwidthSettingSubtitle} · $status',
              value: share.enabled,
              onChanged: (value) => share.setEnabled(value),
            ),
            if (share.enabled && !share.batteryExempt)
              CustomListTile(
                bgColor: bgColor,
                icon: Broken.battery_charging,
                title: Branding.bandwidthBatteryTitle,
                subtitle: Branding.bandwidthBatterySubtitle,
                onTap: share.requestBatteryExemption,
              ),
          ],
        );
      },
    );
  }
}
