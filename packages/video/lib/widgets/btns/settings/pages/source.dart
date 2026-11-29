import 'package:flutter/material.dart';
import 'package:video/video.dart';

class SettingsSourcePage extends StatelessWidget {
  final Controller controller;
  final VidStyle style;
  final VoidCallback onBack;

  const SettingsSourcePage({
    super.key,
    required this.controller,
    required this.style,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final providers = controller.availableProviders;
    final active = controller.activeProvider;

    return ListView(
      children: [
        HqListTile(
          leading: const Icon(Icons.arrow_back),
          onPress: onBack,
        ),
        ...providers.map((name) {
          final isActive = name == active;
          return HqListTile(
            title: name,
            leading: Icon(
              isActive ? Icons.check_circle : Icons.circle_outlined,
              color: isActive ? Colors.greenAccent : null,
            ),
            onPress: () {
              if (!isActive && controller.onSwitchSource != null) {
                controller.onSwitchSource!(name);
              }
            },
          );
        }),
      ],
    );
  }
}
